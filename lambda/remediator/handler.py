"""
aws-ec2-autoremediate — Lambda Handler
======================================
Triggered by EventBridge when an EC2 instance enters an unhealthy state.
Supports dry-run mode (DRY_RUN=true) to log actions without executing them.

Environment variables:
  DRY_RUN                   - 'true' to skip execution (default: false)
  SECRETS_MANAGER_SECRET_ID - Secrets Manager secret containing ServiceNow creds
  AWS_REGION_NAME           - AWS region (defaults to Lambda execution region)

Secret JSON schema (in Secrets Manager):
  {
    "username":     "<servicenow-user>",
    "password":     "<servicenow-password>",
    "instance_url": "https://<instance>.service-now.com"
  }
"""

from __future__ import annotations

import json
import logging
import os
from typing import Any

import boto3
from botocore.exceptions import ClientError

logger = logging.getLogger()
logger.setLevel(logging.INFO)

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
DRY_RUN: bool = os.environ.get("DRY_RUN", "false").lower() == "true"
SECRET_ID: str = os.environ.get("SECRETS_MANAGER_SECRET_ID", "")
REGION: str = os.environ.get("AWS_REGION_NAME", os.environ.get("AWS_DEFAULT_REGION", "us-east-1"))

# Remediation actions supported by this handler
SUPPORTED_ACTIONS = {"reboot", "stop", "snapshot", "ticket"}


# ---------------------------------------------------------------------------
# AWS Clients (lazy-initialised so unit tests can patch before first call)
# ---------------------------------------------------------------------------
_ec2_client = None
_sm_client = None


def _ec2() -> Any:
    global _ec2_client
    if _ec2_client is None:
        _ec2_client = boto3.client("ec2", region_name=REGION)
    return _ec2_client


def _sm() -> Any:
    global _sm_client
    if _sm_client is None:
        _sm_client = boto3.client("secretsmanager", region_name=REGION)
    return _sm_client


# ---------------------------------------------------------------------------
# Secrets Manager helper
# ---------------------------------------------------------------------------
def get_servicenow_credentials() -> dict[str, str]:
    """Retrieve ServiceNow credentials from AWS Secrets Manager."""
    if not SECRET_ID:
        raise ValueError(
            "SECRETS_MANAGER_SECRET_ID environment variable is not set. "
            "Configure it via Terraform or SSM Parameter Store."
        )
    try:
        response = _sm().get_secret_value(SecretId=SECRET_ID)
        return json.loads(response["SecretString"])
    except ClientError as exc:
        logger.error("Failed to retrieve secret '%s': %s", SECRET_ID, exc)
        raise


# ---------------------------------------------------------------------------
# Remediation actions
# ---------------------------------------------------------------------------
def reboot_instance(instance_id: str) -> None:
    if DRY_RUN:
        logger.info("[DRY_RUN] Would reboot EC2 instance: %s", instance_id)
        return
    logger.info("Rebooting EC2 instance: %s", instance_id)
    _ec2().reboot_instances(InstanceIds=[instance_id])


def stop_instance(instance_id: str) -> None:
    if DRY_RUN:
        logger.info("[DRY_RUN] Would stop EC2 instance: %s", instance_id)
        return
    logger.info("Stopping EC2 instance: %s", instance_id)
    _ec2().stop_instances(InstanceIds=[instance_id])


def snapshot_instance_volumes(instance_id: str) -> list[str]:
    """Create EBS snapshots for all volumes attached to the instance."""
    if DRY_RUN:
        logger.info("[DRY_RUN] Would snapshot volumes for EC2 instance: %s", instance_id)
        return []

    logger.info("Describing volumes for EC2 instance: %s", instance_id)
    response = _ec2().describe_volumes(
        Filters=[{"Name": "attachment.instance-id", "Values": [instance_id]}]
    )
    snapshot_ids: list[str] = []
    for volume in response.get("Volumes", []):
        volume_id = volume["VolumeId"]
        logger.info("Creating snapshot for volume %s (instance %s)", volume_id, instance_id)
        snap = _ec2().create_snapshot(
            VolumeId=volume_id,
            Description=f"Auto-snapshot from autoremediate for {instance_id}",
            TagSpecifications=[
                {
                    "ResourceType": "snapshot",
                    "Tags": [
                        {"Key": "AutoRemediate", "Value": "true"},
                        {"Key": "SourceInstance", "Value": instance_id},
                    ],
                }
            ],
        )
        snapshot_ids.append(snap["SnapshotId"])
        logger.info("Created snapshot: %s", snap["SnapshotId"])
    return snapshot_ids


def open_servicenow_ticket(instance_id: str, detail: dict) -> str | None:
    """
    Open a ServiceNow incident for the affected EC2 instance.
    Credentials are pulled from Secrets Manager at runtime.
    """
    if DRY_RUN:
        logger.info("[DRY_RUN] Would open ServiceNow ticket for instance: %s", instance_id)
        return None

    try:
        import urllib.request  # stdlib — no extra deps

        creds = get_servicenow_credentials()
        instance_url = creds["instance_url"].rstrip("/")
        username = creds["username"]
        password = creds["password"]

        payload = json.dumps(
            {
                "short_description": f"EC2 AutoRemediation triggered for {instance_id}",
                "description": (
                    f"Instance ID: {instance_id}\n"
                    f"Region: {REGION}\n"
                    f"Event detail: {json.dumps(detail, indent=2)}"
                ),
                "urgency": "2",
                "impact": "2",
                "category": "Cloud Infrastructure",
            }
        ).encode()

        import base64

        token = base64.b64encode(f"{username}:{password}".encode()).decode()
        req = urllib.request.Request(
            url=f"{instance_url}/api/now/table/incident",
            data=payload,
            headers={
                "Content-Type": "application/json",
                "Accept": "application/json",
                "Authorization": f"Basic {token}",
            },
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=10) as resp:  # noqa: S310
            body = json.loads(resp.read())
            ticket_number = body.get("result", {}).get("number")
            logger.info("ServiceNow ticket created: %s", ticket_number)
            return ticket_number
    except Exception as exc:  # noqa: BLE001
        logger.error("Failed to open ServiceNow ticket for %s: %s", instance_id, exc)
        return None


# ---------------------------------------------------------------------------
# Main handler
# ---------------------------------------------------------------------------
def lambda_handler(event: dict, context: Any) -> dict:  # noqa: ARG001
    """
    Entry point for the EC2 autoremediation Lambda.

    Expected EventBridge event shape (EC2 State-change Notification):
    {
      "source": "aws.ec2",
      "detail-type": "EC2 Instance State-change Notification",
      "detail": {
        "instance-id": "i-0abc123def456",
        "state": "stopped"
      }
    }

    Optional override via event["remediation_action"]:
      "reboot" | "stop" | "snapshot" | "ticket"
      Defaults to "reboot".
    """
    logger.info("Received event: %s", json.dumps(event))

    detail = event.get("detail", {})
    instance_id: str = detail.get("instance-id", "")
    state: str = detail.get("state", "unknown")
    action: str = event.get("remediation_action", "reboot").lower()

    if not instance_id:
        logger.error("No instance-id found in event detail. Skipping.")
        return {"status": "error", "reason": "missing instance-id"}

    if action not in SUPPORTED_ACTIONS:
        logger.warning("Unsupported remediation_action '%s'. Defaulting to 'reboot'.", action)
        action = "reboot"

    logger.info(
        "Remediating instance %s (state=%s, action=%s, dry_run=%s)",
        instance_id, state, action, DRY_RUN,
    )

    result: dict[str, Any] = {
        "instance_id": instance_id,
        "state": state,
        "action": action,
        "dry_run": DRY_RUN,
    }

    try:
        if action == "reboot":
            reboot_instance(instance_id)
            result["outcome"] = "rebooted"

        elif action == "stop":
            stop_instance(instance_id)
            result["outcome"] = "stopped"

        elif action == "snapshot":
            snapshot_ids = snapshot_instance_volumes(instance_id)
            result["outcome"] = "snapshots_created"
            result["snapshot_ids"] = snapshot_ids

        elif action == "ticket":
            ticket = open_servicenow_ticket(instance_id, detail)
            result["outcome"] = "ticket_opened"
            result["ticket_number"] = ticket

        result["status"] = "success"

    except ClientError as exc:
        logger.error("AWS API error during remediation: %s", exc)
        result["status"] = "error"
        result["reason"] = str(exc)

    logger.info("Remediation result: %s", json.dumps(result))
    return result
