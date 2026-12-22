#!/usr/bin/env python3
"""Project query latency to full scale from benchmarks measured at several sizes.

    python scripts/extrapolation_report.py small.json medium.json laptop.json

Model: for each query, fit  latency = a * rows^k  (least squares on logs) over the
measured dataset sizes, where rows is the table that drives the query's cost. The
projection starts from the largest measurement:  p95 * (target / rows)^k.

Limits: the fit assumes the plan shape and cache hit rate stay as measured. Once
the working set no longer fits in memory, real latency will be higher, so treat
projections as lower bounds. Confirm the worst queries at the target size.
"""

import argparse
import json
import math

TARGET = {"candidates": 10_000_000, "jobs": 1_000_000, "applications": 100_000_000}


def fit_exponent(points):
    """Return (k, r_squared) for y = a * x^k."""
    xs = [math.log(x) for x, _ in points]
    ys = [math.log(y) for _, y in points]
    mean_x, mean_y = sum(xs) / len(xs), sum(ys) / len(ys)
    sxx = sum((x - mean_x) ** 2 for x in xs)
    syy = sum((y - mean_y) ** 2 for y in ys)
    sxy = sum((x - mean_x) * (y - mean_y) for x, y in zip(xs, ys))
    return sxy / sxx, (sxy * sxy / (sxx * syy) if syy else 1.0)


def main():
    parser = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    parser.add_argument("results", nargs="+", help="performance_validation.py outputs")
    parser.add_argument("--budget-ms", type=float, default=500.0,
                        help="p95 budget used to decide which query degrades first")
    parser.add_argument("--output", default="extrapolation_report.json")
    args = parser.parse_args()

    runs = []
    for path in args.results:
        with open(path, encoding="utf-8") as handle:
            runs.append(json.load(handle))
    runs.sort(key=lambda run: run["dataset"]["applications"])
    for driver in TARGET:
        if len({run["dataset"][driver] for run in runs}) < 2:
            parser.error(f"need results from at least two different sizes of {driver}")

    largest = runs[-1]
    report = {}
    for name, last in largest["results"].items():
        driver = last["driver"]
        points = [(run["dataset"][driver], run["results"][name]["p50_ms"]) for run in runs]
        exponent, r_squared = fit_exponent(points)
        growth = max(exponent, 0.0)  # never project a query to get faster
        rows = largest["dataset"][driver]
        factor = (TARGET[driver] / rows) ** growth

        # Multiple of today's data at which p95 crosses the budget.
        if last["p95_ms"] >= args.budget_ms:
            breach = 1.0
        elif growth > 0.01:
            log_breach = math.log(args.budget_ms / last["p95_ms"]) / growth
            breach = math.exp(log_breach) if log_breach < 50 else None
        else:
            breach = None
        report[name] = {
            "driver": driver,
            "measured_p50_ms": [y for _, y in points],
            "exponent": round(exponent, 3),
            "r_squared": round(r_squared, 3),
            "measured_p95_ms": last["p95_ms"],
            "projected_p50_ms": round(last["p50_ms"] * factor, 2),
            "projected_p95_ms": round(last["p95_ms"] * factor, 2),
            "budget_breached_at_growth": round(breach, 2) if breach else None,
        }

    print("Measured sizes (candidates / jobs / applications):")
    for run in runs:
        d = run["dataset"]
        print(f"  {d['candidates']:,} / {d['jobs']:,} / {d['applications']:,}"
              f"  database {d['database_bytes'] / 2**30:.2f} GiB")
    print(f"Target: {TARGET['candidates']:,} / {TARGET['jobs']:,} / {TARGET['applications']:,}\n")
    print("| Query | Driver | Growth k | R² | Measured p95 (ms) | Projected p95 (ms) | Over budget at |")
    print("|---|---|---:|---:|---:|---:|---:|")
    for name, r in report.items():
        breach = r["budget_breached_at_growth"]
        breach = "-" if breach is None else "already" if breach == 1 else f"{breach:,.1f}x"
        print(f"| {name} | {r['driver']} | {r['exponent']:.2f} | {r['r_squared']:.2f} "
              f"| {r['measured_p95_ms']:,.2f} | {r['projected_p95_ms']:,.2f} | {breach} |")

    ranked = sorted(
        (n for n, r in report.items() if r["budget_breached_at_growth"]),
        key=lambda n: (report[n]["budget_breached_at_growth"], -report[n]["projected_p95_ms"]),
    )
    first = ranked[0] if ranked else None
    if first:
        print(f"\nFirst to exceed {args.budget_ms:g} ms p95: {first} "
              f"(growth k={report[first]['exponent']:.2f} in {report[first]['driver']})")
    else:
        print(f"\nNo query is projected to exceed {args.budget_ms:g} ms p95.")

    with open(args.output, "w", encoding="utf-8") as handle:
        json.dump(
            {
                "target": TARGET,
                "budget_ms": args.budget_ms,
                "measured": [run["dataset"] for run in runs],
                "first_to_degrade": first,
                "queries": report,
            },
            handle,
            indent=2,
        )
    print(f"Saved {args.output}")


if __name__ == "__main__":
    main()
