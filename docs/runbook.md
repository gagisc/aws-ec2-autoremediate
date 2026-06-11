# Runbook — aws-ec2-autoremediate

## Purpose

Step-by-step operational procedures for deploying, monitoring, and troubleshooting the EC2 autoremediation system.

---

## 1. Initial Deployment

### Prerequisites

- AWS CLI configured with an IAM principal that has permission to create IAM roles, Lambda functions, EventBridge rules, CloudWatch alarms, and read/write Secrets Manager.
- Terraform >= 1.5 installed.
- Python >= 3.11 installed.
- `tflint` installed (`brew install tflint` or see https://github.com/terraform-linters/tflint).

### Steps

```bash
# 1. Clone the repository
git clone https://github.com/YOUR_ORG/aws-ec2-autoremediate.git
cd aws-ec2-autoremediate

# 2. Create ServiceNow secret in Secrets Manager (BEFORE applying Terraform)
aws secretsmanager create-secret \
  --name "prod/autoremediate/servicenow" \
  --description "ServiceNow credentials for EC2 autoremediation" \
  --secret-string '{
    "username": "svc_autoremediate",
    "password": "REPLACE_WITH_REAL_PASSWORD",
    "instance_url": "https://YOURINSTANCE.service-now.com"
  }'

# 3. Build the Lambda artifact
bash tools/build_lambda.sh

# 4. Create terraform.tfvars (copy example and edit)
cp infra/terraform.tfvars.example infra/terraform.tfvars
# Edit infra/terraform.tfvars with real values

# 5. Deploy
cd infra
terraform init
terraform plan -var-file="terraform.tfvars"
terraform apply -var-file="terraform.tfvars"
```

---

## 2. Updating the Lambda Function

```bash
# Rebuild the artifact
bash tools/build_lambda.sh

# Apply to update the Lambda (Terraform detects source_code_hash change)
cd infra
terraform apply -var-file="terraform.tfvars" -target=module.lambda_remediator
```

---

## 3. Enabling / Disabling Dry-Run Mode

**Enable dry-run** (no AWS API calls made):
```bash
cd infra
terraform apply -var-file="terraform.tfvars" -var="dry_run=true"
```

**Disable dry-run** (live remediation):
```bash
terraform apply -var-file="terraform.tfvars" -var="dry_run=false"
```

Or update the Lambda environment variable directly:
```bash
aws lambda update-function-configuration \
  --function-name prod-ec2-remediator \
  --environment "Variables={DRY_RUN=false,SECRETS_MANAGER_SECRET_ID=prod/autoremediate/servicenow,AWS_REGION_NAME=us-east-1}"
```

---

## 4. Rotating ServiceNow Credentials

> No Lambda redeployment required — credentials are fetched at runtime.

```bash
aws secretsmanager update-secret \
  --secret-id "prod/autoremediate/servicenow" \
  --secret-string '{
    "username": "svc_autoremediate",
    "password": "NEW_PASSWORD",
    "instance_url": "https://YOURINSTANCE.service-now.com"
  }'
```

---

## 5. Testing an Event End-to-End

```bash
# Inject a synthetic EC2 state-change event (dry-run recommended first)
bash examples/inject-failure.sh i-0abc123def456789a stopped

# Or invoke Lambda directly
aws lambda invoke \
  --function-name prod-ec2-remediator \
  --payload '{"source":"aws.ec2","detail-type":"EC2 Instance State-change Notification","detail":{"instance-id":"i-0abc123def456789a","state":"stopped"}}' \
  --cli-binary-format raw-in-base64-out \
  response.json && cat response.json
```

---

## 6. Monitoring & Alerting

| Signal | Location |
|--------|----------|
| Lambda logs | CloudWatch Logs → `/aws/lambda/<env>-ec2-remediator` |
| Lambda errors | CloudWatch Metrics → `AWS/Lambda::Errors` |
| Remediation alarm | CloudWatch Alarms → `<env>-ec2-status-check-failed` |
| EventBridge invocations | CloudWatch Metrics → `AWS/Events::Invocations` |

**Useful log insights query:**
```
fields @timestamp, @message
| filter @message like /Remediating instance/
| sort @timestamp desc
| limit 50
```

---

## 7. Rollback

```bash
# Destroy all autoremediation resources
cd infra
terraform destroy -var-file="terraform.tfvars"
```

> ⚠️ Destroying will remove the EventBridge rule — EC2 events will no longer be processed. The Secrets Manager secret must be deleted separately if no longer needed.

---

## 8. Troubleshooting

| Symptom | Likely Cause | Resolution |
|---------|-------------|------------|
| Lambda not triggered | EventBridge rule disabled or wrong event pattern | Check rule state in AWS Console → EventBridge → Rules |
| `ResourceNotFoundException` on secret | Wrong `SECRETS_MANAGER_SECRET_ID` env var | Verify secret ARN/name in Secrets Manager |
| `AccessDeniedException` on EC2 API | Lambda IAM role missing EC2 permission | Review IAM policy in `modules/lambda-remediator/main.tf` |
| Lambda timeout | Instance operation taking > 60 s | Increase `var.lambda_timeout` or switch to async pattern |
| Dry-run not working | `DRY_RUN` env var set to string `"True"` (capital T) | Handler compares lowercased value; set exactly `"true"` |

---

## 9. Cost Estimate (approximate, us-east-1)

| Resource | Cost |
|----------|------|
| Lambda (1M invocations/month, 256 MB, 5 s avg) | ~$0.21 |
| CloudWatch Alarm | $0.10/alarm/month |
| CloudWatch Logs ingestion | $0.50/GB |
| Secrets Manager | $0.40/secret/month |
| **Total (light usage)** | **~$1/month** |
