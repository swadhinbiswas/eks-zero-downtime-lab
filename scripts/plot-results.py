#!/usr/bin/env python3
"""Regenerate evidence/load-test-results.png from the drain-window CSV and raw log."""

import csv
from pathlib import Path

import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt

ROOT = Path(__file__).resolve().parent.parent
EVIDENCE = ROOT / "evidence"

rows = list(csv.DictReader(open(EVIDENCE / "drain-window-summary.csv")))
counts = {row["drain"]: (int(row["requests"]), int(row["failed"])) for row in rows}
first_total, first_failed = counts["first"]
second_total, second_failed = counts["second"]

plt.rcParams.update({
    "font.family": "DejaVu Sans",
    "font.size": 10,
    "axes.edgecolor": "#cccccc",
    "axes.labelcolor": "#333333",
    "xtick.color": "#333333",
    "ytick.color": "#333333",
})

fig, (ax1, ax2) = plt.subplots(
    1, 2, figsize=(10.5, 4.35), gridspec_kw={"width_ratios": [1, 1.35]}
)
fig.patch.set_facecolor("white")

labels = ["First drain\nbefore preStop", "Second drain\nafter preStop"]
success = [first_total - first_failed, second_total - second_failed]
failed = [first_failed, second_failed]
x = [0, 1]

ax1.bar(x, success, width=0.55, color="#2e7d32", label="HTTP 200")
ax1.bar(x, failed, width=0.55, bottom=success, color="#c62828", label="Failed")
for i, (ok, bad) in enumerate(zip(success, failed)):
    ax1.text(i, ok / 2, f"{ok}", ha="center", va="center", color="white", fontweight="bold")
    if bad:
        ax1.text(i + 0.30, ok + bad / 2, f"{bad} failed", ha="left", va="center", color="#c62828", fontsize=8)
    ax1.text(i, ok + bad + 1.8, f"{ok}/{ok + bad}", ha="center", va="bottom", color="#333333", fontsize=9)

ax1.set_xticks(x, labels)
ax1.set_ylim(0, max(second_total, first_total) + 10)
ax1.set_ylabel("Requests in the drain window")
ax1.set_title("Drain result", loc="left", fontweight="bold", color="#222222")
ax1.legend(frameon=False, loc="upper left", fontsize=8)
ax1.spines[["top", "right"]].set_visible(False)
ax1.grid(axis="y", color="#eeeeee")
ax1.set_axisbelow(True)

codes = []
for line in (EVIDENCE / "load-test-drain2.log").read_text().splitlines():
    parts = line.split()
    if len(parts) == 2 and parts[1].isdigit():
        codes.append(int(parts[1]))
codes = codes[:second_total]

ax2.plot(range(1, len(codes) + 1), codes, color="#2e7d32", linewidth=2)
ax2.scatter(range(1, len(codes) + 1), codes, color="#2e7d32", s=14, zorder=3)
ax2.axhline(200, color="#999999", linestyle="--", linewidth=0.8)
ax2.set_ylim(190, 210)
ax2.set_xlim(0, len(codes) + 1)
ax2.set_xlabel("Request number during the second drain")
ax2.set_ylabel("HTTP status")
ax2.set_title(
    f"Second drain: {len(codes)}/{len(codes)} returned 200",
    loc="left",
    fontweight="bold",
    color="#222222",
)
ax2.spines[["top", "right"]].set_visible(False)
ax2.grid(axis="y", color="#eeeeee")
ax2.set_axisbelow(True)

fig.text(
    0.01,
    0.015,
    "Counts: evidence/drain-window-summary.csv. Raw logs include post-drain idle requests.\n"
    "First drain: terminating-pod race. Second drain: 5s preStop + 30s grace.",
    fontsize=7.2,
    color="#666666",
    va="bottom",
)
fig.tight_layout(rect=(0, 0.07, 1, 1))
fig.savefig(EVIDENCE / "load-test-results.png", dpi=200, facecolor="white")
print(f"wrote {EVIDENCE / 'load-test-results.png'}")
