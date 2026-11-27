data "aws_availability_zones" "available" {
  state = "available"
}

locals {
  azs = slice(data.aws_availability_zones.available.names, 0, 2)
}

module "vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 5.0"

  name = var.cluster_name
  cidr = "10.42.0.0/16"
  azs  = local.azs

  public_subnets          = ["10.42.1.0/24", "10.42.2.0/24"]
  enable_nat_gateway      = false
  enable_vpn_gateway      = false
  enable_dns_hostnames    = true
  enable_dns_support      = true
  map_public_ip_on_launch = true

  public_subnet_tags = {
    "kubernetes.io/role/elb"                    = "1"
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }

  tags = {
    "kubernetes.io/cluster/${var.cluster_name}" = "shared"
  }
}

module "eks" {
  source  = "terraform-aws-modules/eks/aws"
  version = "~> 20.31"

  cluster_name    = var.cluster_name
  cluster_version = var.kubernetes_version

  vpc_id     = module.vpc.vpc_id
  subnet_ids = module.vpc.public_subnets

  cluster_endpoint_public_access           = true
  enable_cluster_creator_admin_permissions = true

  node_security_group_additional_rules = {
    ingress_self_all = {
      description = "Node to node all traffic for pod-to-pod communication"
      protocol    = "-1"
      from_port   = 0
      to_port     = 0
      type        = "ingress"
      self        = true
    }
  }

  eks_managed_node_groups = {
    blue = {
      cluster_version = var.blue_kubernetes_version
      min_size        = 2
      max_size        = 3
      desired_size    = 2
      instance_types  = ["t3.small"]
      capacity_type   = "ON_DEMAND"
      subnet_ids      = module.vpc.public_subnets
      labels          = { role = "blue" }
    }

    green = {
      cluster_version = var.green_kubernetes_version
      min_size        = 0
      max_size        = 3
      desired_size    = var.green_desired_size
      instance_types  = ["t3.small"]
      capacity_type   = "ON_DEMAND"
      subnet_ids      = module.vpc.public_subnets
      labels          = { role = "green" }
    }

    tools = {
      cluster_version = var.tools_kubernetes_version
      min_size        = 1
      max_size        = 1
      desired_size    = 1
      instance_types  = ["t3.micro"]
      capacity_type   = "ON_DEMAND"
      subnet_ids      = module.vpc.public_subnets
      labels          = { role = "tools" }
      taints = [
        {
          key    = "role"
          value  = "tools"
          effect = "NO_SCHEDULE"
        }
      ]
    }
  }

  tags = {
    Project = "eks-zero-downtime-lab"
  }
}
