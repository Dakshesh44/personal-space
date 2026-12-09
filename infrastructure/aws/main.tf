terraform {
  required_version = ">= 1.6.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

resource "aws_s3_bucket" "sync" {
  bucket = var.bucket_name
}

resource "aws_s3_bucket_public_access_block" "sync" {
  bucket                  = aws_s3_bucket.sync.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_server_side_encryption_configuration" "sync" {
  bucket = aws_s3_bucket.sync.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_versioning" "sync" {
  bucket = aws_s3_bucket.sync.id
  versioning_configuration { status = "Enabled" }
}

resource "aws_cognito_user_pool" "personal_space" {
  name = var.user_pool_name
  username_attributes = ["email"]
  auto_verified_attributes = ["email"]
}

output "sync_bucket" { value = aws_s3_bucket.sync.bucket }
output "cognito_user_pool_id" { value = aws_cognito_user_pool.personal_space.id }
