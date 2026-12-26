"""Bind a reviewed Terraform change set to the commit, backend and target."""
import hashlib
import json
import sys


def review(plan, target):
    if not plan.get("complete", True) or plan.get("errored"):
        raise ValueError("Incomplete Terraform plan")
    changes = plan.get("resource_changes", [])
    summary = []
    for item in changes:
        actions = item["change"]["actions"]
        if set(actions) - {"no-op", "read", "create", "update"}:
            raise ValueError(f"Deletion, replacement or unsupported action at {item['address']}")
        if actions != ["no-op"]:
            summary.append((item["address"], actions))
    if plan.get("deferred_changes"):
        raise ValueError("Resolve deferred changes before deployment")
    body = {
        "target": target,
        "version": plan["terraform_version"],
        "variables": plan.get("variables", {}),
        "resources": sorted(changes, key=lambda item: item["address"]),
        "outputs": plan.get("output_changes", {}),
    }
    data = json.dumps(body, sort_keys=True, separators=(",", ":")).encode()
    return hashlib.sha256(data).hexdigest(), summary


if __name__ == "__main__":
    try:
        digest, actions = review(json.load(sys.stdin), sys.argv[1:])
        for address, action in actions:
            print(f"{','.join(action):8} {address}", file=sys.stderr)
        print(digest)
    except (ValueError, KeyError) as exc:
        sys.exit(str(exc))
