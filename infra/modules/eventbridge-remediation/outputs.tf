###############################################################################
# Module: eventbridge-remediation — Outputs
###############################################################################

output "rule_arn" {
  description = "ARN of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.ec2_remediation.arn
}

output "rule_name" {
  description = "Name of the EventBridge rule"
  value       = aws_cloudwatch_event_rule.ec2_remediation.name
}

output "sns_topic_arn" {
  description = "ARN of the SNS topic receiving CloudWatch Alarm notifications"
  value       = aws_sns_topic.remediation.arn
}
