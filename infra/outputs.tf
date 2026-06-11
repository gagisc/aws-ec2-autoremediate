###############################################################################
# aws-ec2-autoremediate — Root Outputs
###############################################################################

output "lambda_function_arn" {
  description = "ARN of the EC2 remediator Lambda function"
  value       = module.lambda_remediator.function_arn
}

output "lambda_function_name" {
  description = "Name of the EC2 remediator Lambda function"
  value       = module.lambda_remediator.function_name
}

output "eventbridge_rule_arn" {
  description = "ARN of the EventBridge rule that triggers remediation"
  value       = module.eventbridge_remediation.rule_arn
}

output "cloudwatch_alarm_arn" {
  description = "ARN of the CloudWatch alarm"
  value       = module.cloudwatch_metric_filter.alarm_arn
}

output "sns_topic_arn" {
  description = "ARN of the SNS topic used for alarm notifications"
  value       = module.eventbridge_remediation.sns_topic_arn
}
