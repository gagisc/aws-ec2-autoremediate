# aws-ec2-autoremediate

> Automated EC2 instance remediation using AWS Lambda, EventBridge, and Terraform.

[![CI Validate](https://github.com/YOUR_ORG/aws-ec2-autoremediate/actions/workflows/validate.yml/badge.svg)](https://github.com/YOUR_ORG/aws-ec2-autoremediate/actions/workflows/validate.yml)

---

## Overview

This repository provides an infrastructure-as-code scaffold for automatically remediating unhealthy or non-compliant EC2 instances. When a CloudWatch Metric Filter detects a trigger condition (e.g., StatusCheckFailed), EventBridge routes the event to a Lambda function that takes corrective action (reboot, stop, snapshot, or ticketing via ServiceNow).

## Architecture

```
CloudWatch Metric Filter
        │
        ▼
  CloudWatch Alarm
        │
        ▼
   EventBridge Rule
        │
        ▼
 Lambda (remediator)
   ├── Reboot / Stop EC2
   ├── Create EBS Snapshot
   └── Open ServiceNow Ticket
```

See [docs/architecture.md](docs/architecture.md) for full details.

---

## Repository Structure

```
.
├── infra/
│   ├── modules/
│   │   ├── cloudwatch-metric-filter/
│   │   ├── eventbridge-remediation/
│   │   └── lambda-remediator/
│   ├── main.tf
│   ├── variables.tf
│   └── outputs.tf
├── lambda/
│   ├── remediator/
│   │   ├── handler.py
│   │   └── requirements.txt
│   └── tests/
│       ├── test_handler.py
│       └── conftest.py
├── .github/
│   └── workflows/
│       ├── validate.yml
│       └── ci-deploy.yml
├── docs/
│   ├── architecture.md
│   ├── runbook.md
│   └── testing.md
├── tools/
│   ├── build_lambda.sh
│   └── deploy_local_test.sh
├── examples/
│   └── inject-failure.sh
├── LICENSE
└── README.md
```

---

## Prerequisites

| Tool | Version |
|------|---------|
| Terraform | >= 1.5 |
| Python | >= 3.11 |
| AWS CLI | >= 2.x |
| tflint | >= 0.50 |

---

## Quick Start

### 1. Clone & configure

```bash
git clone https://github.com/YOUR_ORG/aws-ec2-autoremediate.git
cd aws-ec2-autoremediate
cp terraform.tfvars.example terraform.tfvars
# Edit terraform.tfvars with your values
```

### 2. Build the Lambda artifact

```bash
bash tools/build_lambda.sh
# Output: infra/lambda/build/remediate_ec2.zip
```

### 3. Deploy infrastructure

```bash
cd infra
terraform init
terraform plan -var-file="../terraform.tfvars"
terraform apply -var-file="../terraform.tfvars"
```

### 4. Run unit tests

```bash
cd lambda
pip install -r remediator/requirements.txt -r tests/requirements-dev.txt
pytest tests/ -v
```

---

## Secrets Management

**No secrets are stored in this repository.**

ServiceNow credentials and other sensitive values are stored in AWS Secrets Manager. The Lambda function retrieves them at runtime using the IAM role attached to the function.

See [docs/architecture.md#secrets](docs/architecture.md#secrets) for details.

---

## Dry-Run Mode

Set the environment variable `DRY_RUN=true` on the Lambda function to log intended actions without making AWS API calls. Useful for testing event routing.

---

## Contributing

1. Branch from `main` using the `feature/` prefix.
2. Run `terraform validate` and `tflint` before pushing.
3. Ensure all unit tests pass.
4. Open a PR — CI will validate automatically.

---

## License

MIT — see [LICENSE](LICENSE).
