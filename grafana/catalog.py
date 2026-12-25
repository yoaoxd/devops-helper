"""One incident, nine decisions. All observations are fictional.

Stat tuples contain title, value, unit, color and precision. Series values are
ordered oldest to newest. All percentages use the 0–100 scale.
"""
ROLES = {
    "cto": {
        "title": "CTO · Release readiness",
        "decision": "Pause the rollout while both burn windows exceed 14.4×. Compare the stable and candidate revisions.",
        "window": "1h",
        "stats": [
            ("Attainment · 30d", 99.92, "percent", "green", 2),
            ("Budget left · 30d", 20, "percent", "orange", 0),
            ("Burn rate · 1h", 18, "suffix:×", "red", 1),
            ("Bad outcomes · 30d", 800, "short", "blue", 0),
        ],
        "trend": ("Error budget burn · 99.9% SLO", "suffix:×", {
            "5 min": [0.5, 0.8, 7, 20, 31, 28, 16, 24, 18, 23, 15, 20, 18],
            "1 hour": [0.8, 1.1, 1.4, 3.2, 5.8, 8, 9.2, 11, 12.4, 14.2, 15.3, 16.8, 18],
        }),
        "bars": ("Budget remaining by journey", "percent", {"Prediction": 20, "Upload": 63, "Export": 85}, 100),
        "table": ("Release review", ["Journey", "Objective", "Owner", "Next action"], [
            ["Prediction", "99.90%", "Model serving", "Pause canary"],
            ["Upload", "99.90%", "Platform", "Watch latency"],
            ["Export", "99.50%", "Data", "Continue"],
        ]),
    },
    "devops": {
        "title": "DevOps · Canary diagnosis",
        "decision": "Inspect the candidate and confirm traffic moves back to stable. Check the residual stable failures too.",
        "window": "1h",
        "stats": [
            ("Eligible operations · 1h", 10000, "locale", "blue", 0),
            ("Bad outcomes · 1h", 180, "short", "red", 0),
            ("Candidate failure rate", 30, "percent", "orange", 1),
            ("Stable failure rate", 0.316, "percent", "green", 2),
        ],
        "trend": ("p95 latency by revision · 5m", "ms", {
            "Stable": [182, 175, 187, 180, 212, 199, 236, 209, 249, 205, 212, 196, 204],
            "Candidate": [None, 240, 920, 1220, 1840, 1560, 1270, 1820, 1450, 1680, 1400, 1620, 1710],
        }),
        "bars": ("Failed operations by region · 1h", "short", {"us-east": 107, "eu-west": 49, "us-west": 24}, 120),
        "table": ("Route split · last hour", ["Revision", "Traffic", "Operations", "Failed"], [
            ["Stable", "95%", "9,500", "30"], ["Candidate", "5%", "500", "150"],
        ]),
    },
    "cfo": {
        "title": "CFO · Serving economics",
        "decision": "Reconcile closed periods. Separate growth in successful predictions from changes in cost per success.",
        "window": "180d",
        "stats": [
            ("Serving cost · last close", 6000, "currencyUSD", "blue", 0),
            ("Per 1K successes", 60, "currencyUSD", "orange", 2),
            ("Unit cost change · MoM", 20, "percent", "red", 0),
            ("Attempts per success", 1.2, "suffix:×", "purple", 2),
        ],
        "trend": ("Closed months · spend vs budget", "currencyUSD", {
            "Serving cost": [3200, 3700, 3450, 3800, 4000, 6000],
            "Budget": [4000, 4000, 4200, 4500, 4500, 5000],
        }),
        "bars": ("Last close · serving cost allocation", "currencyUSD", {"GPU": 3500, "Platform": 1300, "Network": 800, "Storage": 400}, 4000),
        "table": ("Month-over-month bridge · USD", ["Period", "Successes", "Spend", "Cost per 1K"], [
            ["Previous close", "80,000", "$4,000", "$50.00"], ["Latest close", "100,000", "$6,000", "$60.00"],
            ["Change", "+25%", "+50%", "+20%"],
        ]),
    },
    "product": {
        "title": "Product · Task completion",
        "decision": "Compare like-for-like cohorts and check sample size before attributing a drop in completion to the release.",
        "window": "14d",
        "stats": [
            ("Eligible sessions", 12500, "locale", "blue", 0),
            ("Useful results", 9200, "locale", "green", 0),
            ("Tasks completed", 7750, "locale", "purple", 0),
            ("Session conversion", 62, "percent", "orange", 1),
        ],
        "trend": ("Task completion by cohort", "percent", {
            "Stable": [66, 68, 67, 69, 65, 63, 64, 66, 64, 65, 62, 63, 63],
            "Candidate": [65, 66, 61, 60, 62, 59, 54, 52, 54, 49, 47, 41, 43],
        }),
        "bars": ("Funnel · unique sessions", "locale", {"Eligible": 12500, "Requested": 10000, "Useful": 9200, "Completed": 7750}, 12500),
        "table": ("Latest cohort snapshot", ["Cohort", "Sessions", "Completed", "Conversion"], [
            ["Stable", "11,875", "7,481", "63.00%"], ["Candidate", "625", "269", "43.04%"],
        ]),
    },
    "support": {
        "title": "Support · Incident response",
        "decision": "Report distinct accounts and verified workarounds. Keep individual case details inside the support system.",
        "window": "1h",
        "stats": [
            ("Affected accounts", 74, "short", "orange", 0),
            ("Open cases", 28, "short", "blue", 0),
            ("Oldest open case", 42, "m", "red", 0),
            ("Repeat contacts", 12, "percent", "purple", 1),
        ],
        "trend": ("Case flow · five-minute buckets", "short", {
            "Opened": [1, 2, 4, 7, 11, 9, 7, 6, 4, 3, 2, 3, 2],
            "Resolved": [1, 1, 1, 2, 2, 4, 5, 5, 3, 4, 3, 3, 4],
        }),
        "bars": ("Open cases by issue", "short", {"Overdue": 16, "Slow result": 7, "Duplicate": 3, "Other": 2}, 20),
        "table": ("Incident desk · times in UTC", ["Feature", "Region", "Guidance", "Next update"], [
            ["Prediction", "us-east", "Check existing result", "11:15 UTC"],
            ["Prediction", "eu-west", "Keep request ID", "11:15 UTC"],
            ["Export", "All", "Operating normally", "As needed"],
        ]),
    },
    "security": {
        "title": "Security · Identity and audit",
        "decision": "Verify identity changes and audit ingestion with the security team. Inspect raw events only in the restricted workspace.",
        "window": "1h",
        "stats": [
            ("Access denied · 1h", 86, "short", "orange", 0),
            ("Privileged grants", 2, "short", "purple", 0),
            ("Audit delay", 38, "s", "blue", 0),
            ("Shortest certificate TTL", 9, "suffix:days", "red", 0),
        ],
        "trend": ("Denied access by service · 5m", "short", {
            "Gateway": [0, 2, 3, 5, 13, 11, 7, 8, 5, 4, 3, 3, 2],
            "Console": [0, 1, 1, 1, 2, 4, 3, 2, 2, 1, 1, 1, 1],
        }),
        "bars": ("Denials by reason", "short", {"Expired": 48, "Scope": 21, "Policy": 12, "Other": 5}, 50),
        "table": ("Control review · aggregate evidence", ["Control", "Scope", "Status", "Owner"], [
            ["Certificate TTL", "Gateway", "Renewal due", "Platform"],
            ["Role grants", "Console", "Verify approval", "Identity"],
            ["Audit delivery", "All regions", "Current", "Security"],
        ]),
    },
    "mlops": {
        "title": "MLOps · Model quality",
        "decision": "Check label coverage and latency together. Wait for representative labels before judging model quality.",
        "window": "1h",
        "stats": [
            ("Candidate p95", 1710, "ms", "red", 2),
            ("Warm replicas", 6, "short", "green", 0),
            ("GPU memory in use", 87, "percent", "orange", 0),
            ("Candidate labels", 12, "percent", "purple", 0),
        ],
        "trend": ("Inference queue age · p95", "ms", {
            "Stable": [21, 34, 24, 38, 40, 66, 49, 38, 37, 32, 51, 48, 40],
            "Candidate": [None, 45, 270, 615, 910, 802, 584, 840, 790, 968, 651, 810, 927],
        }),
        "bars": ("Verified label coverage", "percent", {"Stable": 92, "Candidate": 12}, 100),
        "table": ("Model review · verified labels only", ["Revision", "Labels", "Recall", "Decision"], [
            ["Stable · v41", "8,740 / 9,500", "94.1%", "Baseline"],
            ["Candidate · v42", "60 / 500", "Pending", "Hold promotion"],
        ]),
    },
    "engineering": {
        "title": "Engineering · Delivery flow",
        "decision": "Find the largest queue and assign a team to clear it. Use team aggregates for process improvements.",
        "window": "14d",
        "stats": [
            ("Deployments · 14d", 48, "short", "blue", 0),
            ("Median lead time", 18, "suffix:h", "orange", 1),
            ("Rollbacks", 3, "short", "red", 0),
            ("Blocked reviews", 7, "short", "purple", 0),
        ],
        "trend": ("Lead time from commit to deployment", "h", {
            "Median": [11, 12, 9, 13, 10, 12, 14, 13, 15, 19, 16, 17, 18],
            "p90": [26, 31, 22, 33, 28, 25, 34, 30, 38, 46, 42, 39, 43],
        }),
        "bars": ("Blocked reviews by team", "short", {"Platform": 4, "Serving": 2, "Data": 1}, 5),
        "table": ("Delivery follow-up", ["Team", "Oldest item", "Bottleneck", "Next action"], [
            ["Platform", "6 days", "Review", "Rotate reviewer"],
            ["Serving", "4 days", "GPU tests", "Reserve capacity"],
            ["Data", "2 days", "Schema", "Pair on migration"],
        ]),
    },
    "sales": {
        "title": "Sales operations · Adoption and SLA",
        "decision": "Review availability against each contract window and its exclusions before determining eligibility for credits.",
        "window": "30d",
        "stats": [
            ("Active accounts", 384, "locale", "blue", 0),
            ("Feature adoption", 64, "percent", "green", 1),
            ("Renewals · next 30d", 26, "short", "purple", 0),
            ("Contracts to review", 3, "short", "orange", 0),
        ],
        "trend": ("Feature adoption by plan", "percent", {
            "Enterprise": [72, 73, 76, 75, 78, 79, 79, 81, 80, 83, 82, 84, 84],
            "Growth": [57, 60, 56, 59, 64, 63, 67, 65, 64, 67, 69, 66, 68],
        }),
        "bars": ("Active accounts by plan", "short", {"Starter": 160, "Growth": 140, "Enterprise": 84}, 180),
        "table": ("Contract review · latest closed month", ["Plan", "Availability", "Target", "Review"], [
            ["Enterprise", "99.94%", "99.95%", "3 contracts"],
            ["Growth", "99.93%", "99.90%", "Within target"],
            ["Starter", "99.90%", "Best effort", "Internal only"],
        ]),
    },
}
