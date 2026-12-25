# Run a GitOps drill

Render the Kustomize base locally with `kubectl kustomize gitops/app` or `kustomize build gitops/app`. The base serves a ConfigMap on two unprivileged web Pods behind a ClusterIP service. It expects the namespace `helper-lab` to exist. Changing the page changes the ConfigMap hash and triggers a rollout.

Choose **one** controller for a disposable cluster. Start with a fork and replace the source URL. Pin the reviewed commit and an image digest, restrict the Argo project or Flux service account to the target namespace, and confirm your controller CRDs support the API versions. Review the diff before applying the selected manifest from [controllers](controllers). The Argo application has manual sync. The Flux Kustomization starts suspended with pruning disabled. Resume it deliberately after review. The source controller can still fetch Git while reconciliation is suspended.

## Preview without credentials

```sh
python3 scripts/gitops.py argo status helper --server cd.example.org
python3 scripts/gitops.py argo sync helper --server cd.example.org --revision "$(git rev-parse HEAD)"
python3 scripts/gitops.py flux status helper --context lab
python3 scripts/gitops.py flux sync helper --context lab
```

Add `--execute` only after checking the printed destination and authenticating with the selected CLI. Argo sync expects one Git source. Match its configured target to the requested SHA or the subsequent sync check can time out. Flux reconciles the configured source including new upstream commits. Check the source revision first. Neither script installs controllers or prunes resources.

## Verify and roll back

Inspect the controller revision, then run `kubectl --context lab -n helper-lab rollout status deployment/helper --timeout=3m`. Forward the service with `kubectl --context lab -n helper-lab port-forward service/helper 8080:80` and check the response at `http://127.0.0.1:8080/`. If the namespace denies all ingress, allow only the traffic you intend to test. For rollback, revert the change in the source repository, reconcile that revision and repeat both checks. With pruning off, review obsolete generated ConfigMaps separately.
