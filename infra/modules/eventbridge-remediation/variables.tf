###############################################################################
# Module: eventbridge-remediation — Variables
###############################################################################

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "lambda_function_arn" {
  description = "ARN of the Lambda function to invoke on remediation events"
  type        = string
}

variable "event_bus_name" {
  description = "EventBridge event bus name"
  type        = string
  default     = "default"
}
