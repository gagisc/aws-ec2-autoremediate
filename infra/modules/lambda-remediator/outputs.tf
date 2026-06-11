###############################################################################
# Module: lambda-remediator — Outputs
###############################################################################

output "function_arn" {
  description = "ARN of the Lambda remediator function"
  value       = aws_lambda_function.remediator.arn
}

output "function_name" {
  description = "Name of the Lambda remediator function"
  value       = aws_lambda_function.remediator.function_name
}

output "role_arn" {
  description = "ARN of the Lambda execution role"
  value       = aws_iam_role.remediator.arn
}

output "log_group_name" {
  description = "CloudWatch log group name for Lambda logs"
  value       = aws_cloudwatch_log_group.remediator.name
}
