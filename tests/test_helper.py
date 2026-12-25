import contextlib
import csv
import io
import json
import subprocess
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

from scripts import gitops, provision, semver

ROOT = Path(__file__).resolve().parents[1]
GRAFANA = ROOT / "grafana"


class Releases(unittest.TestCase):
    def test_resets_lower_digits(self):
        for level, expected in [("major", "v3.0.0"), ("minor", "v2.11.0"), ("patch", "v2.10.10")]:
            self.assertEqual(semver.next_tag("v2.10.9", level), expected)

    def test_invalid_tag(self):
        for value in ["v1.00.1", "v1.0.1-rc.2", "v1.2", "-v", "1.2.3"]:
            with self.assertRaises(ValueError):
                semver.parse(value)

    def test_conventional_commits(self):
        self.assertEqual(semver.classify(["fix: retry", "feat(ui): preview"]), "minor")
        self.assertEqual(semver.classify(["feat: add", "fix!: remove"]), "major")
        self.assertEqual(semver.classify(["refactor: schema\n\nBREAKING CHANGE: old name"]), "major")
        self.assertEqual(semver.classify(["perf: batch", "docs: typo"]), "patch")
        with self.assertRaises(ValueError):
            semver.classify(["chore: lint"])

    def test_reachable_history(self):
        with tempfile.TemporaryDirectory() as td:
            def run(*args):
                return subprocess.check_output(["git", "-c", "user.name=Test", "-c", "user.email=test@example.org",
                                                "-c", "commit.gpgsign=false", *args], cwd=td, text=True).strip()
            run("init", "-q")
            run("commit", "--allow-empty", "-qm", "feat!: before tag")
            run("tag", "v1.9.0")
            run("tag", "v1.10.0")
            run("tag", "v2.0.0-rc.2")
            run("commit", "--allow-empty", "-qm", "fix: new")
            run("commit", "--allow-empty", "-qm", "docs: example")
            with patch.object(semver, "git", run):
                self.assertEqual(semver.propose("auto"), "v1.10.1")


class GitOps(unittest.TestCase):
    def test_no_network_by_default(self):
        with patch.object(subprocess, "run") as run, contextlib.redirect_stdout(io.StringIO()):
            gitops.main(["flux", "sync", "app", "--context", "lab"])
            run.assert_not_called()

    def test_flux_scoped(self):
        ok, steps = gitops.commands(["flux", "sync", "web", "--context", "lab", "--execute"])
        self.assertTrue(ok)
        self.assertEqual(steps[0][-4:], ["reconcile", "kustomization", "web", "--with-source"])
        self.assertIn("flux-system", steps[0])

    def test_argo_waits_and_stops_on_failure(self):
        args = ["argo", "sync", "web", "--revision", "a" * 40, "--server", "cd.example.org", "--execute"]
        steps = gitops.commands(args)[1]
        self.assertIn("--health", steps[1])
        self.assertNotIn("--prune", steps[0])
        with patch.object(subprocess, "run", side_effect=subprocess.CalledProcessError(1, "argocd")) as run:
            with self.assertRaises(subprocess.CalledProcessError), contextlib.redirect_stdout(io.StringIO()):
                gitops.main(args)
            self.assertEqual(run.call_count, 1)

    def test_missing_or_ambiguous_target(self):
        for argv in [["argo", "sync", "api", "--server", "prod"], ["flux", "sync", "app"],
                     ["argo", "status", "x", "--server", "cd", "--namespace", "lab"],
                     ["flux", "status", "a;echo", "--context", "test"]]:
            with self.assertRaises(SystemExit), contextlib.redirect_stderr(io.StringIO()):
                gitops.commands(argv)


class Dashboards(unittest.TestCase):
    def test_models(self):
        uids = set()
        for path in GRAFANA.glob("*/*.json"):
            board = json.loads(path.read_text())
            self.assertNotIn(board["uid"], uids)
            uids.add(board["uid"])
            self.assertIsNone(board["id"])
            occupied = set()
            for p in board["panels"]:
                r = p["gridPos"]
                self.assertLessEqual(r["x"] + r["w"], 24)
                cells = {(x, y) for x in range(r["x"], r["x"] + r["w"])
                         for y in range(r["y"], r["y"] + r["h"])}
                self.assertTrue(cells and not occupied.intersection(cells))
                occupied.update(cells)
                self.assertTrue(p["targets"])
                for target in p["targets"]:
                    self.assertEqual(target["datasource"], p["datasource"])
                    if "csvContent" in target:
                        rows = list(csv.reader(io.StringIO(target["csvContent"])))
                        self.assertGreater(len(rows), 1)
                        self.assertTrue(all(len(row) == len(rows[0]) for row in rows))
            bound = provision.bind(board, "test-uid")
            self.assertNotIn("__inputs", bound)
            self.assertTrue(all(p["datasource"]["uid"] == "test-uid" for p in bound["panels"]))
        self.assertEqual(len(uids), 19)

    def test_demo_pairs(self):
        demos = list((GRAFANA / "demo").glob("*.json"))
        self.assertEqual(len(demos), 9)
        for path in demos:
            demo = json.loads(path.read_text())
            live = json.loads((GRAFANA / "live" / path.name).read_text())
            self.assertEqual([p["title"] for p in demo["panels"]], [p["title"] for p in live["panels"]])
            self.assertTrue((GRAFANA / "previews" / (path.stem + ".png")).read_bytes().startswith(b"\x89PNG"))
            self.assertTrue(all("$__timeFilter" in p["targets"][0]["rawSql"] for p in live["panels"]))

    def test_incident(self):
        def stats(role):
            panels = json.loads((GRAFANA / "demo" / (role + ".json")).read_text())["panels"]
            return [float(p["targets"][0]["csvContent"].splitlines()[1]) for p in panels[:4]]
        count, failed, canary, stable = stats("devops")
        attainment, budget, burn, bad = stats("cto")
        self.assertAlmostEqual(burn, failed / count / 0.001)
        self.assertAlmostEqual(attainment, 100 * (1 - bad / 1_000_000))
        self.assertAlmostEqual(budget, 100 * (1 - bad / 1000))
        self.assertAlmostEqual(failed, (0.05 * canary + 0.95 * stable) * count / 100, delta=0.1)
        cost, per_thousand, change, _ = stats("cfo")
        self.assertEqual(per_thousand, cost * 1000 / 100_000)
        self.assertAlmostEqual(change, 100 * (per_thousand / 50 - 1))
