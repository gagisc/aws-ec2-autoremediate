###############################################################################
# Module: cloudwatch-metric-filter
# Creates a CloudWatch Metric Filter + Alarm for EC2 StatusCheckFailed events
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
resource "aws_cloudwatch_log_metric_filter" "ec2_status_check" {
  name           = "${var.environment}-ec2-status-check-failed"
  pattern        = var.filter_pattern
  log_group_name = var.log_group_name

  metric_transformation {
    name          = var.metric_name
    namespace     = var.metric_namespace
    value         = "1"
    default_value = "0"
    unit          = "Count"
  }
}

resource "aws_cloudwatch_metric_alarm" "ec2_status_check" {
  alarm_name          = var.alarm_name
  alarm_description   = var.alarm_description
  comparison_operator = "GreaterThanOrEqualToThreshold"
  evaluation_periods  = var.evaluation_periods
  metric_name         = var.metric_name
  namespace           = var.metric_namespace
  period              = 60
  statistic           = "Sum"
  threshold           = var.threshold
  treat_missing_data  = "notBreaching"

  alarm_actions = [var.sns_topic_arn]
  ok_actions    = [var.sns_topic_arn]

  tags = {
    Environment = var.environment
    Module      = "cloudwatch-metric-filter"
  }
}
