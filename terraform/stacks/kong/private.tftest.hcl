mock_provider "helm" {}
variables {
  cloud       = "aws"
  client_cidr = "10.80.0.0/24"
}
run "root" {
  command = plan
  assert {
    condition     = output.service == "kong-gateway-proxy"
    error_message = "Unexpected Kong proxy name."
  }
}
run "private_proxy" {
  command = plan
  module { source = "../../modules/kong" }
  assert {
    condition     = helm_release.kong.atomic && helm_release.kong.wait && yamldecode(helm_release.kong.values[2]).gateway.proxy.loadBalancerSourceRanges[0] == var.client_cidr
    error_message = "Missing rollback or proxy client allowlist."
  }
}
run "reject_world" {
  command = plan
  module { source = "../../modules/kong" }
  variables { client_cidr = "0.0.0.0/0" }
  expect_failures = [var.client_cidr]
}
