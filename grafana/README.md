# Grafana dashboards by role

Open a dashboard with synthetic data in minutes. The [incident walkthrough](https://github.com/yoaoxd/yoaoxd/blob/main/articles/grafana-dashboards.md) explains the decisions behind the panels. Captures below come from Grafana OSS 12.3.1 using the same **Classic JSON** files in this folder.

## Import a demo

1. In **Connections → Add new connection**, add the bundled [TestData source](https://grafana.com/docs/grafana/latest/datasources/testdata/) once. An existing TestData connection works too.
2. Pick **Demo JSON** below. Save the raw file or copy its contents. In Grafana open **Dashboards → New → Import**, upload the file or paste the JSON, then choose TestData and import. [Grafana import instructions](https://grafana.com/docs/grafana/latest/visualizations/dashboards/build-dashboards/import-dashboards/).
3. Keep the saved UTC window. The examples contain fixed CSV observations, so moving to “now” can move the chart past the sample. No additional plugin, API key or business database is needed.

Demo and live dashboards use different UIDs. When importing a second copy of the same dashboard, choose another UID to keep existing edits.

| Role | Preview | Demo JSON | PostgreSQL JSON |
| --- | --- | --- | --- |
| CTO | [Image](previews/cto.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/cto.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/cto.json) |
| DevOps | [Image](previews/devops.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/devops.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/devops.json) |
| CFO | [Image](previews/cfo.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/cfo.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/cfo.json) |
| Product and growth | [Image](previews/product.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/product.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/product.json) |
| Customer support | [Image](previews/support.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/support.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/support.json) |
| Security | [Image](previews/security.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/security.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/security.json) |
| MLOps | [Image](previews/mlops.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/mlops.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/mlops.json) |
| Engineering managers | [Image](previews/engineering.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/engineering.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/engineering.json) |
| Sales operations | [Image](previews/sales.png) | [Demo JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/demo/sales.json) | [PostgreSQL JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/sales.json) |

## Connect your own sources

The **PostgreSQL** variants query one role-specific table or view in the `devops` schema. [schema.sql](schema.sql) defines each field’s meaning, unit and order. In a real installation expose equivalent views over approved aggregates. Use a dedicated read-only data source restricted to the rows and columns a team may see. A dashboard and its filters do not enforce database permissions.

Each row represents one observation in UTC. Keep one row per timestamp. Supply a complete snapshot for the most recent row in each reporting interval. Four numeric KPIs, two trend series, category values and a JSON array of detail rows feed the panels. Percentages use a 0–100 scale. Precompute rolling windows in the source, show missing measurements as null and monitor source freshness independently. Trend lines span the selected window. Cards, bars and detail tables use its latest row. Demo colors illustrate the incident. Configure live thresholds with each owner.

Try this only against an **empty disposable database** named `helper_lab` using a local PostgreSQL connection. The schema and fixtures create tables and insert fictional data. Keep the lab separate from production.

```sh
psql -X -v ON_ERROR_STOP=1 -d helper_lab -f grafana/schema.sql
psql -X -v ON_ERROR_STOP=1 -d helper_lab -f grafana/fixtures.sql
python3 scripts/check_sql.py | psql -X -v ON_ERROR_STOP=1 -d helper_lab
```

For fixture playback, set the dashboard end to **2026-12-01 11:00 UTC**, with one hour for CTO, DevOps, Support, Security and MLOps, 14 days for Product and Engineering, or 30 days for Sales. CFO uses **2026-07-01 00:00 to 2026-12-01 00:00 UTC**. Each cost timestamp marks the close of the preceding month.

The extra [Prometheus JSON](https://raw.githubusercontent.com/yoaoxd/devops-helper/main/grafana/live/prediction-prometheus.json) uses `prediction_operations_total{service="predict",environment="prod"}` grouped by `region` and `outcome` with outcomes `good` and `bad`, plus classic `prediction_duration_seconds_bucket` histograms with the same service, environment, region, revision and upper-bound label `le`. Confirm label names, 5-minute scrape coverage and the 99.9% objective. Zero traffic leaves ratios undefined. Alerting rules are separate from these visualizations.

## File provisioning

The import UI resolves the data source input. For [file provisioning](https://grafana.com/docs/grafana/latest/administration/provisioning/), replace the sample UID below with your existing data source UID, then place the output under a configured dashboard provider. The converter only writes JSON to stdout.

```sh
mkdir -p dist
python3 scripts/provision.py grafana/live/devops.json observability-prod > dist/devops.json
```

To change the examples, edit [catalog.py](catalog.py) and run `make dashboards` from the repository root. Regenerate the PNGs from the matching demo dashboards in kiosk mode after changing layouts or values. Run `make test` before publishing.

## Gallery

### CTO · Release readiness

Attainment is still above 99.9%, but both burn windows end at 18×. I would pause the rollout.

[![Attainment is still above 99.9%, but both burn windows end at 18×. I would pause the rollout.](previews/cto.png)](demo/cto.json)

### DevOps · Canary diagnosis

The candidate took 500 operations and failed 150. Stable failed 30 out of 9,500. Check the route weights after rollback.

[![The candidate took 500 operations and failed 150. Stable failed 30 out of 9,500. Check the route weights after rollback.](previews/devops.png)](demo/devops.json)

### CFO · Serving economics

Serving cost rose from $4,000 to $6,000. Successful volume grew 25%, leaving a 20% rise in cost per thousand.

[![Serving cost rose from $4,000 to $6,000. Successful volume grew 25%, leaving a 20% rise in cost per thousand.](previews/cfo.png)](demo/cfo.json)

### Product · Task completion

The candidate converted 269 of 625 sessions. Stable converted 7,481 of 11,875. Compare the cohort mix before acting.

[![The candidate converted 269 of 625 sessions. Stable converted 7,481 of 11,875. Compare the cohort mix before acting.](previews/product.png)](demo/product.json)

### Support · Incident response

The support system identifies 74 distinct accounts and 28 open cases. The next update is due at 11:15 UTC.

[![The support system identifies 74 distinct accounts and 28 open cases. The next update is due at 11:15 UTC.](previews/support.png)](demo/support.json)

### Security · Identity and audit

Expired credentials explain 48 of 86 denials. The two privileged grants need a separate review.

[![Expired credentials explain 48 of 86 denials. The two privileged grants need a separate review.](previews/security.png)](demo/security.json)

### MLOps · Model quality

The candidate’s p95 reached 1.71 seconds. Only 60 of 500 predictions have verified labels, so recall stays pending.

[![The candidate’s p95 reached 1.71 seconds. Only 60 of 500 predictions have verified labels, so recall stays pending.](previews/mlops.png)](demo/mlops.json)

### Engineering · Delivery flow

Four of seven blocked reviews belong to Platform. Rotate a reviewer and check how long the oldest item stays open.

[![Four of seven blocked reviews belong to Platform. Rotate a reviewer and check how long the oldest item stays open.](previews/engineering.png)](demo/engineering.json)

### Sales operations · Adoption and SLA

Enterprise availability closed at 99.94% against a 99.95% target. Review the three contracts before discussing credits.

[![Enterprise availability closed at 99.94% against a 99.95% target. Review the three contracts before discussing credits.](previews/sales.png)](demo/sales.json)
