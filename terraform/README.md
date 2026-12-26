# Terraform foundations

For complete private clusters see [EKS, AKS, GKE and Kong](stacks/README.md). That guide covers remote state, OIDC, private runner access and a TLS smoke test. Each cluster module creates its own network.

| Cluster | Reusable module | Deployable root |
| --- | --- | --- |
| AWS | [EKS Auto Mode](modules/eks/main.tf) | [AWS](stacks/aws) |
| Azure | [AKS with Cilium](modules/aks/main.tf) | [Azure](stacks/azure) |
| Google Cloud | [GKE Standard](modules/gke/main.tf) | [Google Cloud](stacks/gcp) |
| Gateway | [Kong Ingress Controller](modules/kong/main.tf) | [Kong](stacks/kong) |

## Standalone foundations

Pick modules independently. The [composition](examples/platform/main.tf) joins the seven standalone modules only to exercise the interfaces. The mock suite requires Terraform 1.7+ and downloads the AWS, AzureRM, Google and Kubernetes providers. Run from the repository root.

```sh
make terraform-test
```

All test runs use `command = plan` and mocked providers. They check subnet calculations, duplicate-index rejection and storage defaults. Real account permissions, regional capacity, DNS and connectivity require a separate staging test. The example names and project IDs are placeholders.

| Module | Required inputs | Outputs and behavior |
| --- | --- | --- |
| [aws-vpc](modules/aws-vpc/main.tf) | `name`, `cidr`, `zones` map | `id`, subnet IDs and ranges by AZ. Dedicated route table without internet or NAT routes |
| [aws-bucket](modules/aws-bucket/main.tf) | `name` | `id`, `arn`. S3 public access blocks, versioning, SSE-S3 |
| [azure-vnet](modules/azure-vnet/main.tf) | `name`, `resource_group`, `location`, `cidr`, `subnets` map | `id`, subnet IDs and ranges. Shared NSG with Azure defaults, implicit outbound access disabled |
| [azure-storage](modules/azure-storage/main.tf) | `name`, `resource_group`, `location` | `id`, blob `endpoint`. LRS, versioning, 14-day soft delete, public network and shared keys disabled |
| [gcp-vpc](modules/gcp-vpc/main.tf) | `name`, `project`, `region`, `cidr` | `id`, `subnet`, primary and secondary `ranges`. Private Google Access enabled |
| [gcp-bucket](modules/gcp-bucket/main.tf) | `name`, `project`, `location` | `id`, `url`. Public access prevention, uniform IAM and versioning |
| [kubernetes-namespace](modules/kubernetes-namespace/main.tf) | `name`, optional `pod_limit` (20) | `namespace`. Pod quota, restricted Pod Security and default-deny ingress and egress |

## Example from a consuming root

```hcl
provider "aws" {
  region = "us-east-1"
}

module "network" {
  source = "git::https://github.com/yoaoxd/devops-helper.git//terraform/modules/aws-vpc?ref=d847a86a64a7cc1940539544e116cac95bd87358"
  name   = "predict"
  cidr   = "10.10.0.0/16"
  zones  = { "us-east-1a" = 0, "us-east-1b" = 1 }
}

output "private_subnets" {
  value = module.network.subnets
}
```

The two ranges are `10.10.0.0/20` and `10.10.16.0/20`. Preserve indexes when adding zones. Use disjoint ranges across clouds and check quotas, existing routes, peering and expected Pod growth. Pin the reviewed module commit and commit the provider lock file in each consuming root. Configure encrypted remote state with locking and use a reviewed plan before applying.

## Before attaching a workload

- **AWS** — supply the VPC endpoints or egress routes your workload needs. Assign IAM policies separately. Budget for older object versions.
- **Azure** — supply an existing resource group, an Entra principal and private endpoint connectivity with DNS for the storage data plane. Configure Azure AD storage access and verify permissions from the runner. A default NSG permits virtual network traffic. Add workload-specific rules.
- **Google Cloud** — enable the relevant APIs first. Plan firewall and egress rules explicitly. The GKE ranges are reservations for a future cluster.
- **Kubernetes** — use a CNI that enforces NetworkPolicy. Allow DNS and approved flows before sending traffic. Deleting a namespace can delete all workloads inside it.

The modules cover networks, storage and tenant isolation. For cluster choices, Kong, release design and MLOps, see [Building a Kubernetes platform](https://github.com/yoaoxd/yoaoxd/blob/main/articles/kubernetes-platform.md).
