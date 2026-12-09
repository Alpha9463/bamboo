# Times each operation in ops.typ (best of N cold compiles) and subtracts the
# plugin load time, so the numbers show the operation alone.
# Usage: python3 gen.py 10000 50000 100000 && python3 bench.py [runs]
import os, subprocess, sys, time

here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
runs = int(sys.argv[1]) if len(sys.argv) > 1 else 3
ops = ["load", "load-typst", "filter", "filter-formula", "mutate", "mutate-formula", "mutate-window", "value-counts", "replace", "sort", "group-small", "group-large", "join-lookup", "join-1to1", "join-full", "join-semi", "pivot", "unpivot", "concat", "distinct", "distinct-all", "fill-missing", "drop-missing", "describe", "corr", "ols", "hist", "box-stats"]
sizes = ["10k", "50k", "100k"]

def best(op, size):
    times = []
    for _ in range(runs):
        start = time.perf_counter()
        subprocess.run(
            ["typst", "compile", "--root", root, os.path.join(here, "ops.typ"), os.path.join(here, "out.pdf"),
             "--input", f"op={op}", "--input", f"file=data_{size}.csv"],
            check=True,
        )
        times.append(time.perf_counter() - start)
    return min(times)

print("| op | " + " | ".join(sizes) + " |")
print("|---|" + "---|" * len(sizes))
for op in ops:
    row = []
    for size in sizes:
        t = best(op, size)
        if op == "load":
            base = getattr(best, "base", {})
            base[size] = t
            best.base = base
            row.append(f"{t:.2f}s")
        elif op == "load-typst":
            row.append(f"{t:.2f}s")
        else:
            row.append(f"+{t - best.base[size]:.2f}s")
    print(f"| {op} | " + " | ".join(row) + " |", flush=True)
os.remove(os.path.join(here, "out.pdf"))
