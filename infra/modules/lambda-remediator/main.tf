###############################################################################
# Module: lambda-remediator
# IAM role, Lambda function, log group, and Secrets Manager read permission
###############################################################################

###############################################################################
# IAM Role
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

data "aws_iam_policy_document" "assume_role" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["lambda.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "remediator" {
  name               = "${var.environment}-ec2-remediator-role"
  assume_role_policy = data.aws_iam_policy_document.assume_role.json

  tags = {
    Environment = var.environment
    Module      = "lambda-remediator"
  }
}

###############################################################################
# IAM Policy — EC2 + Secrets Manager + CloudWatch Logs
###############################################################################
data "aws_iam_policy_document" "remediator" {
  # EC2 remediation actions
  statement {
    sid    = "EC2Remediation"
    effect = "Allow"
    actions = [
      "ec2:DescribeInstances",
      "ec2:RebootInstances",
      "ec2:StopInstances",
      "ec2:StartInstances",
      "ec2:CreateSnapshot",
      "ec2:DescribeVolumes",
      "ec2:CreateTags",
    ]
    resources = ["*"]

    condition {
      test     = "StringEquals"
      variable = "aws:RequestedRegion"
      values   = [var.aws_region]
    }
  }

  # Read ServiceNow credentials from Secrets Manager
  statement {
    sid    = "SecretsManagerRead"
    effect = "Allow"
    actions = [
      "secretsmanager:GetSecretValue",
      "secretsmanager:DescribeSecret",
    ]
    resources = [
      "arn:aws:secretsmanager:${var.aws_region}:*:secret:${var.secrets_manager_secret_id}*"
    ]
  }

  # CloudWatch Logs
  statement {
    sid    = "CloudWatchLogs"
    effect = "Allow"
    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents",
    ]
    resources = ["arn:aws:logs:${var.aws_region}:*:*"]
  }
}

resource "aws_iam_role_policy" "remediator" {
  name   = "${var.environment}-ec2-remediator-policy"
  role   = aws_iam_role.remediator.id
  policy = data.aws_iam_policy_document.remediator.json
}

###############################################################################
# CloudWatch Log Group
###############################################################################
resource "aws_cloudwatch_log_group" "remediator" {
  name              = "/aws/lambda/${var.function_name}"
  retention_in_days = var.log_retention_days

  tags = {
    Environment = var.environment
    Module      = "lambda-remediator"
  }
}

###############################################################################
# Lambda Function
###############################################################################
resource "aws_lambda_function" "remediator" {
  function_name    = var.function_name
  filename         = var.lambda_zip_path
  source_code_hash = filebase64sha256(var.lambda_zip_path)
  handler          = var.handler
  runtime          = var.runtime
  timeout          = var.timeout
  memory_size      = var.memory_size
  role             = aws_iam_role.remediator.arn

  environment {
    variables = {
      DRY_RUN                   = tostring(var.dry_run)
      SECRETS_MANAGER_SECRET_ID = var.secrets_manager_secret_id
      AWS_REGION_NAME           = var.aws_region
    }
  }

  depends_on = [
    aws_cloudwatch_log_group.remediator,
    aws_iam_role_policy.remediator,
  ]

  tags = {
    Environment = var.environment
    Module      = "lambda-remediator"
  }
}
