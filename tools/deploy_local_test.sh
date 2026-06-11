#!/usr/bin/env bash
###############################################################################
# deploy_local_test.sh — Invoke the Lambda handler locally using AWS SAM CLI
# or a plain Python subprocess for quick iteration without deploying to AWS.
#
# Usage:
#   bash tools/deploy_local_test.sh [EVENT_FILE]
#
# Arguments:
#   EVENT_FILE   Path to a JSON event file (default: examples/sample-event.json)
#
# Requirements:
#   - Python >= 3.11 in PATH
#   - pip install -r lambda/remediator/requirements.txt (runtime deps)
#   - DRY_RUN=true is enforced locally — no AWS API calls will be made
#   - AWS credentials must be configured if you want to test Secrets Manager
###############################################################################

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
HANDLER_DIR="${REPO_ROOT}/lambda/remediator"
EVENT_FILE="${1:-${REPO_ROOT}/examples/sample-event.json}"

# ── Safety: always dry-run locally ───────────────────────────────────────────
export DRY_RUN="true"
export SECRETS_MANAGER_SECRET_ID="${SECRETS_MANAGER_SECRET_ID:-local/test/servicenow}"
export AWS_REGION_NAME="${AWS_REGION_NAME:-us-east-1}"
# Prevent boto3 from attempting real AWS calls (override with real creds if needed)
export AWS_DEFAULT_REGION="${AWS_REGION_NAME}"

echo "==> Local Lambda test runner"
echo "    Event file : ${EVENT_FILE}"
echo "    DRY_RUN    : ${DRY_RUN}"
echo "    Secret ID  : ${SECRETS_MANAGER_SECRET_ID}"
echo ""

if [ ! -f "${EVENT_FILE}" ]; then
  echo "ERROR: Event file not found: ${EVENT_FILE}"
  echo "Create one or use examples/inject-failure.sh to generate events."
  exit 1
fi

# ── Install deps if needed ────────────────────────────────────────────────────
if ! python -c "import boto3" 2>/dev/null; then
  echo "==> Installing runtime dependencies..."
  pip install -q -r "${HANDLER_DIR}/requirements.txt"
fi

# ── Run handler inline ────────────────────────────────────────────────────────
echo "==> Invoking handler.lambda_handler..."
echo ""

python - <<PYEOF
import sys, json, os

sys.path.insert(0, "${HANDLER_DIR}")

# Load and invoke
with open("${EVENT_FILE}") as f:
    event = json.load(f)

# Minimal mock context
class Context:
    function_name = "local-test-ec2-remediator"
    aws_request_id = "local-0000-0000"
    memory_limit_in_mb = 256
    def get_remaining_time_in_millis(self): return 60_000

import handler
result = handler.lambda_handler(event, Context())

print("")
print("==> Handler result:")
print(json.dumps(result, indent=2))
PYEOF
