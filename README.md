# DevOps Helper

[![Validate](https://github.com/yoaoxd/devops-helper/actions/workflows/validate.yml/badge.svg)](https://github.com/yoaoxd/devops-helper/actions/workflows/validate.yml)
[![Dashboard SQL](https://github.com/yoaoxd/devops-helper/actions/workflows/sql.yml/badge.svg)](https://github.com/yoaoxd/devops-helper/actions/workflows/sql.yml)

Reusable infrastructure modules, Grafana dashboards and delivery tools for a platform team. Start with a simulated incident, follow one model release across nine teams, then run the infrastructure and release checks locally.

[Private Kubernetes](terraform/stacks/README.md) · [Dashboard gallery](grafana/README.md) · [Terraform modules](terraform/README.md) · [GitOps drill](gitops/README.md) · [Actions](.github/workflows) · [Release guide](#release-a-version)

[![The candidate handles 5% of operations and accounts for 150 of 180 failures. The stable and candidate p95 latency curves separate shortly after rollout.](grafana/previews/devops.png)](grafana/demo/devops.json)

**Where would you look first?** The candidate takes 5% of traffic and accounts for 83% of failures. Open the [on-call dashboard](grafana/demo/devops.json), check the [CTO’s remaining error budget](grafana/demo/cto.json) and compare the [CFO’s unit costs](grafana/demo/cfo.json). All numbers are synthetic. [Read the incident walkthrough](https://github.com/yoaoxd/yoaoxd/blob/main/articles/grafana-dashboards.md).

## Private Kubernetes with Kong

Choose [EKS](terraform/modules/eks), [AKS](terraform/modules/aks) or [GKE](terraform/modules/gke). Start with a private control plane, private nodes and outbound NAT. Connect the management runner, then install [Kong](terraform/modules/kong) with a separate state and an internal HTTPS load balancer.

[Run the checks](.github/workflows/private-platform-checks.yml) · [Configure OIDC and delivery](terraform/stacks/README.md) · [Read the architecture walkthrough](https://github.com/yoaoxd/yoaoxd/blob/main/articles/kubernetes-platform.md)

## Pick a starting point

| Goal | What to use | What it does |
| --- | --- | --- |
| Explore a dashboard | [9 TestData JSONs](grafana/demo) | Import synthetic examples in Grafana without a database |
| Connect telemetry | [9 PostgreSQL views and one Prometheus dashboard](grafana/live) | Bind a source at import or [prepare a file](scripts/provision.py) for provisioning |
| Provision a foundation | [11 Terraform modules](terraform/modules) | Compose networks, object stores, private clusters, Kong and tenant isolation |
| Practice a rollout | [Kustomize app](gitops/app) and [controller examples](gitops/controllers) | Compare manual Argo CD sync with Flux reconciliation |
| Review a change | [Validation](.github/workflows/validate.yml) and [PostgreSQL checks](.github/workflows/sql.yml) | Exercise fixture queries, module plans and generated files |
| Cut a release | [Version calculator](scripts/semver.py) and [release workflow](.github/workflows/release.yml) | Preview a stable tag and optionally publish release notes |

## Quick start

Python 3.9+ and Git are enough for these commands. They do not access a cluster or cloud account.

```sh
git clone https://github.com/yoaoxd/devops-helper.git
cd devops-helper
python3 -m unittest discover -s tests -v
python3 scripts/semver.py minor --base v1.4.3
python3 scripts/gitops.py flux status helper --context lab
python3 scripts/gitops.py argo status helper --server cd.example.org
```

Expect `v1.5.0` and two command previews. Review the [GitOps guide](gitops/README.md) before using `--execute`. To explore dashboards, add **TestData** in Grafana and import [devops.json](grafana/demo/devops.json) from **Dashboards → New → Import**. Keep its saved time range.

| Command | Requirement | Effect |
| --- | --- | --- |
| `make test` | Python and Git | Run local tests |
| `make dashboards` | Python | Rebuild JSON and SQL from [catalog.py](grafana/catalog.py) |
| `make terraform-test` | Terraform 1.7+ and registry access | Download providers, validate and run mock plans |
| `make render` | kubectl | Print the Kubernetes resources locally |

## Release a version

The calculator reads stable `vMAJOR.MINOR.PATCH` tags reachable from HEAD and starts at `v0.0.0` when there are none. Fetch full history and tags for automatic calculation. `fix:` and `perf:` increment patch, `feat:` increments minor, and `!` or a `BREAKING CHANGE:` footer increments major. The largest change wins. Documentation-only changes stop automatic calculation. An explicit bump is available.

```sh
python3 scripts/semver.py auto
python3 scripts/semver.py major --base v1.4.3
```

Run **Actions → Semantic release** on `main` to preview the next version. The workflow runs the reusable validation jobs first. Review the separate Dashboard SQL check when changing queries. Select **publish** only when ready. That job checks the current main SHA, creates a new tag without moving existing tags and generates GitHub release notes for the checked commit. Only that job requests write access. If publication fails after tag creation, verify its target and finish the release from the existing tag. Do not bump again to repair missing notes.

This public repository runs checks and supports optional releases. The private platform workflow requires an explicitly enabled private copy, OIDC federation and a restricted management runner. Pin dependencies to reviewed revisions, protect the release branch and keep Terraform state and data source credentials outside Git.
