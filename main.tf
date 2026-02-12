# VPC Module
module "vpc" {
  source = "./modules/vpc"

  environment  = var.environment
  vpc_name     = var.vpc_name
  vpc_cidr     = var.vpc_cidr
}
