#!/usr/bin/env bash
###############################################################################
# inject-failure.sh — Inject a synthetic EC2 state-change event into EventBridge
# or directly invoke the Lambda for testing purposes.
#
# Usage:
#   bash examples/inject-failure.sh <instance-id> [state] [action]
#
# Arguments:
#   instance-id   EC2 instance ID to include in the event (e.g. i-0abc123)
#   state         Instance state: stopped | terminated (default: stopped)
#   action        remediation_action: reboot | stop | snapshot | ticket
#                 (default: reboot)
#
# Examples:
#   bash examples/inject-failure.sh i-0abc123def456789a
#   bash examples/inject-failure.sh i-0abc123def456789a stopped snapshot
#   bash examples/inject-failure.sh i-0abc123def456789a terminated ticket
#
# Requires:
#   AWS CLI configured with permissions to invoke Lambda or put EventBridge events
#   LAMBDA_FUNCTION_NAME env var (or set below as default)
###############################################################################

set -euo pipefail

INSTANCE_ID="${1:?Usage: $0 <instance-id> [state] [action]}"
STATE="${2:-stopped}"
ACTION="${3:-reboot}"
LAMBDA_FUNCTION="${LAMBDA_FUNCTION_NAME:-dev-ec2-remediator}"
REGION="${AWS_REGION_NAME:-us-east-1}"

echo "==> Injecting EC2 failure event"
echo "    Instance  : ${INSTANCE_ID}"
echo "    State     : ${STATE}"
echo "    Action    : ${ACTION}"
echo "    Lambda    : ${LAMBDA_FUNCTION}"
echo "    Region    : ${REGION}"
echo ""

# ── Build the event payload ───────────────────────────────────────────────────
PAYLOAD=$(cat <<EOF
{
  "source": "aws.ec2",
  "detail-type": "EC2 Instance State-change Notification",
  "detail": {
    "instance-id": "${INSTANCE_ID}",
    "state": "${STATE}"
  },
  "remediation_action": "${ACTION}"
}
EOF
)

# ── Write to a temp file (AWS CLI needs a file for binary payloads) ───────────
TMPFILE="$(mktemp /tmp/ec2-event-XXXXXX.json)"
trap 'rm -f "${TMPFILE}"' EXIT
echo "${PAYLOAD}" > "${TMPFILE}"

echo "==> Invoking Lambda directly..."
echo ""

RESPONSE_FILE="$(mktemp /tmp/lambda-response-XXXXXX.json)"
trap 'rm -f "${RESPONSE_FILE}"' EXIT

aws lambda invoke \
  --function-name "${LAMBDA_FUNCTION}" \
  --region "${REGION}" \
  --payload "file://${TMPFILE}" \
  --cli-binary-format raw-in-base64-out \
  --log-type Tail \
  "${RESPONSE_FILE}" \
  | python3 -c "
import sys, json, base64
r = json.load(sys.stdin)
print('Status code:', r.get('StatusCode'))
if 'LogResult' in r:
    print('')
    print('==> Last 4KB of Lambda logs:')
    print(base64.b64decode(r['LogResult']).decode())
"

echo ""
echo "==> Lambda response payload:"
cat "${RESPONSE_FILE}" | python3 -m json.tool

echo ""
echo "==> Done. Check CloudWatch Logs for full output:"
echo "    aws logs tail /aws/lambda/${LAMBDA_FUNCTION} --follow --region ${REGION}"
