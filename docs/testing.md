# Testing Checklist — aws-ec2-autoremediate

## Unit Tests

Run before every commit and in CI:

```bash
cd lambda
pip install -r remediator/requirements.txt -r tests/requirements-dev.txt
pytest tests/ -v --cov=remediator --cov-report=term-missing
```

### Checklist

- [ ] All tests pass (`pytest tests/ -v`)
- [ ] Coverage ≥ 80% on `remediator/handler.py`
- [ ] Dry-run mode: no AWS API calls made when `DRY_RUN=true`
- [ ] Live mode: correct AWS APIs called with correct parameters
- [ ] Missing `instance-id` returns `{"status": "error"}`
- [ ] Unsupported `remediation_action` falls back to `reboot`
- [ ] `get_servicenow_credentials()` raises `ValueError` when secret ID missing
- [ ] Secrets Manager `ClientError` is propagated correctly

---

## Terraform Validation

```bash
cd infra
terraform fmt -check -recursive
terraform init -backend=false
terraform validate
tflint --recursive
```

### Checklist

- [ ] `terraform fmt` reports no diff
- [ ] `terraform validate` exits 0
- [ ] `tflint` reports no errors or warnings
- [ ] All module `variables.tf` have descriptions
- [ ] All module `outputs.tf` have descriptions

---

## Integration / End-to-End Tests

> ⚠️ Run against a **non-production** AWS account only.

### Pre-flight

- [ ] Lambda deployed with `DRY_RUN=true`
- [ ] ServiceNow secret exists in Secrets Manager
- [ ] EventBridge rule is enabled

### Inject a synthetic event

```bash
bash examples/inject-failure.sh i-<TEST_INSTANCE_ID> stopped
```

Expected outcomes (dry-run):
- [ ] Lambda invoked (check CloudWatch Logs)
- [ ] Log line: `[DRY_RUN] Would reboot EC2 instance: i-<TEST_INSTANCE_ID>`
- [ ] Lambda returns `{"status": "success", "dry_run": true}`

### Live remediation test

1. Set `DRY_RUN=false` on the Lambda.
2. Stop a test EC2 instance manually.
3. Wait for EventBridge to trigger Lambda (≤ 30 s).
4. Check CloudWatch Logs for `Rebooting EC2 instance`.
5. Verify instance rebooted in EC2 console.

- [ ] Instance rebooted automatically
- [ ] No false positives on other instances
- [ ] Lambda duration < 10 s (well within 60 s timeout)

---

## Security Notes

### Secrets

- **Never** commit passwords, API keys, or tokens to this repository.
- Store all credentials in AWS Secrets Manager (or SSM Parameter Store SecureString).
- Rotate secrets without redeploying Lambda — credentials are fetched at runtime.
- Use AWS IAM conditions to restrict Secrets Manager access to the Lambda's execution role ARN.

### IAM

- The Lambda execution role follows least-privilege: only the EC2 actions required for remediation are granted.
- EC2 actions are region-scoped via `aws:RequestedRegion` condition.
- Secrets Manager access is scoped to the specific secret ARN prefix.
- Do not attach `AdministratorAccess` or `PowerUserAccess` to the Lambda role.

### CI/CD

- The `validate.yml` workflow contains **no AWS credentials** — it only runs lint and test.
- The `ci-deploy.yml` workflow reads credentials from GitHub Actions Secrets (never hard-coded).
- OIDC-based AWS authentication is recommended over long-lived access keys.
- Branch protection on `main` is strongly recommended: require CI to pass before merge.

### Network

- Lambda runs in the default VPC (or a custom VPC with appropriate security groups).
- If your Lambda needs to call ServiceNow from within a VPC, ensure the VPC has a NAT Gateway or VPC endpoint.
- Consider restricting outbound Lambda traffic to known CIDR ranges.

### Logging

- Lambda logs are retained for `var.log_retention_days` days (default: 30).
- Log groups are encrypted with the default AWS-managed key. For PCI/HIPAA environments, use a customer-managed KMS key.
- Never log the contents of secrets retrieved from Secrets Manager.

### Dry-Run Verification

- Before enabling live remediation (`DRY_RUN=false`) in production, verify dry-run output in a staging environment.
- Confirm the correct `instance-id` values appear in logs before any EC2 API call is made.

---

## Regression Test Scenarios

| Scenario | Expected Behaviour |
|----------|--------------------|
| Event missing `instance-id` | Return `{"status": "error", "reason": "missing instance-id"}` |
| `remediation_action=explode` (unsupported) | Default to `reboot`, log warning |
| Secrets Manager secret not found | `ClientError` raised, Lambda returns error |
| `DRY_RUN=true`, action=`snapshot` | Returns `[]` snapshot list, no EBS API calls |
| `DRY_RUN=true`, action=`ticket` | Returns `None`, no HTTP request made |
| Multiple volumes on instance | One snapshot per volume, all IDs returned |
| Lambda invoked with terminated instance | Normal flow, `instance-id` extracted from event |
