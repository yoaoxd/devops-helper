"""Generate classic Grafana dashboards and a disposable SQL lab (Python 3.9+)."""
import csv
import io
import json
from datetime import datetime, timedelta, timezone
from pathlib import Path

from catalog import ROLES

HERE = Path(__file__).parent
TEST = "grafana-testdata-datasource"
PG = "grafana-postgresql-datasource"
PROM = "prometheus"
TYPES = {TEST: ("TESTDATA", "TestData"), PG: ("POSTGRES", "PostgreSQL"), PROM: ("PROMETHEUS", "Prometheus")}
END = datetime(2026, 12, 1, 11, tzinfo=timezone.utc)


def stamp(t):
    return t.isoformat().replace("+00:00", "Z")


def as_csv(rows):
    out = io.StringIO()
    csv.writer(out, lineterminator="\n").writerows(rows)
    return out.getvalue()


def dashboard(key, title, description, plugin, window):
    var, label = TYPES[plugin]
    name = "DS_" + var
    source = {"type": plugin, "uid": "${" + name + "}"}
    demo = plugin == TEST
    mode = "demo" if demo else "live"
    board = {
        "__inputs": [dict(name=name, label=label, type="datasource", pluginId=plugin, pluginName=label)],
        "id": None, "uid": "dh-" + key + "-" + mode, "schemaVersion": 39, "version": 1,
        "title": title + ("  /  DEMO" if demo else ""),
        "description": ("Synthetic example. " if demo else "") + description,
        "tags": ["devops-helper", key, mode], "timezone": "utc", "editable": True,
        "refresh": "", "time": {"from": "now-" + window, "to": "now"},
        "templating": {"list": []}, "annotations": {"list": []}, "panels": [],
    }
    return board, source


def panel(board, source, kind, title, unit, pos, targets, options, defaults=None):
    x, y, w, h = pos
    cfg = dict(unit=unit, color={"mode": "palette-classic"}, noValue="No data")
    cfg.update(defaults or {})
    for idx, target in enumerate(targets):
        target.update(refId=chr(65 + idx), datasource=source)
    board["panels"].append(dict(
        id=len(board["panels"]) + 1, title=title, type=kind, gridPos=dict(x=x, y=y, w=w, h=h),
        datasource=source, targets=targets, fieldConfig={"defaults": cfg, "overrides": []}, options=options,
    ))


def chart():
    return {
        "legend": {"showLegend": True, "displayMode": "list", "placement": "bottom"},
        "tooltip": {"mode": "multi", "sort": "desc"},
    }


def lines():
    return {"custom": {"drawStyle": "line", "lineWidth": 3, "fillOpacity": 16,
                       "gradientMode": "opacity", "showPoints": "always", "pointSize": 5,
                       "spanNulls": False, "lineInterpolation": "linear"}}


def write(board, folder, name):
    path = HERE / folder / (name + ".json")
    path.parent.mkdir(exist_ok=True)
    path.write_text(json.dumps(board, indent=2, ensure_ascii=False) + "\n", encoding="utf8")


def dates(key, spec):
    if key == "cfo":
        return [datetime(2026, m, 1, tzinfo=timezone.utc) for m in range(7, 13)]
    span = {"1h": 1, "14d": 336, "30d": 720}[spec["window"]]
    return [END - timedelta(hours=span * n / 12) for n in reversed(range(13))]


def build(key, spec, demo):
    board, source = dashboard(key, spec["title"], spec["decision"], TEST if demo else PG, spec["window"])
    times = dates(key, spec)
    if demo:
        board["time"] = {"from": stamp(times[0]), "to": stamp(times[-1])}
    table = "devops." + key
    latest = f"FROM {table} WHERE $__timeFilter(observed_at) ORDER BY observed_at DESC LIMIT 1"

    def query(rows, sql, fmt="table"):
        if demo:
            return [dict(scenarioId="csv_content", csvContent=as_csv(rows))]
        return [dict(rawQuery=True, rawSql=sql, format=fmt)]

    reduce = dict(values=False, calcs=["lastNotNull"], fields="")
    for i, (title, value, unit, color, decimals) in enumerate(spec["stats"]):
        panel(board, source, "stat", title, unit, (i * 6, 0, 6, 4),
              query([["Value"], [value]], f"SELECT kpi_{i+1} AS value {latest}"),
              dict(reduceOptions=reduce, colorMode="value", graphMode="none", textMode="value",
                   justifyMode="center", orientation="horizontal", text={"valueSize": 39}),
              dict(color=dict(mode="fixed", fixedColor=color if demo else "blue"), decimals=decimals))

    title, unit, series = spec["trend"]
    rows = [["Time", *series]] + [[stamp(t), *values] for t, values in zip(times, zip(*series.values()))]
    fields = ", ".join(f'trend_{n} AS "{name}"' for n, name in enumerate(series, 1))
    sql = f'SELECT observed_at AS "time", {fields} FROM {table} WHERE $__timeFilter(observed_at) ORDER BY observed_at'
    panel(board, source, "timeseries", title, unit, (0, 4, 15, 8), query(rows, sql, "time_series"), chart(), lines())

    title, unit, bars, ceiling = spec["bars"]
    fields = ", ".join(f'bar_{n} AS "{name}"' for n, name in enumerate(bars, 1))
    panel(board, source, "bargauge", title, unit, (15, 4, 9, 8),
          query([list(bars), list(bars.values())], f"SELECT {fields} {latest}"),
          dict(reduceOptions=reduce, orientation="horizontal", displayMode="basic",
               text={"titleSize": 16, "valueSize": 21}, showUnfilled=True, namePlacement="left", valueMode="color", sizing="auto"),
          {"min": 0, **({"max": ceiling} if demo or unit == "percent" else {})})

    title, headers, details = spec["table"]
    cols = ", ".join(f'items->>{n} AS "{name}"' for n, name in enumerate(headers))
    sql = f"SELECT {cols} FROM (SELECT details {latest}) snapshot CROSS JOIN LATERAL jsonb_array_elements(details) AS cells(items)"
    panel(board, source, "table", title, "none", (0, 12, 24, 6),
          query([headers, *details], sql), dict(showHeader=True, cellHeight="sm"))
    write(board, "demo" if demo else "live", key)


def prometheus():
    board, source = dashboard("prediction", "DevOps · Prediction SLO", "Production service and revision breakdown.", PROM, "1h")
    labels = 'service="predict",environment="prod"'
    def rate(window, bad=False):
        selection = labels + (',outcome="bad"' if bad else '')
        return f'sum(rate(prediction_operations_total{{{selection}}}[{window}]))'
    def burn(window):
        return f'{rate(window, True)} / ({rate(window)} > 0) / 0.001'
    panels = [
        ("Traffic · operations/s", "ops", [(rate("5m"), "All operations")]),
        ("Burn rate · 99.9% SLO", "suffix:×", [(burn("5m"), "5 min"), (burn("1h"), "1 hour")]),
        ("p95 by revision", "s", [(f'histogram_quantile(0.95, sum by (le, region, revision) (rate(prediction_duration_seconds_bucket{{{labels}}}[5m])))', "{{region}} · {{revision}}")]),
        ("Failure ratio by region", "percentunit", [(rate("5m", True).replace("sum(", "sum by (region) (") + " / (" + rate("5m").replace("sum(", "sum by (region) (") + " > 0)", "{{region}}")]),
    ]
    for i, (title, unit, queries) in enumerate(panels):
        targets = [dict(expr=expr, legendFormat=name, range=True, instant=False) for expr, name in queries]
        panel(board, source, "timeseries", title, unit, (i % 2 * 12, i // 2 * 9, 12, 9), targets, chart(), lines())
    board["refresh"] = "30s"
    write(board, "live", "prediction-prometheus")


def contract():
    ddl = ["-- Run once in a disposable, empty PostgreSQL database or expose equivalent read-only views.",
           "BEGIN;", "CREATE SCHEMA devops;"]
    seed = ["-- Synthetic data only. Use the demo time windows in this lab.", "BEGIN;"]
    for key, spec in ROLES.items():
        fields = ["observed_at timestamptz PRIMARY KEY"]
        fields.extend(f"kpi_{i} double precision  -- {item[0]} ({item[2]})" for i, item in enumerate(spec["stats"], 1))
        for group, labels in [("trend", spec["trend"][2]), ("bar", spec["bars"][2])]:
            fields.extend(f"{group}_{i} double precision  -- {name} ({spec['trend' if group == 'trend' else 'bars'][1]})" for i, name in enumerate(labels, 1))
        fields.append("details jsonb  -- " + " | ".join(spec["table"][1]))
        ddl.append(f"CREATE TABLE devops.{key} (\n    " + "\n  , ".join(fields) + "\n);")
        dates_list = dates(key, spec)
        vals = []
        for i, t in enumerate(dates_list):
            final = i == len(dates_list) - 1
            details = spec["table"][2] if final else []
            row = [f"'{stamp(t)}'"]
            row.extend(str(k[1]) if final else "NULL" for k in spec["stats"])
            row.extend(str(col[i]) if col[i] is not None else "NULL" for col in spec["trend"][2].values())
            row.extend(str(n) if final else "NULL" for n in spec["bars"][2].values())
            row.append("'" + json.dumps(details, ensure_ascii=False).replace("'", "''") + "'")
            vals.append("(" + ", ".join(row) + ")")
        seed.append(f"INSERT INTO devops.{key} VALUES\n  " + ",\n  ".join(vals) + ";")
    for name, content in [("schema", ddl), ("fixtures", seed)]:
        (HERE / (name + ".sql")).write_text("\n\n".join(content + ["COMMIT;"]) + "\n", encoding="utf8")


if __name__ == "__main__":
    for key, spec in ROLES.items():
        build(key, spec, True)
        build(key, spec, False)
    prometheus()
    contract()
