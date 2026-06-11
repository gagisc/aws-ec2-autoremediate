###############################################################################
# aws-ec2-autoremediate — Root Variables
###############################################################################

variable "aws_region" {
  description = "AWS region to deploy resources into"
  type        = string
  default     = "us-east-1"
}

variable "environment" {
  description = "Deployment environment (e.g. dev, staging, prod)"
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch Log Group name to attach the metric filter to"
  type        = string
}

variable "metric_name" {
  description = "Name of the CloudWatch custom metric to publish"
  type        = string
  default     = "EC2StatusCheckFailed"
}

variable "metric_namespace" {
  description = "CloudWatch metric namespace"
  type        = string
  default     = "AutoRemediation/EC2"
}

variable "alarm_threshold" {
  description = "Alarm threshold: number of StatusCheckFailed events to trigger remediation"
  type        = number
  default     = 1
}

variable "alarm_evaluation_periods" {
  description = "Number of evaluation periods before the alarm fires"
  type        = number
  default     = 1
}

variable "event_bus_name" {
  description = "EventBridge event bus name (use 'default' for the default bus)"
  type        = string
  default     = "default"
}

variable "lambda_timeout" {
  description = "Lambda function timeout in seconds"
  type        = number
  default     = 60
}

variable "lambda_memory_size" {
  description = "Lambda function memory allocation in MB"
  type        = number
  default     = 256
}

variable "dry_run" {
  description = "If true, Lambda logs intended actions without executing them"
  type        = bool
  default     = false
}

variable "servicenow_secret_id" {
  description = "AWS Secrets Manager secret ID containing ServiceNow credentials"
  type        = string
  # Example: "prod/autoremediate/servicenow"
  # The secret JSON must contain: { \"username\": \"...\", \"password\": \"...\", \"instance_url\": \"...\" }
}

variable "log_retention_days" {
  description = "CloudWatch log retention in days for the Lambda log group"
  type        = number
  default     = 30
}
