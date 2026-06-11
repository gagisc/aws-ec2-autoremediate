"""
Pytest configuration and shared fixtures for aws-ec2-autoremediate unit tests.
"""

from __future__ import annotations

import json
import os
import sys
from unittest.mock import MagicMock, patch

import pytest

# Ensure the remediator package is importable without installation
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "remediator"))


# ---------------------------------------------------------------------------
# Sample EventBridge events
# ---------------------------------------------------------------------------

@pytest.fixture
def ec2_stopped_event():
    """Minimal EventBridge EC2 State-change Notification for a stopped instance."""
    return {
        "source": "aws.ec2",
        "detail-type": "EC2 Instance State-change Notification",
        "detail": {
            "instance-id": "i-0abc123def456789a",
            "state": "stopped",
        },
    }


@pytest.fixture
def ec2_terminated_event():
    return {
        "source": "aws.ec2",
        "detail-type": "EC2 Instance State-change Notification",
        "detail": {
            "instance-id": "i-0deadbeef0000001",
            "state": "terminated",
        },
    }


@pytest.fixture
def dry_run_env(monkeypatch):
    """Set DRY_RUN=true for the duration of a test."""
    monkeypatch.setenv("DRY_RUN", "true")
    monkeypatch.setenv("SECRETS_MANAGER_SECRET_ID", "test/autoremediate/servicenow")
    monkeypatch.setenv("AWS_REGION_NAME", "us-east-1")
    # Reload module so env vars are picked up
    import importlib
    import handler as h
    importlib.reload(h)
    yield h
    # Reload back to defaults after test
    monkeypatch.delenv("DRY_RUN", raising=False)
    importlib.reload(h)


@pytest.fixture
def live_env(monkeypatch):
    """Set DRY_RUN=false (live mode)."""
    monkeypatch.setenv("DRY_RUN", "false")
    monkeypatch.setenv("SECRETS_MANAGER_SECRET_ID", "test/autoremediate/servicenow")
    monkeypatch.setenv("AWS_REGION_NAME", "us-east-1")
    import importlib
    import handler as h
    importlib.reload(h)
    yield h
    monkeypatch.delenv("DRY_RUN", raising=False)
    importlib.reload(h)


@pytest.fixture
def mock_ec2_client():
    """Return a MagicMock pre-configured as a boto3 EC2 client."""
    client = MagicMock()
    client.reboot_instances.return_value = {}
    client.stop_instances.return_value = {"StoppingInstances": []}
    client.describe_volumes.return_value = {
        "Volumes": [
            {"VolumeId": "vol-0aaaaaaaaaaaaaaa1"},
            {"VolumeId": "vol-0bbbbbbbbbbbbbbb2"},
        ]
    }
    client.create_snapshot.side_effect = [
        {"SnapshotId": "snap-0aaaaa1111111111a"},
        {"SnapshotId": "snap-0bbbbb2222222222b"},
    ]
    return client


@pytest.fixture
def mock_sm_client():
    """Return a MagicMock pre-configured as a boto3 Secrets Manager client."""
    client = MagicMock()
    client.get_secret_value.return_value = {
        "SecretString": json.dumps(
            {
                "username": "snow_user",
                "password": "snow_pass",  # noqa: S106 — test fixture only
                "instance_url": "https://test.service-now.com",
            }
        )
    }
    return client


@pytest.fixture
def lambda_context():
    """Minimal mock Lambda context object."""
    ctx = MagicMock()
    ctx.function_name = "test-ec2-remediator"
    ctx.aws_request_id = "test-request-id-0000"
    ctx.memory_limit_in_mb = 256
    ctx.get_remaining_time_in_millis.return_value = 30_000
    return ctx
