#!/usr/bin/env bash
###############################################################################
# build_lambda.sh — Build the Lambda deployment ZIP artifact
#
# Output: infra/lambda/build/remediate_ec2.zip
#
# Usage:
#   bash tools/build_lambda.sh
#   bash tools/build_lambda.sh --clean   # Remove build dir first
###############################################################################

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SRC_DIR="${REPO_ROOT}/lambda/remediator"
BUILD_DIR="${REPO_ROOT}/infra/lambda/build"
ZIP_NAME="remediate_ec2.zip"
ZIP_PATH="${BUILD_DIR}/${ZIP_NAME}"
REQUIREMENTS="${SRC_DIR}/requirements.txt"

# ── Parse args ──────────────────────────────────────────────────────────────
CLEAN=false
for arg in "$@"; do
  case "$arg" in
    --clean) CLEAN=true ;;
    *) echo "Unknown argument: $arg" && exit 1 ;;
  esac
done

echo "==> aws-ec2-autoremediate Lambda builder"
echo "    Source : ${SRC_DIR}"
echo "    Output : ${ZIP_PATH}"

# ── Clean ────────────────────────────────────────────────────────────────────
if [ "$CLEAN" = true ] && [ -d "${BUILD_DIR}" ]; then
  echo "==> Cleaning build directory..."
  rm -rf "${BUILD_DIR}"
fi

# ── Prepare build directory ──────────────────────────────────────────────────
mkdir -p "${BUILD_DIR}"

# ── Create a temp staging area ───────────────────────────────────────────────
STAGE_DIR="$(mktemp -d)"
trap 'rm -rf "${STAGE_DIR}"' EXIT

echo "==> Staging to ${STAGE_DIR}"

# Copy handler source
cp -r "${SRC_DIR}/." "${STAGE_DIR}/"

# Install runtime dependencies into the staging directory
if [ -f "${REQUIREMENTS}" ]; then
  echo "==> Installing Python dependencies..."
  pip install \
    --quiet \
    --target "${STAGE_DIR}" \
    --requirement "${REQUIREMENTS}" \
    --upgrade
else
  echo "    No requirements.txt found — skipping pip install"
fi

# Remove unnecessary files to keep the ZIP lean
echo "==> Removing unnecessary files..."
find "${STAGE_DIR}" -type d -name "__pycache__"       -exec rm -rf {} + 2>/dev/null || true
find "${STAGE_DIR}" -type d -name "*.dist-info"       -exec rm -rf {} + 2>/dev/null || true
find "${STAGE_DIR}" -type d -name "*.egg-info"        -exec rm -rf {} + 2>/dev/null || true
find "${STAGE_DIR}" -type d -name "tests"             -exec rm -rf {} + 2>/dev/null || true
find "${STAGE_DIR}" -name "*.pyc"                     -delete 2>/dev/null || true
find "${STAGE_DIR}" -name "*.pyo"                     -delete 2>/dev/null || true

# ── Create ZIP ───────────────────────────────────────────────────────────────
echo "==> Creating ZIP artifact..."
(cd "${STAGE_DIR}" && zip -r -q "${ZIP_PATH}" .)

ZIP_SIZE=$(du -sh "${ZIP_PATH}" | cut -f1)
echo "==> Done: ${ZIP_PATH} (${ZIP_SIZE})"
echo ""
echo "Deploy via Terraform:"
echo "  cd infra && terraform apply -var-file=\"terraform.tfvars\""
echo ""
echo "Or test locally with:"
echo "  bash tools/deploy_local_test.sh"
