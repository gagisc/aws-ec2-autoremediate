# Architecture — aws-ec2-autoremediate

## Overview

This system detects unhealthy EC2 instances via CloudWatch and automatically remediates them using a Python Lambda function, with optional ServiceNow ticketing.

```
┌─────────────────────────────────────────────────────────────────┐
│                        AWS Account                              │
│                                                                 │
│  EC2 Instance                                                   │
│     │ StatusCheckFailed / State-change                          │
│     ▼                                                           │
│  CloudWatch Logs ──► Metric Filter ──► Custom Metric            │
│                                            │                    │
│                                            ▼                    │
│                                      CloudWatch Alarm           │
│                                            │                    │
│                                            ▼                    │
│                                        SNS Topic                │
│                                                                 │
│  EC2 State-change ──────────────────► EventBridge Rule          │
│                                            │                    │
│                                            ▼                    │
│                                   Lambda (remediator)           │
│                                   ┌───────────────────┐         │
│                                   │  handler.py        │         │
│                                   │  ├─ reboot         │         │
│                                   │  ├─ stop           │         │
│                                   │  ├─ snapshot       │         │
│                                   │  └─ ticket (SNOW)  │         │
│                                   └───────────────────┘         │
│                                            │                    │
│                              ┌─────────────┼──────────────┐     │
│                              ▼             ▼              ▼     │
│                           EC2 API    EBS Snapshot    Secrets Mgr │
│                                                     (SNOW creds) │
└─────────────────────────────────────────────────────────────────┘
```

---

## Components

### 1. CloudWatch Metric Filter (`modules/cloudwatch-metric-filter`)

- Attaches to a CloudWatch Log Group containing EC2 / VPC Flow / CloudTrail logs.
- Publishes a custom metric (`AutoRemediation/EC2::EC2StatusCheckFailed`) when the filter pattern matches.
- A CloudWatch Alarm fires when the metric crosses the configured threshold.
- The alarm notifies an SNS topic.

### 2. EventBridge Rule (`modules/eventbridge-remediation`)

- Matches native AWS EC2 State-change Notification events on the default event bus.
- Event pattern: `source=aws.ec2`, `detail-type=EC2 Instance State-change Notification`, `state ∈ {stopped, terminated}`.
- Routes matching events directly to the Lambda function.

### 3. Lambda Remediator (`modules/lambda-remediator`)

- Python 3.11, up to 60 s timeout, 256 MB memory.
- Reads `remediation_action` from the event payload (default: `reboot`).
- Supports `DRY_RUN=true` — logs intended actions without executing AWS API calls.
- Execution role has least-privilege IAM policy (EC2 describe/reboot/stop/snapshot, Secrets Manager read, CloudWatch Logs write).

---

## <a name="secrets"></a>Secrets Management

No secrets are stored in this repository or in Terraform state.

| Secret | Location | Access Method |
|--------|----------|---------------|
| ServiceNow username | AWS Secrets Manager | IAM role attached to Lambda |
| ServiceNow password | AWS Secrets Manager | IAM role attached to Lambda |
| ServiceNow instance URL | AWS Secrets Manager | IAM role attached to Lambda |

**Secret JSON schema** (store at path `<env>/autoremediate/servicenow`):

```json
{
  "username":     "svc_autoremediate",
  "password":     "<never-commit-this>",
  "instance_url": "https://yourinstance.service-now.com"
}
```

**Rotating credentials**: Update the secret value in Secrets Manager — no Lambda redeployment required. The Lambda fetches the secret on each invocation.

**Alternative — SSM Parameter Store**:
```
/autoremediate/<env>/servicenow/username  (SecureString)
/autoremediate/<env>/servicenow/password  (SecureString)
/autoremediate/<env>/servicenow/instance_url
```
Adapt `handler.py` to use `ssm.get_parameter(Name=..., WithDecryption=True)` if preferred.

---

## IAM Design

The Lambda execution role follows least-privilege:

```
ec2:DescribeInstances        — read-only inventory
ec2:RebootInstances          — remediation
ec2:StopInstances            — remediation
ec2:StartInstances           — recovery
ec2:CreateSnapshot           — backup before remediation
ec2:DescribeVolumes          — find volumes to snapshot
ec2:CreateTags               — tag snapshots
secretsmanager:GetSecretValue — fetch ServiceNow creds
secretsmanager:DescribeSecret
logs:CreateLogGroup           — Lambda logging
logs:CreateLogStream
logs:PutLogEvents
```

EC2 actions are scoped to the deployment region via a condition key.

---

## Data Flow

1. EC2 instance enters `stopped` or `terminated` state.
2. EventBridge captures the native state-change event.
3. EventBridge rule matches and invokes Lambda.
4. Lambda reads the event, extracts `instance-id` and `state`.
5. Lambda determines `remediation_action` (from event or default).
6. If `DRY_RUN=false`, Lambda executes the remediation action.
7. If `ticket` action, Lambda calls Secrets Manager for ServiceNow credentials and opens an incident.
8. Lambda returns a structured result dict; CloudWatch captures logs.

---

## Terraform Module Graph

```
root
├── module.cloudwatch_metric_filter
│   └── aws_cloudwatch_log_metric_filter
│   └── aws_cloudwatch_metric_alarm
├── module.eventbridge_remediation
│   ├── aws_sns_topic
│   ├── aws_cloudwatch_event_rule
│   ├── aws_cloudwatch_event_target
│   └── aws_lambda_permission
└── module.lambda_remediator
    ├── aws_iam_role
    ├── aws_iam_role_policy
    ├── aws_cloudwatch_log_group
    └── aws_lambda_function
```
