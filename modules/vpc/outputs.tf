output "vpc_id" {
  description = "VPC ID"
  value       = aws_vpc.main.id
}

output "public_subnet_ids" {
  description = "List of public subnet IDs"
  value       = aws_subnet.public[*].id
}

output "private_subnet_ids" {
  description = "List of private subnet IDs"
  value       = aws_subnet.private[*].id
}

# SSM Parameter prefix for cross-repository sharing
output "vpc_ssm_prefix" {
  description = "SSM parameter prefix for VPC values (e.g., /shared/dev)"
  value       = "/${var.vpc_name}/${var.environment}"
}

# SSM Parameter names for cross-repository sharing
output "ssm_vpc_id_param" {
  description = "SSM parameter name for VPC ID"
  value       = aws_ssm_parameter.vpc_id.name
}

output "ssm_private_subnets_param" {
  description = "SSM parameter name for private subnets JSON"
  value       = aws_ssm_parameter.private_subnets.name
}

output "ssm_public_subnets_param" {
  description = "SSM parameter name for public subnets JSON"
  value       = aws_ssm_parameter.public_subnets.name
}

output "db_subnet_group_name" {
  description = "Name of the RDS DB subnet group"
  value       = aws_db_subnet_group.main.name
}

output "ssm_rds_db_subnet_group_param" {
  description = "SSM parameter name for DB subnet group"
  value       = aws_ssm_parameter.rds_db_subnet_group.name
}
