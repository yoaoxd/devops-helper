"""Verify the effective proxy Service and resolve its private load balancer."""
import ipaddress
import json
import socket
import sys

INTERNAL = {
    "aws": ("service.beta.kubernetes.io/aws-load-balancer-scheme", "internal"),
    "azure": ("service.beta.kubernetes.io/azure-load-balancer-internal", "true"),
    "gcp": ("networking.gke.io/load-balancer-type", "Internal"),
}
PRIVATE = tuple(map(ipaddress.ip_network, ("10.0.0.0/8", "172.16.0.0/12", "192.168.0.0/16")))


def verify(service, cloud, cidr):
    key, value = INTERNAL[cloud]
    if service["metadata"].get("annotations", {}).get(key) != value:
        raise ValueError("Expected the internal load balancer annotation")
    spec = service["spec"]
    if spec["type"] != "LoadBalancer" or [p["port"] for p in spec["ports"]] != [443]:
        raise ValueError("Expected an HTTPS-only proxy")
    if spec.get("externalIPs") or spec.get("loadBalancerSourceRanges") != [cidr]:
        raise ValueError("Unexpected proxy source ranges or external IPs")
    addresses = []
    for entry in service["status"]["loadBalancer"].get("ingress", []):
        if entry.get("hostname"):
            addresses.extend(a[4][0] for a in socket.getaddrinfo(entry["hostname"], 443))
        if entry.get("ip"):
            addresses.append(entry["ip"])
    if not addresses or any(not any(ipaddress.ip_address(ip) in net for net in PRIVATE) for ip in addresses):
        raise ValueError("No private IPv4 endpoint or unexpected public address")


if __name__ == "__main__":
    verify(json.load(sys.stdin), *sys.argv[1:])
    print("Kong HTTPS Service and private address checks passed")
