###############################################################################
# aws-ec2-autoremediate — Root Terraform Configuration
###############################################################################

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }

  # Uncomment and configure for remote state:
  # backend "s3" {
  #   bucket         = "your-terraform-state-bucket"
  #   key            = "aws-ec2-autoremediate/terraform.tfstate"
  #   region         = var.aws_region
  #   dynamodb_table = "terraform-state-lock"
  #   encrypt        = true
  # }
}

provider "aws" {
  region = var.aws_region

  default_tags {
    tags = {
      Project     = "aws-ec2-autoremediate"
      Environment = var.environment
      ManagedBy   = "Terraform"
    }
  }
}

###############################################################################
# CloudWatch Metric Filter Module
###############################################################################
module "cloudwatch_metric_filter" {
  source = "./modules/cloudwatch-metric-filter"

  log_group_name    = var.log_group_name
  metric_name       = var.metric_name
  metric_namespace  = var.metric_namespace
  alarm_name        = "${var.environment}-ec2-status-check-failed"
  alarm_description = "Triggers EC2 autoremediation when StatusCheckFailed metric exceeds threshold"
  threshold         = var.alarm_threshold
  evaluation_periods = var.alarm_evaluation_periods
  sns_topic_arn     = module.eventbridge_remediation.sns_topic_arn
  environment       = var.environment
}

###############################################################################
# EventBridge Remediation Module
###############################################################################
module "eventbridge_remediation" {
  source = "./modules/eventbridge-remediation"

  environment          = var.environment
  lambda_function_arn  = module.lambda_remediator.function_arn
  event_bus_name       = var.event_bus_name
}

###############################################################################
# Lambda Remediator Module
###############################################################################
module "lambda_remediator" {
  source = "./modules/lambda-remediator"

  environment              = var.environment
  function_name            = "${var.environment}-ec2-remediator"
  lambda_zip_path          = "${path.module}/lambda/build/remediate_ec2.zip"
  handler                  = "handler.lambda_handler"
  runtime                  = "python3.11"
  timeout                  = var.lambda_timeout
  memory_size              = var.lambda_memory_size
  dry_run                  = var.dry_run
  secrets_manager_secret_id = var.servicenow_secret_id
  aws_region               = var.aws_region
  log_retention_days       = var.log_retention_days
}
