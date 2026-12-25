"""Preview a bounded GitOps operation. Pass --execute to contact a controller."""
import argparse
import re
import shlex
import subprocess
import sys


def valid(value):
    if not re.fullmatch(r"[A-Za-z0-9][A-Za-z0-9./_:@-]{0,252}", value):
        raise argparse.ArgumentTypeError("Invalid target or option-like argument.")
    return value


def commands(argv):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("controller", choices=["argo", "flux"])
    parser.add_argument("action", choices=["status", "sync"])
    parser.add_argument("name", type=valid)
    parser.add_argument("--server", type=valid, help="Argo CD API server host[:port]")
    parser.add_argument("--context", type=valid, help="Explicit kubeconfig context for Flux")
    parser.add_argument("--namespace", type=valid)
    parser.add_argument("--revision", help="Full Git commit for a single-source Argo application")
    parser.add_argument("--execute", action="store_true")
    args = parser.parse_args(argv)
    if args.controller == "argo":
        if not args.server or args.context or args.namespace:
            parser.error("Argo requires --server and uses its own authenticated connection")
        cmd = ["argocd", "--server", args.server, "app"]
        if args.action == "sync":
            if not re.fullmatch("[a-f0-9]{40}", args.revision or ""):
                parser.error("Pin Argo sync with --revision and a full lowercase commit SHA")
            steps = [cmd + ["sync", args.name, "--revision", args.revision, "--timeout", "300"],
                     cmd + ["wait", args.name, "--sync", "--health", "--timeout", "300"]]
        else:
            if args.revision:
                parser.error("--revision only applies to Argo sync")
            steps = [cmd + ["get", args.name]]
    else:
        if not args.context or args.server or args.revision:
            parser.error("Flux requires --context and follows the revision in its source")
        cmd = ["flux", "--context", args.context, "--namespace", args.namespace or "flux-system", "--timeout=5m"]
        if args.action == "status":
            steps = [cmd + ["get", "kustomizations", args.name]]
        else:
            steps = [cmd + ["reconcile", "kustomization", args.name, "--with-source"]]
    return args.execute, steps


def main(argv):
    execute, steps = commands(argv)
    for step in steps:
        print(("$ " if execute else "Preview  ") + shlex.join(step), flush=True)
        if execute:
            subprocess.run(step, check=True, timeout=330)


if __name__ == "__main__":
    main(sys.argv[1:])
