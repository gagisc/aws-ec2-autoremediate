###############################################################################
# Module: cloudwatch-metric-filter — Outputs
###############################################################################

output "alarm_arn" {
  description = "ARN of the CloudWatch alarm"
  value       = aws_cloudwatch_metric_alarm.ec2_status_check.arn
}

output "alarm_name" {
  description = "Name of the CloudWatch alarm"
  value       = aws_cloudwatch_metric_alarm.ec2_status_check.alarm_name
}

output "metric_filter_id" {
  description = "ID of the CloudWatch metric filter"
  value       = aws_cloudwatch_log_metric_filter.ec2_status_check.id
}
