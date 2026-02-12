data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 3)

  # CIDR index allocation - preserves existing 2AZ subnet CIDRs (public: 0,1 / private: 2,3)
  # and adds 3rd AZ subnets at non-conflicting indices (public: 4 / private: 5)
  public_cidr_indices  = [0, 1, 4]
  private_cidr_indices = [2, 3, 5]
}

# VPC
resource "aws_vpc" "main" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true

  tags = {
    Name = "${var.vpc_name}-${var.environment}-vpc"
  }
}

# Internet Gateway
resource "aws_internet_gateway" "main" {
  vpc_id = aws_vpc.main.id

  tags = {
    Name = "${var.vpc_name}-${var.environment}-igw"
  }
}

# Public Subnets
resource "aws_subnet" "public" {
  count = length(local.azs)

  vpc_id                  = aws_vpc.main.id
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, local.public_cidr_indices[count.index])
  availability_zone       = local.azs[count.index]
  map_public_ip_on_launch = true

  tags = {
    Name = "${var.vpc_name}-${var.environment}-public-${local.azs[count.index]}"
    Type = "Public"
  }
}

# Private Subnets
resource "aws_subnet" "private" {
  count = length(local.azs)

  vpc_id            = aws_vpc.main.id
  cidr_block        = cidrsubnet(var.vpc_cidr, 8, local.private_cidr_indices[count.index])
  availability_zone = local.azs[count.index]

  tags = {
    Name = "${var.vpc_name}-${var.environment}-private-${local.azs[count.index]}"
    Type = "Private"
  }
}

# Elastic IP for NAT Gateway
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = {
    Name = "${var.vpc_name}-${var.environment}-nat-eip"
  }

  depends_on = [aws_internet_gateway.main]
}

# NAT Gateway (single for cost optimization)
resource "aws_nat_gateway" "main" {
  allocation_id = aws_eip.nat.id
  subnet_id     = aws_subnet.public[0].id

  tags = {
    Name = "${var.vpc_name}-${var.environment}-nat"
  }

  depends_on = [aws_internet_gateway.main]
}

# Public Route Table
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.main.id
  }

  tags = {
    Name = "${var.vpc_name}-${var.environment}-public-rt"
  }
}

# Public Route Table Associations
resource "aws_route_table_association" "public" {
  count = length(aws_subnet.public)

  subnet_id      = aws_subnet.public[count.index].id
  route_table_id = aws_route_table.public.id
}

# Private Route Table
resource "aws_route_table" "private" {
  vpc_id = aws_vpc.main.id

  route {
    cidr_block     = "0.0.0.0/0"
    nat_gateway_id = aws_nat_gateway.main.id
  }

  tags = {
    Name = "${var.vpc_name}-${var.environment}-private-rt"
  }
}

# Private Route Table Associations
resource "aws_route_table_association" "private" {
  count = length(aws_subnet.private)

  subnet_id      = aws_subnet.private[count.index].id
  route_table_id = aws_route_table.private.id
}

# SSM Parameters for VPC values (for cross-repository sharing)
resource "aws_ssm_parameter" "vpc_id" {
  name  = "/${var.vpc_name}/${var.environment}/vpc/vpc-id"
  type  = "String"
  value = aws_vpc.main.id

  tags = {
    VpcName     = var.vpc_name
    Environment = var.environment
  }
}

resource "aws_ssm_parameter" "private_subnets" {
  name  = "/${var.vpc_name}/${var.environment}/vpc/private-subnets"
  type  = "String"
  value = jsonencode({
    for i, subnet in aws_subnet.private : local.azs[i] => subnet.id
  })

  tags = {
    VpcName     = var.vpc_name
    Environment = var.environment
  }
}

resource "aws_ssm_parameter" "public_subnets" {
  name  = "/${var.vpc_name}/${var.environment}/vpc/public-subnets"
  type  = "String"
  value = jsonencode({
    for i, subnet in aws_subnet.public : local.azs[i] => subnet.id
  })

  tags = {
    VpcName     = var.vpc_name
    Environment = var.environment
  }
}

# RDS DB Subnet Group
resource "aws_db_subnet_group" "main" {
  name       = "${var.vpc_name}-${var.environment}-rds-db-subnet-group"
  subnet_ids = aws_subnet.private[*].id

  tags = {
    Name = "${var.vpc_name}-${var.environment}-rds-db-subnet-group"
  }
}

# SSM Parameter - RDS DB Subnet Group Name
resource "aws_ssm_parameter" "rds_db_subnet_group" {
  name  = "/${var.vpc_name}/${var.environment}/vpc/rds-db-subnet-group-name"
  type  = "String"
  value = aws_db_subnet_group.main.name

  tags = {
    VpcName     = var.vpc_name
    Environment = var.environment
  }
}

