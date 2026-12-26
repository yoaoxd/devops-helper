# Private Kubernetes and Kong

Pick one provider. The first Terraform root creates a network and a managed cluster. A second root uses a private connection to install Kong. Each root owns a different state object. [Architecture, rollout and failure drills](https://github.com/yoaoxd/yoaoxd/blob/main/articles/kubernetes-platform.md).

```mermaid
flowchart LR
  CI["Protected Actions job"] -->|OIDC| IAM["Cloud APIs and state"]
  CI -->|private DNS and TCP 443| API["Kubernetes API"]
  API --> KIC["Kong Ingress Controller"]
  KIC -->|Admin TLS| Proxy["Kong Gateway"]
  Client["Allowed private client"] -->|HTTPS| LB["Internal load balancer"]
  LB --> Proxy --> Service["ClusterIP service"]
  Workers["Private nodes"] --> NAT["Outbound NAT"]
```

| Choose | Terraform root | Network and compute | Kong overlay |
| --- | --- | --- | --- |
| [EKS Auto Mode](../modules/eks/main.tf) | [aws](aws/main.tf) | One private /19 and one public NAT /24 per zone. System and general-purpose pools. Private endpoint, API access entries and audit logs | [Internal NLB](../modules/kong/aws.yaml) |
| [AKS](../modules/aks/main.tf) | [azure](azure/main.tf) | Azure VNet, NSG, NAT, private DNS, CNI Overlay, Cilium, Entra RBAC, Workload ID and an autoscaling system pool | [Internal Standard LB](../modules/kong/azure.yaml) |
| [GKE Standard](../modules/gke/main.tf) | [gcp](gcp/main.tf) | Regional custom VPC, alias ranges, private nodes and API, Cloud NAT, Dataplane V2 and a dedicated node identity | [Internal passthrough LB](../modules/kong/gcp.yaml) |
| [Kong](../modules/kong/main.tf) | [kong](kong/main.tf) | Three DB-less gateways, two controllers, disruption budgets and preferred zone spreading. The Admin Service stays inside the cluster | [Shared values](../modules/kong/values.yaml) |

### 1. Test without cloud credentials

Use Terraform 1.12.2, Helm 3, Ruby with YAML, Bash, curl and shasum. Run from the repository root. These tests download providers and a checksum-verified chart and use simulated resources. They do not create infrastructure.

```bash
set -e
for cloud in aws azure gcp kong; do
  root="terraform/stacks/$cloud"
  terraform -chdir="$root" init -backend=false -input=false -lockfile=readonly
  terraform -chdir="$root" validate
  terraform -chdir="$root" test
done
bash scripts/check_kong.sh
python3 -m unittest discover -s tests -v
```

[Private platform checks](../../.github/workflows/private-platform-checks.yml) runs these checks on hosted runners. [Private platform delivery](../../.github/workflows/private-platform.yml) is a separate manual workflow. Running cloud resources, including NAT, public egress addresses, load balancers, logs and managed control planes, incurs charges.

### 2. Prepare one account and a management path

Use a dedicated staging account, subscription or project. Register the required APIs first. Reserve address space and verify regional Kubernetes versions, quota, zone and machine availability. The three roots create **new** networks. Customize their inputs before first use if the defaults clash with an existing network.

| Cloud | Addresses and access | Prerequisites |
| --- | --- | --- |
| AWS | VPC `10.10.0.0/16`, private /19s at indexes 0–2, NAT /24s at 128–130, Services `172.20.0.0/16` | Standard AZs, [EKS Auto Mode IAM roles and policies](https://docs.aws.amazon.com/eks/latest/userguide/automode-get-started-cli.html), EC2, IAM, EKS and service-linked role permissions. Allow two-hour role sessions. The cluster grants EKS cluster admin to the designated bootstrap role. |
| Azure | VNet `10.20.0.0/16`, nodes `10.20.0.0/20`, endpoint reserve `10.20.32.0/20`, Pods `10.21.0.0/16`, Services `172.21.0.0/20` | Register Microsoft.ContainerService, Network, ManagedIdentity, Compute and required dependencies. The infrastructure identity must create role assignments. The bootstrap principal receives cluster user and AKS RBAC cluster admin at cluster scope. [Private AKS DNS guide](https://learn.microsoft.com/en-us/azure/aks/private-clusters). |
| Google Cloud | Nodes `10.30.0.0/20`, Pods `10.30.128.0/17`, Services `10.30.16.0/20`, control plane `172.22.0.0/28` | Enable Compute, Kubernetes Engine, IAM, IAM Credentials and Artifact Registry. Allow the provisioner to attach the dedicated node identity. Grant the bootstrap principal cluster access separately. The [private IP endpoint](https://docs.cloud.google.com/kubernetes-engine/docs/how-to/latest/network-isolation) requires a routed runner in the same region. |

The AWS and Google roots restrict API clients to a private management CIDR plus provider-required cluster traffic. Azure uses Private Link, private DNS and Entra authorization. Control access from connected networks using your own routes and firewalls. NAT allows egress and does not filter destinations. Review outbound policy and provide access to the image registries, cloud APIs, GitHub and chart repository.

Before the Kong stage, **connect the runner** to the new network. Supply VPN, peering or a runner inside the network, return routes, private DNS forwarding and TCP 443. On Azure, make the system-managed private zone resolvable from the runner. On AWS, check VPC DNS and the cluster security group. Wait for IAM and RBAC propagation. The cluster job itself needs cloud APIs and remote state. It can run before private Kubernetes connectivity exists.

### 3. Configure GitHub Actions

Copy the reviewed project into a **private** deployment repository. Protect `main` and workflow changes. The delivery job checks the repository visibility, branch and the repository variable `ENABLE_PLATFORM_DELIVERY=true`. Restrict the [runner group](https://docs.github.com/en/actions/how-tos/manage-runners/self-hosted-runners/manage-access) named `platform-infra` to that workflow on the protected branch. Use disposable Linux runners with the matching `infra-aws`, `infra-azure` or `infra-gcp` label. Install Git, Bash, Python 3.9+, kubectl, curl, shasum and the matching CLI. AWS uses CLI v2. Azure uses az and kubelogin. The Google workflow sets up gcloud and its GKE authentication plugin.

For AWS, create environments `plan-aws-cluster`, `apply-aws-cluster`, `plan-aws-kong` and `apply-aws-kong`. Substitute `azure` or `gcp` for the other providers. Restrict all four to main, require independent review for apply and match each [OIDC subject and audience](https://docs.github.com/en/actions/reference/security/oidc) in cloud trust. Use read-only infrastructure roles for plan plus required backend lock permissions. Helm plan also needs access to release secrets, so keep its runner and logs restricted. Limit the lifetime and use of the cluster-admin bootstrap identity.

Set GitHub **variables** in those environments. Keep target values identical across plan and apply. Authentication IDs can differ. Never put long-lived keys in this repository.

| Applies to | Variables and examples |
| --- | --- |
| All | `CLUSTER_NAME=predict-lab`, `REGION` and `STATE_STORE`. Use an encrypted, private, versioned state store created separately. Every key or prefix includes the cloud, region, cluster name and layer. |
| AWS and GCP cluster | `MANAGEMENT_CIDR=10.80.0.0/24` for the routed runner. Select an RFC 1918 prefix from /20 through /32. |
| All Kong jobs | `CLIENT_CIDR=10.90.0.0/24` for the actual private client source as observed by the load balancer. Choose /16 through /32. |
| AWS | `REGION=us-east-1`, S3 bucket in that region, `AWS_ACCOUNT_ID`, `AWS_ROLE_ARN` and, for cluster jobs, `EKS_BOOTSTRAP_ROLE`, `K8S_VERSION` and `AWS_ZONES={"us-east-1a":0,"us-east-1b":1,"us-east-1c":2}`. Keep AZ indexes stable. Use the bootstrap role as the Kong apply identity. [S3 state locking](https://developer.hashicorp.com/terraform/language/backend/s3) uses a lock file. |
| Azure | `REGION=eastus`, storage account name in `STATE_STORE`, `STATE_CONTAINER`, `ARM_CLIENT_ID`, `ARM_TENANT_ID` and `ARM_SUBSCRIPTION_ID`. Cluster jobs add `K8S_VERSION` and `AKS_BOOTSTRAP_OBJECT_ID`, the service principal object ID of the Kong apply identity. Use [Entra Blob access](https://developer.hashicorp.com/terraform/language/backend/azurerm). |
| GCP | `REGION=us-central1`, [GCS state bucket](https://developer.hashicorp.com/terraform/language/backend/gcs), `GCP_PROJECT`, `WIF_PROVIDER` and `GCP_SERVICE_ACCOUNT`. The cluster follows the Regular channel. |

### 4. Review and apply

1. Run **Private platform delivery** with one cloud, layer `cluster`, mode `plan`. Check the account, CIDRs, role grants, Terraform output and cost. Keep logs private. The plan is ephemeral.
2. Run again with the same cloud, layer and commit, mode `apply` and the plan's **review digest**. Reviewers should compare the input against the approved run. The [guard](../../scripts/plan_guard.py) compares the commit, state target, Terraform version, inputs, resource changes and output changes from a fresh plan. It rejects deletes, replacements, incomplete plans and mismatches. Terraform applies that exact local plan with state locking. A digest alone does not authorize changes.
3. Verify the private runner path, then repeat the two runs for `kong`. The [driver](../../scripts/platform.sh) uses a fresh kubeconfig, a separate state key and the selected cloud backend. It verifies API readiness and checks the source of the Kong Service after rollout.
4. If [Gateway API](https://gateway-api.sigs.k8s.io/guides/) is absent, the Kong **apply** step installs the checksum-pinned v1.4.1 standard CRDs before Helm. That cluster-wide bootstrap is outside the Terraform plan. Existing installations must serve v1 Gateway, GatewayClass and HTTPRoute. Repair a partially installed set with its current owner. Keep a single owner for each CRD and Helm release.

This example uses the [Kong ingress chart](https://developer.konghq.com/kubernetes-ingress-controller/install/) 0.25.0. The proxy listens on 443. The Admin API uses a headless ClusterIP and an ingress policy for the controller. Verify network policy enforcement, especially the EKS Auto Mode NodeClass settings, before trusting isolation. Restrict write access to the Kong namespace. The chart's controller uses discovery with its default Admin API certificate verification settings. Configure trusted certificates or mTLS for production. Test failover before relying on preferred zone placement.

### 5. Test one TLS route

The workflow stops at a healthy, internal proxy. From an authorized client, confirm `kubectl config current-context` and inspect the Service, endpoint addresses and controller logs. Prepare the [helper-lab workload](../../gitops/README.md). Supply a certificate through your secret manager as `edge-tls` in `kong`. Replace the hostname in [route.yaml](route.yaml) and map that internal DNS name to the private load balancer. If the cluster already owns the Kong GatewayClass, reconcile the class with that owner first.

```sh
kubectl -n kong get svc kong-gateway-proxy
kubectl apply --server-side --dry-run=server -f terraform/stacks/route.yaml
kubectl apply -f terraform/stacks/route.yaml
kubectl -n kong get gateway internal -o yaml
kubectl -n helper-lab get httproute smoke -o yaml
curl --fail --show-error https://helper.internal.example.com/
```

Expect a programmed Gateway, an accepted route with resolved references and the response `DevOps Helper is ready`. Repeat from a denied network and confirm it fails. This GET-only sample has no application authentication. Add authentication, authorization and rate limits before routing real traffic.

### Recovery and cleanup

If a job fails, inspect remote state and provider events before planning again. A failed Helm upgrade can roll back automatically. CRDs and load balancer side effects may outlive a failed attempt. Revert the desired configuration and review a new plan. Changes requiring replacement need a separate migration.

For an intentional teardown, retire routes and Kubernetes applications first, remove Kong using its own state while the cluster is reachable and verify the cloud load balancer disappears. Only then retire the cluster and network. GKE deletion protection must be disabled through a separate approved change. The workflow provides no destroy action. Retain state versions and audit logs according to policy.
