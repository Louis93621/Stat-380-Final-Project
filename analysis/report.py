"""Assemble the offline research note from aggregate results only."""

import argparse
import csv
import json
from pathlib import Path
from urllib.parse import quote_from_bytes

ROOT = Path(__file__).resolve().parents[1]
ASSETS = ROOT / "report"
# Publish only these aggregate fields, even if other columns appear upstream.
FIELDS = {
    "summary_scores": "model auc average_precision brier log_loss cal_slope observed predicted",
    "validation": "model months auc",
    "paired": "reference candidate auc_gain auc_lo auc_hi",
    "primary_bootstrap": "lower upper draws",
    "sensitivity": "cohort n gain",
    "curves": "model cutoff tp fp tn fn precision recall",
    "reliability": "model lower upper n events predicted observed lo hi",
    "subgroups": "dimension group n tpr fpr tpr_lo tpr_hi fpr_lo fpr_hi",
}
TABLES = {
    "summary_scores": 5, "validation": 8, "paired": 4, "primary_bootstrap": 1,
    "sensitivity": 2, "curves": 505, "reliability": 50, "subgroups": 6,
}
LABELS = {"model", "reference", "candidate", "dimension", "group", "cohort"}


def value(key, text):
    if key in LABELS:
        return text
    if text == "NA":
        return None
    return int(text) if text.isdigit() else float(text)


def load_results(folder):
    tables = {}
    for name, size in TABLES.items():
        with (folder / f"{name}.csv").open(encoding="utf-8", newline="") as source:
            rows = csv.DictReader(source)
            fields = FIELDS[name].split()
            tables[name] = [{k: value(k, row[k]) for k in fields} for row in rows]
        if len(tables[name]) != size:
            raise ValueError(f"Expected {size} aggregate rows for {name}")
    models = {"prevalence", "recent", "snapshot", "history", "extended"}
    if {r["model"] for r in tables["summary_scores"]} != models:
        raise ValueError("Unexpected set of model estimates")
    if [r["months"] for r in tables["validation"]] != [0, 1, 2, 3, 4, 5, 6, 6]:
        raise ValueError("Missing or unsorted history windows")
    for summary in tables["summary_scores"]:
        name = summary["model"]
        points = [r for r in tables["curves"] if r["model"] == name]
        bands = [r for r in tables["reliability"] if r["model"] == name]
        if [r["cutoff"] for r in points] != [i / 100 for i in range(101)]:
            raise ValueError(f"Missing or unsorted thresholds for {name}")
        if (len(bands) != 10 or sum(r["n"] for r in bands) != 6000
                or sum(r["events"] for r in bands) != 1327
                or any(r["tp"] + r["fn"] != 1327 or r["fp"] + r["tn"] != 4673 for r in points)):
            raise ValueError(f"Holdout counts disagree for {name}")
    return tables


def build(folder):
    def read(path):
        return (ASSETS / path).read_text(encoding="utf-8").strip()

    css = read("style.css")
    for name in ("bodoni-moda", "bodoni-moda-italic", "newsreader", "ibm-plex-sans"):
        raw = (ASSETS / "fonts" / f"{name}.woff2").read_bytes()
        css = css.replace(f"@{name}@", quote_from_bytes(raw, safe=""))
    licenses = "\n".join(read(f"fonts/{name}-OFL.txt") for name in ("bodoni-moda", "newsreader", "ibm-plex-sans"))
    data = json.dumps(load_results(folder), allow_nan=False, separators=(",", ":"))
    return (read("index.html").replace("@style@", f"/*\n{licenses}\n*/\n{css}")
            .replace("@script@", read("study.js"))
            .replace("@data@", data.replace("<", r"\u003c")) + "\n")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--results", type=Path, default=ROOT / "results")
    parser.add_argument("--output", type=Path, default=ROOT / "docs/credit-study.html")
    args = parser.parse_args()
    page = build(args.results)
    args.output.parent.mkdir(exist_ok=True, parents=True)
    args.output.write_text(page, encoding="utf-8", newline="\n")
