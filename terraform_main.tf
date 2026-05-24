// ============================================================================
// 🏛️ PRODUCT OF PJMASK EMPIRE
// 🤖 Autonomously Forged by the Titanium Fortress (Apex Singularity)
// ============================================================================

provider "aws" {
  region = var.aws_region
  shared_credentials_files = ["~/.aws/credentials"]
  profile = "default"
}

terraform {
  required_version = ">= 1.0"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
  }
}

resource "aws_vpc" "pjmask_vpc" {
  cidr_block = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags = {
    Name = "pjmask-vpc"
  }
}

resource "aws_subnet" "pjmask_subnet_a" {
  vpc_id            = aws_vpc.pjmask_vpc.id
  cidr_block        = var.subnet_a_cidr
  availability_zone  = var.az_a
  tags = {
    Name = "pjmask-subnet-a"
  }
}

resource "aws_subnet" "pjmask_subnet_b" {
  vpc_id            = aws_vpc.pjmask_v2.id
  cidr_block        = var.subnet_b_cidr
  availability_zone = var.az_b
  tags = {
    Name = "pjmask-subnet-b"
  }
}

resource "aws_internet_gateway" "pjmask_igw" {
  vpc_id = aws_vpc.pjmask_vpc.id
  tags = {
    Name = "pjmask-igw"
  }
}

resource "aws_route_table" "pjmask_route_table" {
  vpc_id = aws_vpc.pjmask_vpc.id

  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.pjmask_igw.id
  }

  tags = {
    Name = "pjmask-route-table"
  }
}

resource "aws_route_table_association" "a" {
  subnet_id      = aws_subnet.pjmask_subnet_a.id
  route_table_id = aws_route_table.pjmask_route_table.id
}

resource "aws_route_table_association" "b" {
  subnet_id      = aws_subnet.pjmask_subnet_b.id
  route_table_id = aws_route_table.pjmask_route_table.id
}

resource "aws_iam_role" "eks_cluster_role" {
  name = "pjmask-eks-cluster-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "eks.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "cluster_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSClusterPolicy"
  role      = aws_iam_role.eks_cluster_role.name
}

resource "aws_iam_role_policy_attachment" "AmazonEKSVPCResourceController" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSVPCResourceController"
  role      = aws_iam_role.eks_cluster_role.name
}

resource "aws_iam_role_policy_attachment" "AmazonEKSServicePolicy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSServicePolicy"
  role       = aws_iam_role.eks_cluster_role.name
}

resource "aws_iam_role" "eks_node_group_role" {
  name = "pjmask-eks-node-group-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "node_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKSWorkerNodePolicy"
  role      = aws_iam_role.eks_node_group_role.name
}

resource "aws_iam_role_policy_attachment" "cni_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEKS_CNI_Policy"
  role      = aws_iam_role.eks_node_group_role.name
}

resource "aws_iam_role_policy_attachment" "registry_policy" {
  policy_arn = "arn:aws:iam::aws:policy/AmazonEC2ContainerRegistryReadOnly"
  role      = aws_iam_role.eks_node_group_role.name
}

resource "aws_iam_instance_profile" "node_instance_profile" {
  name = "pjmask-node-instance-profile"
  role = aws_iam_role.eks_node_group_role.name
}

resource "aws_eks_cluster" "pjmask_eks" {
  name     = "pjmask-eks-cluster"
  role_arn = aws_iam_role.eks_cluster_role.arn

  vpc_config {
    subnet_ids = [aws_subnet.pjmask_subnet_a.id, aws_subnet.pjmask_subnet_b.id]
  }
}

resource "aws_eks_node_group" "pjmask_node_group" {
  cluster_name    = aws_eks_cluster.pjmask_eks.name
  node_group_name = "pjmask-node-group"
  node_role_arn  = aws_iam_role.eks_node_group_role.arn
  subnet_ids      = [aws_subnet.pjmask_subnet_a.id, aws_subnet.pjmask_subnet_b.id]

  scaling_config {
    desired_size = 2
    max_size      = 3
    min_size      = 1
  }

  depends_on = [
    aws_eks_cluster.pjmask_eks,
    aws_iam_role.eks_cluster_role,
    aws_iam_role.eks_node_group_role
  ]
}

resource "aws_db_instance" "pjmask_postgres" {
  allocated_storage   = 20
  engine             = "postgres"
  engine_version     = "13"
  instance_class      = "db.t3.micro"
  db_name            = "pjmaskdb"
  username             = "postgres"
  password             = var.db_password
  publicly_accessible = false
  db_subnet_group_name = "default"
  parameter_group_name = "postgres13"
  skip_final_snapshot    = true
  vpc_security_group_ids = [aws_security_group.rds_sg.id]
  db_subnet_group_name = aws_db_subnet_group.pjmask_db_subnet_group.name
  tags = {
    Name = "pjmask-postgres"
  }
}

resource "aws_elasticache_cluster" "pjmask_redis" {
  cluster_id           = "pjmask-redis-cluster"
  engine                = "redis"
  node_type             = "cache.t3.micro"
  parameter_group_name   = "default.redis6.x"
  engine_version        = "6.x"
  port                  = 6379
  subnet_group_name      = aws_elasticache_subnet_group.pjmask_redis_subnet_group.name
  security_group_ids   = [aws_security_group.elasticache_sg.id]
  num_cache_nodes       = 1
  apply_immediately      = true
  auto_minor_version_upgrade = true
  maintenance_window     = "sun:05:00-sun:06:00"
  snapshot_window         = "03:00-04:00"
  snapshot_retention_limit = 7
  tags = {
    Name = "pjmask-redis"
  }
}

resource "aws_s3_bucket" "pjmask_s3" {
  bucket = "pjmask-s3-bucket"
  force_destroy = true
  tags = {
    Name = "pjmask-s3-bucket"
  }
}

resource "aws_s3_bucket_versioning" "pjmask_s3_versioning" {
  bucket = aws_s3_bucket.pjmask_s3.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "pjmask_s3_encryption" {
  bucket = aws_s3_bucket.pjmask_s3.id
  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "pjmask_s3_public_block" {
  bucket = aws_s3_bucket.pjmask_s3.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls       = true
  restrict_public_buckets = true
}

resource "aws_security_group" "rds_sg" {
  vpc_id = aws_vpc.pjmask_vpc.id
  name   = "rds-sg"
  tags = {
    Name = "rds-sg"
  }
}

resource "aws_security_group_rule" "rds_inbound" {
  type        = "ingress"
  from_port   = 5432
  to_port     = 5432
  protocol    = "tcp"
  cidr_blocks = [var.vpc_cidr]
  security_group_id = aws_security_group.rds_sg.id
}

resource "aws_security_group" "elasticache_sg" {
  vpc_id = aws_vpc.pjmask_vpc.id
  name   = "elasticache-sg"
  tags = {
    Name = "elasticache-sg"
  }
}

resource "aws_security_group_rule" "elasticache_inbound" {
  type        = "ingress"
  from_port   = 6379
  to_port     = 6379
  protocol    = "tcp"
  cidr_blocks = [var.vpc_cidr]
  security_group_id = aws_security_group.elasticache_sg.id
}

resource "aws_iam_role" "s3_access_role" {
  name = "s3-access-role"
  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Principal = {
          Service = "ec2.amazonaws.com"
        }
        Action = "sts:AssumeRole"
      }
    ]
  })
}

resource "aws_iam_policy" "s3_policy" {
  name   = "s3-full-access"
  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:*"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_role_policy_attachment" "s3_attach" {
  role       = aws_iam_role.s3_access_role.name
  policy_arn = aws_iam_policy.s3_policy.arn
}

variable "aws_region" {
  description = "AWS region"
  type        = string
  default     = "us-west-2"
}

variable "vpc_cidr" {
  description = "VPC CIDR block"
  type        = string
  default     = "10.0.0.0/16"
}

variable "subnet_a_cidr" {
  description = "Subnet A CIDR"
  type        = string
  default     = "10.0.1.0/24"
}

variable "subnet_b_cidr" {
  description = "Subnet B CIDR"
  type        = string
  default     = "10.0.2.0/24"
}

variable "az_a" {
  description = "Availability Zone A"
  type        = string
  default     = "us-west-2a"
}

variable "az_b" {
  description = "Availability Zone B"
  type        = string
  default     = "us-west-2b"
}

variable "db_password" {
  description = "Database password"
  type        = string
  default     = "mysecretpassword"
}

output "rds_endpoint" {
  value = aws_db_instance.pjmask_postgres.endpoint
}

output "redis_endpoint" {
  value = aws_elasticache_cluster.pjmask_redis.cache_nodes[0].address
}

output "s3_bucket_name" {
  value = aws_s3_bucket.pjmask_s3.bucket
}