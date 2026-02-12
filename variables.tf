variable "aws_region" {
  description = "AWS region for infrastructure"
  type        = string
  default     = "ap-northeast-1"
}

variable "environment" {
  description = "Environment name"
  type        = string
  default     = "dev"
}

variable "vpc_name" {
  description = "Name of the VPC for SSM parameter path (e.g., 'shared' for cross-project use)"
  type        = string
  default     = "shared"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
  default     = "10.0.0.0/16"
}
