#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  region: ("EU", "EU", "US", "US", "EU"),
  year: (2024, 2025, 2024, 2024, 2024),
  sales: (10, 20, 5, 7, 1),
))
#let p = bb.pivot(t, "region", columns: "year", value: bb.sum("sales"))
#assert.eq(bb.names(p), ("region", "2024", "2025"))
#assert.eq(bb.col(p, "region"), ("EU", "US"))
#assert.eq(bb.col(p, "2024"), (11, 12))
#assert.eq(bb.col(p, "2025"), (20, none)) // no rows for US in 2025
#assert.eq(bb.col(bb.pivot(t, "region", columns: "year", value: bb.sum("sales"), fill: 0), "2025"), (20, 0))
#assert.eq(bb.schema(p).at("2025"), int)
// No index: a single row.
#let all = bb.pivot(t, columns: "region", value: bb.count())
#assert.eq((bb.nrow(all), bb.col(all, "EU"), bb.col(all, "US")), (1, (3,), (2,)))
// As a pipe step; column names come from the values.
#let wide = bb.pipe(t, bb.pivot("year", columns: "region", value: bb.mean("sales")))
#assert.eq(bb.names(wide), ("year", "EU", "US"))
#assert.eq(bb.col(wide, "EU"), (5.5, 20.0))
#assert.eq(bb.col(bb.pivot(bb.from-cols((k: (true, false)), ), columns: "k", value: bb.count()), "true"), (1,))
// Errors.
#assert(catch(() => bb.pivot(t, "region", columns: "year", value: "sales")).contains("bamboo.pivot: value must be an aggregation"))
#assert(catch(() => bb.pivot(t, "region", columns: "region", value: bb.count())).contains("can't be both"))
#assert(catch(() => bb.pivot(bb.from-cols((k: ("a", none))), columns: "k", value: bb.count())).contains("has missing values"))
#assert(catch(() => bb.pivot(bb.from-cols((a: ("x",), k: ("a",))), "a", columns: "k", value: bb.count())).contains("both be named \"a\""))

// Int labels sort numerically; float and date labels; zero rows.
#let nums = bb.from-cols((k: (10, 9, 10), v: (1, 2, 3)))
#assert.eq(bb.names(bb.pivot(nums, columns: "k", value: bb.sum("v"))), ("9", "10"))
#assert.eq(bb.names(bb.pivot(bb.from-cols((k: (1.5, 0.5))), columns: "k", value: bb.count())), ("0.5", "1.5"))
#assert.eq(bb.names(bb.pivot(bb.from-cols((k: (datetime(year: 2025, month: 3, day: 1),))), columns: "k", value: bb.count())), ("2025-03-01",))
#assert.eq(bb.nrow(bb.pivot(bb.head(t, 0), "region", columns: "year", value: bb.sum("sales"))), 0)
// Errors name pivot, and fill must match the values' type.
#assert(catch(() => bb.pivot(t, "region", columns: "year", value: bb.sum("zz"))).contains("bamboo.pivot: no column named \"zz\""))
#assert(catch(() => bb.pivot(t, "region", columns: "year", value: bb.sum("region"))).contains("bamboo.pivot: sum(\"region\") needs a column of type int or float"))
#assert(catch(() => bb.pivot(t, "region", "region", columns: "year", value: bb.count())).contains("listed twice"))
#assert(catch(() => bb.pivot(t, "region", columns: "year", value: bb.sum("sales"), fill: "-")).contains("fill has type str, but the values have type int"))

// Two index columns; a missing index key sorts last.
#let two = bb.from-cols((a: ("x", "x", "y", none), b: (1, 2, 1, 1), k: ("p", "q", "p", "p"), v: (1, 2, 3, 4)))
#let pt = bb.pivot(two, "a", "b", columns: "k", value: bb.sum("v"))
#assert.eq(bb.col(pt, "a"), ("x", "x", "y", none))
#assert.eq(bb.col(pt, "b"), (1, 2, 1, 1))
#assert.eq((bb.col(pt, "p"), bb.col(pt, "q")), ((1, none, 3, 4), (none, 2, none, none)))
// An int fill on float values gives a float column.
#assert.eq(bb.schema(bb.pivot(bb.from-cols((k: ("a", "b"), g: (1, 2), v: (1.5, 2.5))), "g", columns: "k", value: bb.sum("v"), fill: 0)).a, float)
// A linebreak in a content label is one space.
#import "/src/frame.typ": label-of
#assert.eq(label-of([a \ b]), "a b")
// Errors name pivot, and an input column called "value" doesn't clash.
#assert(catch(() => bb.pivot(bb.from-cols((k: ("a", "b"), x: (1, 2))), columns: "k", value: bb.agg("x", vs => if vs.first() == 1 { 1 } else { "two" }))).contains("bamboo.pivot: column \"value\" mixes int and str"))
#assert.eq(bb.names(bb.pivot(bb.from-cols((value: ("a", "b"), x: (1, 2))), columns: "value", value: bb.sum("x"))), ("a", "b"))
#assert(catch(() => bb.pivot(bb.from-cols((k: ("a",), x: ("s",))), columns: "k", value: bb.sum("x"))).contains("bamboo.pivot: sum(\"x\") needs a column of type int or float"))

// totals: a Total column and row, each the aggregation over the matching original rows
#let sl = bb.from-cols((
  region: ("N", "N", "S", "S", "N"),
  year: (2024, 2025, 2024, 2024, 2025),
  units: (10, 20, 30, 40, 50),
))
#let pt = bb.pivot(sl, "region", columns: "year", value: bb.sum("units"), fill: 0, totals: true)
#assert.eq(bb.names(pt), ("region", "2024", "2025", "Total"))
#assert.eq(bb.col(pt, "region"), ("N", "S", "Total"))
#assert.eq(bb.col(pt, "2024"), (10, 70, 80))
#assert.eq(bb.col(pt, "2025"), (70, 0, 70))
#assert.eq(bb.col(pt, "Total"), (80, 70, 150))
// a mean's total is the mean of all the rows, not of the cells
#let pm = bb.pivot(sl, "region", columns: "year", value: bb.mean("units"), totals: true)
#assert.eq(bb.col(pm, "Total"), (80 / 3, 35.0, 30.0))
#assert.eq(bb.col(pm, "2025"), (35.0, none, 35.0))
// no index: just the Total column
#assert.eq(bb.col(bb.pivot(sl, columns: "year", value: bb.count(), totals: true), "Total"), (5,))
// two index columns: the second is missing on the totals row
#let p2 = bb.pivot(bb.mutate(sl, k: "units > 15"), "region", "k", columns: "year", value: bb.count(), fill: 0, totals: true)
#assert.eq(bb.col(p2, "k").last(), none)
#assert.eq(bb.col(p2, "Total").last(), 5)
// levels keep the Total row last when sorting
#let pl = bb.pivot(bb.levels(sl, region: ("S", "N")), "region", columns: "year", value: bb.sum("units"), totals: true)
#assert.eq(bb.col(pl, "region"), ("S", "N", "Total"))
#assert.eq(bb.col(bb.sort(pl, "region"), "region"), ("S", "N", "Total"))
#assert(catch(() => bb.pivot(sl, "year", columns: "region", value: bb.count(), totals: true)).contains("must hold text"))
#assert(catch(() => bb.pivot(bb.from-cols((r: ("Total",), c: (1,))), "r", columns: "c", value: bb.count(), totals: true)).contains("already has a value or level \"Total\""))
#assert(catch(() => bb.pivot(bb.from-cols((r: ("a",), c: ("Total",))), "r", columns: "c", value: bb.count(), totals: true)).contains("named \"Total\" twice"))
#assert(catch(() => bb.pivot(sl, "region", columns: "year", value: bb.count(), totals: 1)).contains("totals must be true or false"))
#assert.eq(bb.nrow(bb.pivot(bb.head(sl, 0), "region", columns: "year", value: bb.count(), totals: true)), 0)

// normalize: shares of everything, of each row or of each column
#let pa = bb.pivot(sl, "region", columns: "year", value: bb.sum("units"), fill: 0, normalize: "all")
#assert.eq(bb.col(pa, "2024"), (10 / 150, 70 / 150))
#let pr = bb.pivot(sl, "region", columns: "year", value: bb.sum("units"), fill: 0, totals: true, normalize: "rows")
#assert.eq(bb.col(pr, "2024"), (0.125, 1.0, 80 / 150))
#assert.eq(bb.col(pr, "Total"), (1.0, 1.0, 1.0))
#let pc = bb.pivot(sl, "region", columns: "year", value: bb.sum("units"), totals: true, normalize: "columns")
#assert.eq(bb.col(pc, "2025"), (1.0, none, 1.0))
#assert.eq(bb.col(pc, "Total"), (80 / 150, 70 / 150, 1.0))
#assert.eq(bb.schema(pc).at("2024"), float)
#assert.eq(bb.col(bb.pivot(bb.from-cols((r: ("a",), c: (1,), v: (0,))), "r", columns: "c", value: bb.sum("v"), normalize: "all"), "1"), (none,)) // 0 / 0
#assert(catch(() => bb.pivot(sl, "region", columns: "year", value: bb.first("region"), normalize: "all")).contains("normalize needs number values"))
#assert(catch(() => bb.pivot(sl, "region", columns: "year", value: bb.count(), normalize: "index")).contains("normalize must be"))
// review fixes
#assert.eq(bb.nrow(bb.pivot(bb.head(sl, 0), "region", columns: "year", value: bb.sum("units"), normalize: "all")), 0)
#assert(catch(() => bb.pivot(bb.levels(sl, region: ("S", "N", "Total")), "region", columns: "year", value: bb.count(), totals: true)).contains("value or level \"Total\""))
