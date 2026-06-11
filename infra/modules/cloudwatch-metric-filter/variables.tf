###############################################################################
# Module: cloudwatch-metric-filter — Variables
###############################################################################

variable "environment" {
  description = "Deployment environment"
  type        = string
}

variable "log_group_name" {
  description = "CloudWatch Log Group to attach the metric filter to"
  type        = string
}

variable "filter_pattern" {
  description = "CloudWatch Logs filter pattern"
  type        = string
  default     = "{ $.detail.state = \"stopped\" }"
}

variable "metric_name" {
  description = "Name of the CloudWatch custom metric"
  type        = string
  default     = "EC2StatusCheckFailed"
}

variable "metric_namespace" {
  description = "CloudWatch metric namespace"
  type        = string
  default     = "AutoRemediation/EC2"
}

variable "alarm_name" {
  description = "Name of the CloudWatch alarm"
  type        = string
}

variable "alarm_description" {
  description = "Human-readable alarm description"
  type        = string
  default     = "EC2 autoremediation alarm"
}

variable "threshold" {
  description = "Alarm threshold value"
  type        = number
  default     = 1
}

variable "evaluation_periods" {
  description = "Number of periods to evaluate"
  type        = number
  default     = 1
}

variable "sns_topic_arn" {
  description = "ARN of the SNS topic to notify on alarm state change"
  type        = string
}
