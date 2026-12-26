#!/usr/bin/env bash
set -euo pipefail
dir=terraform/modules/kong
temp=$(mktemp -d)
trap 'rm -rf "$temp"' EXIT
if [[ $# == 1 ]]; then
  cp "$1" "$temp/ingress.tgz"
else
  curl -fsSL --retry 3 -o "$temp/ingress.tgz" https://github.com/Kong/charts/releases/download/ingress-0.25.0/ingress-0.25.0.tgz
fi
echo "ef440121f7adf7667c378aa3707b59d3700e09fb2d1ca564f20d608940ac39b2  $temp/ingress.tgz" | shasum -a 256 -c -
grep -Eq 'version[[:space:]]*=[[:space:]]*"0[.]25[.]0"' "$dir/main.tf"
for cloud in aws azure gcp; do
  helm template kong "$temp/ingress.tgz" --namespace kong \
    -f "$dir/values.yaml" -f "$dir/$cloud.yaml" \
    --set 'gateway.proxy.loadBalancerSourceRanges[0]=10.80.0.0/24' |
    ruby scripts/check_kong.rb "$cloud"
done
