terraform {
  required_version = ">= 1.10"
  required_providers {
    aws = { source = "hashicorp/aws", version = ">= 6.30, < 7.0" }
  }
}

variable "name" { type = string }
variable "kubernetes_version" { type = string }
variable "bootstrap_role_arn" {
  description = "Dedicated, reviewed IAM role for cluster bootstrap. Do not pass an STS session ARN."
  type        = string
  validation {
    condition     = can(regex("^arn:aws:iam::[0-9]{12}:role/.+$", var.bootstrap_role_arn))
    error_message = "Use an IAM role ARN in the commercial AWS partition."
  }
}
variable "zones" {
  description = "Two or three standard AZ names mapped to stable subnet indexes."
  type        = map(number)
  validation {
    condition     = length(var.zones) >= 2 && length(var.zones) <= 3 && length(distinct(values(var.zones))) == length(var.zones) && alltrue([for n in values(var.zones) : contains([0, 1, 2], n)])
    error_message = "Use two or three distinct indexes from 0, 1, 2."
  }
}
variable "vpc_cidr" {
  type    = string
  default = "10.10.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.vpc_cidr)) && can(regex("^10[.][0-9]{1,3}[.]0[.]0/16$", var.vpc_cidr))
    error_message = "Use an aligned 10.x.0.0/16. Services use 172.20.0.0/16."
  }
}
variable "management_cidr" {
  type = string
  validation {
    condition     = can(cidrnetmask(var.management_cidr)) && can(regex("^(10[.]|172[.](1[6-9]|2[0-9]|3[01])[.]|192[.]168[.]).*/(2[0-9]|3[0-2])$", var.management_cidr))
    error_message = "Limit API clients to an RFC 1918 /20 or smaller management network."
  }
}

# Only NAT gateways live in the public subnets. Auto Mode uses the private
# subnets for cluster ENIs, workers and internal load balancers.
resource "aws_vpc" "this" {
  cidr_block           = var.vpc_cidr
  enable_dns_hostnames = true
  enable_dns_support   = true
  tags                 = { Name = var.name }
}
resource "aws_internet_gateway" "egress" {
  vpc_id = aws_vpc.this.id
}
resource "aws_subnet" "egress" {
  for_each                = var.zones
  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.vpc_cidr, 8, 128 + each.value)
  map_public_ip_on_launch = false
  tags                    = { Name = "${var.name}-nat-${each.key}" }
}
resource "aws_route_table" "public" {
  vpc_id = aws_vpc.this.id
  route {
    cidr_block = "0.0.0.0/0"
    gateway_id = aws_internet_gateway.egress.id
  }
}
resource "aws_route_table_association" "egress" {
  for_each       = var.zones
  subnet_id      = aws_subnet.egress[each.key].id
  route_table_id = aws_route_table.public.id
}
resource "aws_eip" "nat" {
  for_each = var.zones
  domain   = "vpc"
}
resource "aws_nat_gateway" "this" {
  for_each      = var.zones
  allocation_id = aws_eip.nat[each.key].id
  subnet_id     = aws_subnet.egress[each.key].id
  depends_on    = [aws_route_table_association.egress]
}
resource "aws_subnet" "workers" {
  for_each                = var.zones
  vpc_id                  = aws_vpc.this.id
  availability_zone       = each.key
  cidr_block              = cidrsubnet(var.vpc_cidr, 3, each.value)
  map_public_ip_on_launch = false
  tags = {
    Name                              = "${var.name}-private-${each.key}"
    "kubernetes.io/role/internal-elb" = "1"
  }
}
resource "aws_route_table" "workers" {
  for_each = var.zones
  vpc_id   = aws_vpc.this.id
}
resource "aws_route" "outbound" {
  for_each               = var.zones
  route_table_id         = aws_route_table.workers[each.key].id
  destination_cidr_block = "0.0.0.0/0"
  nat_gateway_id         = aws_nat_gateway.this[each.key].id
}
resource "aws_route_table_association" "workers" {
  for_each       = var.zones
  subnet_id      = aws_subnet.workers[each.key].id
  route_table_id = aws_route_table.workers[each.key].id
}

resource "aws_iam_role" "control" {
  name_prefix = "${var.name}-control-"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "eks.amazonaws.com" }, Action = ["sts:AssumeRole", "sts:TagSession"] }]
  })
}
resource "aws_iam_role_policy_attachment" "control" {
  for_each   = toset(["AmazonEKSClusterPolicy", "AmazonEKSComputePolicy", "AmazonEKSBlockStoragePolicyV2", "AmazonEKSLoadBalancingPolicy", "AmazonEKSNetworkingPolicy"])
  role       = aws_iam_role.control.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}
resource "aws_iam_role" "worker" {
  name_prefix = "${var.name}-worker-"
  assume_role_policy = jsonencode({
    Version   = "2012-10-17"
    Statement = [{ Effect = "Allow", Principal = { Service = "ec2.amazonaws.com" }, Action = "sts:AssumeRole" }]
  })
}
resource "aws_iam_role_policy_attachment" "worker" {
  for_each   = toset(["AmazonEKSWorkerNodeMinimalPolicy", "AmazonEC2ContainerRegistryPullOnly"])
  role       = aws_iam_role.worker.name
  policy_arn = "arn:aws:iam::aws:policy/${each.key}"
}
resource "aws_eks_cluster" "this" {
  name                          = var.name
  role_arn                      = aws_iam_role.control.arn
  version                       = var.kubernetes_version
  bootstrap_self_managed_addons = false
  enabled_cluster_log_types     = ["api", "audit", "authenticator", "controllerManager", "scheduler"]
  access_config {
    authentication_mode                         = "API"
    bootstrap_cluster_creator_admin_permissions = false
  }
  vpc_config {
    subnet_ids              = [for s in aws_subnet.workers : s.id]
    endpoint_private_access = true
    endpoint_public_access  = false
  }
  compute_config {
    enabled       = true
    node_pools    = ["system", "general-purpose"]
    node_role_arn = aws_iam_role.worker.arn
  }
  kubernetes_network_config {
    service_ipv4_cidr = "172.20.0.0/16"
    elastic_load_balancing { enabled = true }
  }
  storage_config {
    block_storage { enabled = true }
  }
  depends_on = [aws_route.outbound, aws_route_table_association.workers, aws_iam_role_policy_attachment.control, aws_iam_role_policy_attachment.worker]
}
resource "aws_vpc_security_group_ingress_rule" "runner" {
  security_group_id = aws_eks_cluster.this.vpc_config[0].cluster_security_group_id
  ip_protocol       = "tcp"
  from_port         = 443
  to_port           = 443
  cidr_ipv4         = var.management_cidr
}
resource "aws_eks_access_entry" "bootstrap" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = var.bootstrap_role_arn
}
resource "aws_eks_access_policy_association" "bootstrap" {
  cluster_name  = aws_eks_cluster.this.name
  principal_arn = aws_eks_access_entry.bootstrap.principal_arn
  policy_arn    = "arn:aws:eks::aws:cluster-access-policy/AmazonEKSClusterAdminPolicy"
  access_scope { type = "cluster" }
}
output "name" { value = aws_eks_cluster.this.name }
output "network_id" { value = aws_vpc.this.id }
output "private_routes" { value = { for az, t in aws_route_table.workers : az => t.id } }
output "private_subnets" { value = { for az, s in aws_subnet.workers : az => s.id } }
