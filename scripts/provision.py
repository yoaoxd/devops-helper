"""Convert one classic import into a Grafana file-provisioning definition."""
import argparse
import json
import re
import sys
from pathlib import Path


def bind(board, uid):
    if not re.fullmatch(r"[a-zA-Z0-9_-]{1,40}", uid):
        raise ValueError("Use a Grafana datasource UID with 1–40 letters, digits, underscores or hyphens.")
    spec, = board["__inputs"]
    placeholder = "${" + spec["name"] + "}"
    def resolved(item):
        if isinstance(item, list):
            return [resolved(child) for child in item]
        if not isinstance(item, dict):
            return item
        if item.get("uid") == placeholder and item.get("type") == spec["pluginId"]:
            return {**item, "uid": uid}
        return {k: resolved(v) for k, v in item.items()}
    output = resolved(board)
    del output["__inputs"]
    if placeholder in json.dumps(output):
        raise ValueError("Unbound datasource reference")
    return output


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("file", type=Path)
    parser.add_argument("uid", help="Existing Grafana datasource UID")
    args = parser.parse_args()
    result = bind(json.loads(args.file.read_text(encoding="utf8")), args.uid)
    json.dump(result, sys.stdout, indent=2, ensure_ascii=False)
    print()
