"""Emit PostgreSQL checks for a scratch database. Pipe the output to psql."""
import json
from pathlib import Path

base = Path(__file__).resolve().parents[1] / "grafana"
for demo in sorted((base / "demo").glob("*.json")):
    window = json.loads(demo.read_text())["time"]
    live = json.loads((base / "live" / demo.name).read_text())
    condition = f"observed_at BETWEEN '{window['from']}' AND '{window['to']}'"
    for panel in live["panels"]:
        sql = panel["targets"][0]["rawSql"].replace("$__timeFilter(observed_at)", condition)
        print(f"-- {demo.stem} / panel {panel['id']}")
        print("DO $check$ BEGIN")
        print(f"  IF NOT EXISTS ({sql}) THEN RAISE EXCEPTION 'Empty {demo.stem} panel {panel['id']}'; END IF;")
        print("END $check$;")
