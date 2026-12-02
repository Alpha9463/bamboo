# Generates benchmark CSVs: 10 mixed-type columns, ~2% missing values.
import os, random, sys
random.seed(1)
regions = ["EU", "US", "APAC", "LATAM"]
cities = ["Oslo", "Lima", "Pune", "Kyiv", "Austin", "Perth"]
for n in map(int, sys.argv[1:]):
    # next to this script, where bench.py looks and .gitignore expects
    with open(os.path.join(os.path.dirname(os.path.abspath(__file__)), f"data_{n // 1000}k.csv"), "w") as f:
        f.write("id,region,price,qty,ok,date,score,city,units,note\n")
        for i in range(n):
            na = lambda v: "" if random.random() < 0.02 else v
            f.write(",".join([
                str(i), random.choice(regions), na(f"{random.uniform(1, 500):.2f}"),
                str(random.randint(1, 40)), random.choice(["true", "false"]),
                f"2026-{random.randint(1, 12):02d}-{random.randint(1, 28):02d}",
                na(f"{random.gauss(50, 12):.4f}"), random.choice(cities),
                na(str(random.randint(0, 999))), f"item {random.randint(1, 9999)}",
            ]) + "\n")
