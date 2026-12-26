import copy
import json
import os
from pathlib import Path
import shutil
import subprocess
import tempfile
import unittest
from unittest.mock import patch

from scripts.check_proxy import INTERNAL, verify
from scripts.plan_guard import review

ROOT = Path(__file__).resolve().parents[1]
PLAN = {
    "terraform_version": "1.12.2", "complete": True,
    "resource_changes": [{"address": "module.cluster.example", "change": {
        "actions": ["create"], "after": {"public": False},
    }}],
}


class ChangeControl(unittest.TestCase):
    def test_scope_and_content_are_bound(self):
        base = review(PLAN, ["aws", "abc"])[0]
        self.assertEqual(base, review(dict(PLAN, timestamp="later"), ["aws", "abc"])[0])
        self.assertNotEqual(base, review(PLAN, ["aws", "def"])[0])
        self.assertNotEqual(base, review(PLAN, ["azure", "abc"])[0])
        changed = copy.deepcopy(PLAN)
        changed["resource_changes"][0]["change"]["after"]["public"] = True
        self.assertNotEqual(base, review(changed, ["aws", "abc"])[0])

    def test_destructive_or_incomplete_plans_stop(self):
        for actions in [["delete"], ["delete", "create"], ["create", "delete"], ["forget"]]:
            plan = copy.deepcopy(PLAN)
            plan["resource_changes"][0]["change"]["actions"] = actions
            with self.assertRaises(ValueError):
                review(plan, [])
        for flag in [{"complete": False}, {"errored": True}, {"deferred_changes": [{}]}]:
            with self.assertRaises(ValueError):
                review(dict(PLAN, **flag), [])


def proxy(cloud, ip="10.10.1.20"):
    key, value = INTERNAL[cloud]
    return {"metadata": {"annotations": {key: value}},
            "spec": {"type": "LoadBalancer", "ports": [{"port": 443}],
                     "loadBalancerSourceRanges": ["10.80.0.0/24"]},
            "status": {"loadBalancer": {"ingress": [{"ip": ip}]}}}


class Edge(unittest.TestCase):
    def test_three_private_services(self):
        for cloud in INTERNAL:
            verify(proxy(cloud), cloud, "10.80.0.0/24")

    def test_wrong_service_or_public_ip(self):
        svc = proxy("azure")
        for update in [{"externalIPs": ["10.0.0.1"]}, {"ports": [{"port": 80}]}, {"type": "NodePort"}]:
            with self.assertRaises(ValueError):
                verify(dict(svc, spec={**svc["spec"], **update}), "azure", "10.80.0.0/24")
        with self.assertRaises(ValueError):
            verify(proxy("gcp", "203.0.113.10"), "gcp", "10.80.0.0/24")
        with self.assertRaises(ValueError):
            verify(proxy("aws"), "gcp", "10.80.0.0/24")

    def test_nlb_dns_checks_all_addresses(self):
        svc = proxy("aws")
        svc["status"]["loadBalancer"]["ingress"] = [{"hostname": "internal.example.org"}]
        with patch("socket.getaddrinfo", return_value=[(2, 1, 6, "", ("10.0.0.1", 443))]) as lookup:
            verify(svc, "aws", "10.80.0.0/24")
            lookup.return_value.append((2, 1, 6, "", ("203.0.113.5", 443)))
            with self.assertRaises(ValueError):
                verify(svc, "aws", "10.80.0.0/24")


class Delivery(unittest.TestCase):
    """Exercise the real driver in a disposable checkout with offline CLI doubles."""
    def setUp(self):
        scratch = tempfile.TemporaryDirectory()
        self.addCleanup(scratch.cleanup)
        self.root = Path(scratch.name)
        shutil.copytree(ROOT / "scripts", self.root / "scripts")
        shutil.copytree(ROOT / "terraform" / "stacks", self.root / "terraform" / "stacks",
                        ignore=shutil.ignore_patterns(".terraform", "backend.tmp"))
        self.commands = self.root / "calls"
        (self.root / "bin").mkdir()
        for cli in ["terraform", "kubectl", "aws", "az", "kubelogin", "gcloud", "git", "curl"]:
            tool = self.root / "bin" / cli
            tool.write_text("""#!/usr/bin/env bash
set -eu
echo "${0##*/} $*" >> calls
case "${0##*/} $*" in
  'git rev-parse HEAD') echo abc ;;
  'aws sts '*|'az account '*) echo 123456789012 ;;
  'gcloud config '*) echo test-project ;;
  'terraform '*" show -json "*) echo "$FAKE_PLAN" ;;
  'kubectl get crd '*'-o name') echo existing ;;
  'kubectl get crd '*) echo true ;;
  'kubectl -n kong get service '*) echo "$FAKE_SERVICE" ;;
  'curl '*) exit 91 ;;
esac
""")
            tool.chmod(0o755)

    def invoke(self, cloud, layer, mode="plan", digest=None):
        env = dict(
            PATH=str(self.root / "bin") + os.pathsep + os.environ["PATH"], HOME=str(self.root),
            GITHUB_SHA="abc", CLUSTER_NAME="test-lab", REGION="test-region", CLOUD=cloud,
            LAYER=layer, MODE=mode, APPROVED_DIGEST=digest or "", CLIENT_CIDR="10.80.0.0/24",
            MANAGEMENT_CIDR="10.80.0.0/24", K8S_VERSION="1.35", STATE_STORE="sample",
            STATE_CONTAINER="test", ARM_SUBSCRIPTION_ID="123456789012", ARM_TENANT_ID="example",
            AWS_ACCOUNT_ID="123456789012", GCP_PROJECT="test-project",
            FAKE_PLAN=json.dumps(PLAN), FAKE_SERVICE=json.dumps(proxy(cloud)),
        )
        self.commands.write_text("")
        result = subprocess.run(["bash", "scripts/platform.sh"], env=env, cwd=self.root,
                                capture_output=True, text=True)
        self.assertFalse((self.root / "terraform/stacks/kong/backend.tf").exists())
        return result, self.commands.read_text()

    def test_plans_do_not_write_and_states_are_separate(self):
        for cloud in INTERNAL:
            for layer in ["cluster", "kong"]:
                result, calls = self.invoke(cloud, layer)
                self.assertEqual(result.returncode, 0, result.stderr)
                self.assertIn(f"platform/{cloud}/test-region/test-lab/{layer}", calls)
                self.assertNotIn(" apply ", calls)
                self.assertNotIn("kubectl create", calls)

    def test_unapproved_apply_stops(self):
        for digest in ["", "a" * 64]:
            result, calls = self.invoke("azure", "kong", "apply", digest)
            self.assertNotEqual(result.returncode, 0)
            self.assertNotIn(" apply ", calls)
            self.assertNotIn("kubectl create", calls)

    def test_approved_kong_checks_rollout(self):
        for cloud in INTERNAL:
            result, _ = self.invoke(cloud, "kong")
            digest = result.stdout.split("Review digest ")[1].splitlines()[0]
            result, calls = self.invoke(cloud, "kong", "apply", digest)
            self.assertEqual(result.returncode, 0, result.stderr)
            self.assertIn(" apply ", calls)
            self.assertIn("rollout status deployment/kong-gateway", calls)
            self.assertIn("get service kong-gateway-proxy", calls)
