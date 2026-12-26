#!/usr/bin/env bash
# Run from the repository root on a disposable, authenticated management runner.
set -euo pipefail
umask 077
die() { echo "$*" >&2; exit 1; }
case "${CLOUD:-}" in aws|azure|gcp) ;; *) die "Select aws, azure or gcp" ;; esac
case "${LAYER:-}" in cluster|kong) ;; *) die "Select cluster or kong" ;; esac
case "${MODE:-}" in
  plan) ;;
  apply) [[ ${APPROVED_DIGEST:-} =~ ^[a-f0-9]{64}$ ]] || die "Review the plan and supply its digest" ;;
  *) die "Select plan or apply" ;;
esac
[[ ${CLUSTER_NAME:-} =~ ^[a-z][a-z0-9-]{3,20}[a-z0-9]$ ]] || die "Use a lowercase 5-22 character cluster name"
[[ ${REGION:-} =~ ^[a-z][a-z0-9-]+$ ]] || die "Missing or invalid region"
: "${STATE_STORE:?Set a remote state store}" "${GITHUB_SHA:?Set the checked commit}"
[[ $(git rev-parse HEAD) == "$GITHUB_SHA" ]] || die "Unexpected checkout"
temp=$(mktemp -d)
backend_copy=''
cleanup() {
  rm -rf "$temp"
  if [[ -n "$backend_copy" ]]; then rm -f "$backend_copy"; fi
}
trap cleanup EXIT
export TF_IN_AUTOMATION=true TF_INPUT=false TF_DATA_DIR="$temp/terraform"
export TF_VAR_name="$CLUSTER_NAME" TF_VAR_region="$REGION"
export TF_VAR_management_cidr="${MANAGEMENT_CIDR:-}" TF_VAR_kubernetes_version="${K8S_VERSION:-}"
export TF_VAR_cloud="$CLOUD" TF_VAR_client_cidr="${CLIENT_CIDR:-}"
state="platform/$CLOUD/$REGION/$CLUSTER_NAME/$LAYER"
root="terraform/stacks/$CLOUD"
case "$CLOUD" in
  aws)
    account="${AWS_ACCOUNT_ID:?}"
    [[ $(aws sts get-caller-identity --query Account --output text) == "$account" ]] || die "Unexpected AWS account"
    export TF_VAR_account_id="$account" TF_VAR_zones="${AWS_ZONES:-}" TF_VAR_bootstrap_role_arn="${EKS_BOOTSTRAP_ROLE:-}"
    config=("-backend-config=bucket=$STATE_STORE" "-backend-config=region=$REGION" "-backend-config=key=$state.tfstate" "-backend-config=allowed_account_ids=[\"$account\"]")
    ;;
  azure)
    account="${ARM_SUBSCRIPTION_ID:?}"
    [[ $(az account show --query id -o tsv) == "$account" ]] || die "Unexpected Azure subscription"
    export TF_VAR_tenant_id="${ARM_TENANT_ID:?}" TF_VAR_bootstrap_object_id="${AKS_BOOTSTRAP_OBJECT_ID:-}"
    config=("-backend-config=storage_account_name=$STATE_STORE" "-backend-config=container_name=${STATE_CONTAINER:?}" "-backend-config=key=$state.tfstate")
    ;;
  gcp)
    account="${GCP_PROJECT:?}"
    [[ $(gcloud config get-value project 2>/dev/null) == "$account" ]] || die "Unexpected Google project"
    export TF_VAR_project="$account"
    config=("-backend-config=bucket=$STATE_STORE" "-backend-config=prefix=$state")
    ;;
esac
if [[ "$LAYER" == cluster ]]; then
  if [[ "$CLOUD" != gcp ]]; then : "${K8S_VERSION:?Choose a supported Kubernetes version}"; fi
  if [[ "$CLOUD" != azure ]]; then : "${MANAGEMENT_CIDR:?Set the private runner network}"; fi
else
  : "${CLIENT_CIDR:?Set a private Kong client network}"
  root=terraform/stacks/kong
  [[ ! -e "$root/backend.tf" ]] || die "Start with a clean checkout"
  backend_copy="$root/backend.tf"
  cp "terraform/stacks/$CLOUD/backend.tf" "$backend_copy"
  export KUBECONFIG="$temp/kubeconfig" KUBE_CONFIG_PATH="$temp/kubeconfig"
  case "$CLOUD" in
    aws)
      aws eks update-kubeconfig --name "$CLUSTER_NAME" --region "$REGION" --kubeconfig "$KUBECONFIG" >/dev/null
      ;;
    azure)
      az aks get-credentials -g "$CLUSTER_NAME-rg" -n "$CLUSTER_NAME" --file "$KUBECONFIG" --format exec
      kubelogin convert-kubeconfig -l azurecli --kubeconfig "$KUBECONFIG"
      ;;
    gcp)
      gcloud container clusters get-credentials "$CLUSTER_NAME" --project "$account" --region "$REGION" --internal-ip
      ;;
  esac
  kubectl --request-timeout=20s get --raw=/readyz >/dev/null
  kubectl auth can-i get secrets --namespace=kong --quiet || die "Check the Kong bootstrap identity"
fi

tf() { terraform -chdir="$root" "$@"; }
tf init -input=false -lockfile=readonly "${config[@]}"
tf validate
tf plan -lock-timeout=5m -input=false -out="$temp/plan" > "$temp/plan.txt"
digest=$(tf show -json "$temp/plan" | python3 scripts/plan_guard.py "$GITHUB_SHA" "$CLOUD" "$account" "$state" "${config[@]}")
echo "Target $account / $state at $GITHUB_SHA"
echo "Review digest $digest"
if [[ "$MODE" == plan ]]; then
  # Only the protected, private workflow emits the Terraform-redacted view.
  tf show -no-color "$temp/plan"
  echo "Check the proposed changes and record the digest. No infrastructure was applied."
  exit 0
fi
[[ "$digest" == "$APPROVED_DIGEST" ]] || die "Changes or target differ from the reviewed plan. Plan again."

if [[ "$LAYER" == kong ]]; then
  # Leave existing Gateway API installations under their original owner.
  current=$(kubectl get crd gateways.gateway.networking.k8s.io --ignore-not-found -o name)
  if [[ -z "$current" ]]; then
    curl -fsSL --retry 3 -o "$temp/gateway.yaml" https://github.com/kubernetes-sigs/gateway-api/releases/download/v1.4.1/standard-install.yaml
    echo "73b91b77f6be023a8c92c969fc664e5bd3b1a28aea59eac9ebc904607354dad2  $temp/gateway.yaml" | shasum -a 256 -c -
    kubectl create -f "$temp/gateway.yaml"
  fi
  for resource in gateways gatewayclasses httproutes; do
    crd="$resource.gateway.networking.k8s.io"
    kubectl wait --for=condition=Established --timeout=90s "crd/$crd"
    [[ $(kubectl get crd "$crd" -o 'jsonpath={.spec.versions[?(@.name=="v1")].served}') == true ]] || die "Need Gateway API v1 on $crd"
  done
fi
tf apply -input=false -lock-timeout=5m "$temp/plan"
if [[ "$LAYER" == kong ]]; then
  for component in kong-controller kong-gateway; do
    kubectl -n kong rollout status "deployment/$component" --timeout=4m
  done
  kubectl -n kong get service kong-gateway-proxy -o json | python3 scripts/check_proxy.py "$CLOUD" "$CLIENT_CIDR"
fi
