variable "environment" {
  description = "Environment name"
  type        = string
}

variable "vpc_name" {
  description = "Name of the VPC for SSM parameter path (e.g., 'shared' for cross-project use)"
  type        = string
  default     = "shared"
}

variable "vpc_cidr" {
  description = "CIDR block for VPC"
  type        = string
}
