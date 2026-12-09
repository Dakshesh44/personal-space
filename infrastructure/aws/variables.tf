variable "aws_region" { type = string default = "ap-south-1" }
variable "bucket_name" { type = string description = "Globally unique bucket name for encrypted sync envelopes." }
variable "user_pool_name" { type = string default = "personal-space" }
