mock_provider "aws" {}

variables {
  name               = "test-eks"
  region             = "us-east-1"
  account_id         = "123456789012"
  zones              = { us-east-1a = 0, us-east-1b = 1, us-east-1c = 2 }
  management_cidr    = "10.80.0.0/24"
  kubernetes_version = "1.35"
  bootstrap_role_arn = "arn:aws:iam::123456789012:role/platform-bootstrap"
}
run "root" {
  command = plan
  assert {
    condition     = output.cluster_name == "test-eks"
    error_message = "Wrong cluster."
  }
}
run "private_network" {
  command = plan
  module { source = "../../modules/eks" }
  assert {
    condition     = aws_eks_cluster.this.vpc_config[0].endpoint_private_access && !aws_eks_cluster.this.vpc_config[0].endpoint_public_access && !aws_eks_cluster.this.access_config[0].bootstrap_cluster_creator_admin_permissions
    error_message = "Public access or implicit cluster admin enabled."
  }
  assert {
    condition     = length(aws_nat_gateway.this) == 3 && length(aws_route.outbound) == 3 && alltrue([for s in aws_subnet.workers : !s.map_public_ip_on_launch && s.tags["kubernetes.io/role/internal-elb"] == "1"]) && aws_subnet.workers["us-east-1c"].cidr_block == "10.10.64.0/19"
    error_message = "Check NAT count, internal NLB tags and worker subnet assignments."
  }
}
run "reject_world" {
  command = plan
  variables { management_cidr = "0.0.0.0/0" }
  module { source = "../../modules/eks" }
  expect_failures = [var.management_cidr]
}
run "reject_overlap" {
  command = plan
  variables { zones = { us-east-1a = 0, us-east-1b = 0 } }
  module { source = "../../modules/eks" }
  expect_failures = [var.zones]
}
