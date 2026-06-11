###############################################################################
# Module: lambda-remediator — Variables
###############################################################################

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "function_name" {
  description = "Lambda function name"
  type        = string
}

variable "lambda_zip_path" {
  description = "Local path to the Lambda deployment zip"
  type        = string
}

variable "handler" {
  description = "Lambda handler (module.function)"
  type        = string
  default     = "handler.lambda_handler"
}

variable "runtime" {
  description = "Lambda runtime"
  type        = string
  default     = "python3.11"
}

variable "timeout" {
  description = "Lambda timeout in seconds"
  type        = number
  default     = 60
}

variable "memory_size" {
  description = "Lambda memory in MB"
  type        = number
  default     = 256
}

variable "dry_run" {
  description = "If true, Lambda logs actions without executing them"
  type        = bool
  default     = false
}

variable "secrets_manager_secret_id" {
  description = "Secrets Manager secret ID for ServiceNow credentials"
  type        = string
}

variable "aws_region" {
  description = "AWS region"
  type        = string
}

variable "log_retention_days" {
  description = "Lambda CloudWatch log retention in days"
  type        = number
  default     = 30
}
