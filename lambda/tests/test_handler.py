"""
Unit tests for aws-ec2-autoremediate Lambda handler.
Run with: pytest lambda/tests/ -v
"""

from __future__ import annotations

import importlib
import json
import os
import sys
from unittest.mock import MagicMock, patch

import pytest

# Ensure remediator is importable
sys.path.insert(0, os.path.join(os.path.dirname(__file__), "..", "remediator"))


# ---------------------------------------------------------------------------
# Helper: reload handler with patched global clients
# ---------------------------------------------------------------------------
def _get_handler_module(dry_run: bool = True, secret_id: str = "test/sn"):
    os.environ["DRY_RUN"] = "true" if dry_run else "false"
    os.environ["SECRETS_MANAGER_SECRET_ID"] = secret_id
    os.environ["AWS_REGION_NAME"] = "us-east-1"
    import handler
    importlib.reload(handler)
    return handler


# ===========================================================================
# DRY-RUN MODE TESTS
# ===========================================================================

class TestDryRunMode:
    """All actions should log but not call AWS APIs when DRY_RUN=true."""

    def setup_method(self):
        self.h = _get_handler_module(dry_run=True)

    def test_reboot_dry_run_does_not_call_api(self, mock_ec2_client, caplog):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            self.h.reboot_instance("i-0abc123def456789a")
        mock_ec2_client.reboot_instances.assert_not_called()

    def test_stop_dry_run_does_not_call_api(self, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            self.h.stop_instance("i-0abc123def456789a")
        mock_ec2_client.stop_instances.assert_not_called()

    def test_snapshot_dry_run_returns_empty_list(self, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.snapshot_instance_volumes("i-0abc123def456789a")
        assert result == []
        mock_ec2_client.describe_volumes.assert_not_called()

    def test_ticket_dry_run_returns_none(self):
        result = self.h.open_servicenow_ticket("i-0abc123def456789a", {"state": "stopped"})
        assert result is None

    def test_lambda_handler_dry_run_reboot(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["status"] == "success"
        assert result["dry_run"] is True
        assert result["action"] == "reboot"
        mock_ec2_client.reboot_instances.assert_not_called()

    def test_lambda_handler_dry_run_snapshot(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        ec2_stopped_event["remediation_action"] = "snapshot"
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["status"] == "success"
        assert result["outcome"] == "snapshots_created"
        assert result["snapshot_ids"] == []


# ===========================================================================
# LIVE MODE TESTS (mocked AWS calls)
# ===========================================================================

class TestLiveMode:
    """Actions should call AWS APIs when DRY_RUN=false."""

    def setup_method(self):
        self.h = _get_handler_module(dry_run=False)

    def test_reboot_calls_ec2_api(self, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            self.h.reboot_instance("i-0abc123def456789a")
        mock_ec2_client.reboot_instances.assert_called_once_with(
            InstanceIds=["i-0abc123def456789a"]
        )

    def test_stop_calls_ec2_api(self, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            self.h.stop_instance("i-0abc123def456789a")
        mock_ec2_client.stop_instances.assert_called_once_with(
            InstanceIds=["i-0abc123def456789a"]
        )

    def test_snapshot_creates_snapshots_for_all_volumes(self, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            snap_ids = self.h.snapshot_instance_volumes("i-0abc123def456789a")
        assert len(snap_ids) == 2
        assert "snap-0aaaaa1111111111a" in snap_ids
        assert "snap-0bbbbb2222222222b" in snap_ids
        assert mock_ec2_client.create_snapshot.call_count == 2

    def test_lambda_handler_live_reboot(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["status"] == "success"
        assert result["dry_run"] is False
        mock_ec2_client.reboot_instances.assert_called_once()

    def test_lambda_handler_live_stop(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        ec2_stopped_event["remediation_action"] = "stop"
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["status"] == "success"
        assert result["outcome"] == "stopped"
        mock_ec2_client.stop_instances.assert_called_once()

    def test_lambda_handler_live_snapshot(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        ec2_stopped_event["remediation_action"] = "snapshot"
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["status"] == "success"
        assert result["outcome"] == "snapshots_created"
        assert len(result["snapshot_ids"]) == 2


# ===========================================================================
# EDGE CASES
# ===========================================================================

class TestEdgeCases:
    """Event parsing, missing fields, unsupported actions."""

    def setup_method(self):
        self.h = _get_handler_module(dry_run=True)

    def test_missing_instance_id_returns_error(self, lambda_context):
        event = {"source": "aws.ec2", "detail": {"state": "stopped"}}
        result = self.h.lambda_handler(event, lambda_context)
        assert result["status"] == "error"
        assert "missing instance-id" in result["reason"]

    def test_unsupported_action_defaults_to_reboot(self, ec2_stopped_event, lambda_context, mock_ec2_client):
        ec2_stopped_event["remediation_action"] = "explode"
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_stopped_event, lambda_context)
        assert result["action"] == "reboot"
        assert result["status"] == "success"

    def test_event_without_detail_key(self, lambda_context):
        result = self.h.lambda_handler({}, lambda_context)
        assert result["status"] == "error"

    def test_secrets_manager_missing_secret_id(self, monkeypatch):
        monkeypatch.setenv("SECRETS_MANAGER_SECRET_ID", "")
        importlib.reload(self.h)
        with pytest.raises(ValueError, match="SECRETS_MANAGER_SECRET_ID"):
            self.h.get_servicenow_credentials()

    def test_terminated_instance_handled(self, ec2_terminated_event, lambda_context, mock_ec2_client):
        with patch.object(self.h, "_ec2", return_value=mock_ec2_client):
            result = self.h.lambda_handler(ec2_terminated_event, lambda_context)
        assert result["status"] == "success"
        assert result["instance_id"] == "i-0deadbeef0000001"


# ===========================================================================
# SECRETS MANAGER TESTS
# ===========================================================================

class TestSecretsManager:
    def setup_method(self):
        self.h = _get_handler_module(dry_run=False, secret_id="test/sn")

    def test_get_credentials_returns_dict(self, mock_sm_client):
        with patch.object(self.h, "_sm", return_value=mock_sm_client):
            creds = self.h.get_servicenow_credentials()
        assert creds["username"] == "snow_user"
        assert "instance_url" in creds

    def test_get_credentials_raises_on_client_error(self, mock_sm_client):
        from botocore.exceptions import ClientError
        mock_sm_client.get_secret_value.side_effect = ClientError(
            {"Error": {"Code": "ResourceNotFoundException", "Message": "Not found"}},
            "GetSecretValue",
        )
        with patch.object(self.h, "_sm", return_value=mock_sm_client):
            with pytest.raises(ClientError):
                self.h.get_servicenow_credentials()
