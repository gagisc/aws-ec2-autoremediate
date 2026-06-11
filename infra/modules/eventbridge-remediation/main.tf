###############################################################################
# Module: eventbridge-remediation
# Creates an SNS topic, EventBridge rule, and Lambda permission
###############################################################################

###############################################################################
# SNS Topic — receives CloudWatch Alarm notifications
###############################################################################
terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

resource "aws_sns_topic" "remediation" {
  name              = "${var.environment}-ec2-remediation"
  kms_master_key_id = "alias/aws/sns"

  tags = {
    Environment = var.environment
    Module      = "eventbridge-remediation"
  }
}

###############################################################################
# SNS → EventBridge subscription
# When the alarm fires it publishes to SNS; SNS triggers the EventBridge rule
# via an SQS-backed pattern. Alternatively, use direct EventBridge event patterns.
###############################################################################

# EventBridge rule matching EC2 StateChange events from CloudTrail / Health
resource "aws_cloudwatch_event_rule" "ec2_remediation" {
  name           = "${var.environment}-ec2-autoremediation"
  description    = "Route EC2 unhealthy events to the remediator Lambda"
  event_bus_name = var.event_bus_name

  event_pattern = jsonencode({
    source      = ["aws.ec2"]
    detail-type = ["EC2 Instance State-change Notification"]
    detail = {
      state = ["stopped", "terminated"]
    }
  })

  tags = {
    Environment = var.environment
    Module      = "eventbridge-remediation"
  }
}

resource "aws_cloudwatch_event_target" "lambda" {
  rule           = aws_cloudwatch_event_rule.ec2_remediation.name
  event_bus_name = var.event_bus_name
  target_id      = "ec2RemediatorLambda"
  arn            = var.lambda_function_arn
}

###############################################################################
# Allow EventBridge to invoke the Lambda function
###############################################################################
resource "aws_lambda_permission" "eventbridge" {
  statement_id  = "AllowEventBridgeInvoke"
  action        = "lambda:InvokeFunction"
  function_name = var.lambda_function_arn
  principal     = "events.amazonaws.com"
  source_arn    = aws_cloudwatch_event_rule.ec2_remediation.arn
}
