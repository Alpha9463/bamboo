#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  name: ("a", "b", "c", "d", "e"),
  score: (3, none, 1, 3, 2),
  w: (1.0, 2.0, 3.0, 4.0, 5.0),
))

// Each verb works directly and as a pipe step.
#assert.eq(bb.select(t, "w", "name"), bb.pipe(t, bb.select("w", "name")))
#assert.eq(bb.names(bb.select(t, "w", "name")), ("w", "name"))
#assert.eq(bb.names(bb.drop(t, "w")), ("name", "score"))
#assert.eq(bb.names(bb.rename(t, label: "name")), ("label", "score", "w"))
#assert.eq(bb.schema(bb.rename(t, label: "name")).label, str)

#let big = bb.filter(t, r => r.w > 2.5)
#assert.eq(bb.col(big, "name"), ("c", "d", "e"))
#assert.eq(bb.pipe(t, bb.filter(r => r.w > 2.5)), big)
#assert.eq(bb.nrow(bb.filter(t, r => false)), 0)
#assert.eq(bb.schema(bb.filter(t, r => false)), bb.schema(t)) // types survive empty results

#let m = bb.mutate(t, double: r => r.w * 2, name: r => upper(r.name), flag: (true, false, true, false, true))
#assert.eq(bb.names(m), ("name", "score", "w", "double", "flag"))
#assert.eq(bb.col(m, "name").first(), "A")
#assert.eq(bb.schema(m).double, float)
#assert.eq(bb.schema(m).flag, bool)

// Sort: missing values last in both directions; ties keep their order.
#assert.eq(bb.col(bb.sort(t, "score"), "name"), ("c", "e", "a", "d", "b"))
#assert.eq(bb.col(bb.sort(t, "score", desc: true), "name"), ("a", "d", "e", "c", "b"))
#assert.eq(bb.col(bb.sort(t, "score", "w", desc: true), "name"), ("d", "a", "e", "c", "b"))
#assert.eq(bb.col(bb.pipe(t, bb.sort("name", desc: true)), "name"), ("e", "d", "c", "b", "a"))

#assert.eq(bb.col(bb.head(t, 2), "name"), ("a", "b"))
#assert.eq(bb.nrow(bb.head(t)), 5)
#assert.eq(bb.col(bb.tail(t, 2), "name"), ("d", "e"))
#assert.eq(bb.nrow(bb.tail(t, 9)), 5)
#assert.eq(bb.pipe(t, bb.head(2)), bb.head(t, 2))

// A realistic chain.
#let out = bb.pipe(t,
  bb.filter(r => r.score != none),
  bb.mutate(total: r => r.score * r.w),
  bb.sort("total", desc: true),
  bb.select("name", "total"),
  bb.head(2),
)
#assert.eq(bb.rows(out), ((name: "d", total: 12.0), (name: "e", total: 10.0)))

// Errors.
#assert.eq(catch(() => bb.filter((x: 1), r => true)), "panicked with: bamboo.filter: expected frame, found dictionary")
#assert(catch(() => bb.pipe(t, bb.select("nope"))).contains("bamboo.select: no column named \"nope\""))
#assert(catch(() => bb.pipe(t, 5)).contains("step 1 is int"))
#assert(catch(() => bb.pipe(t, x => 1)).contains("step 1 returned int"))
#assert(catch(() => bb.filter(t, r => r.w)).contains("must return true or false"))
#assert(catch(() => bb.mutate(t, z: (1, 2))).contains("array of 5 values"))
#assert(catch(() => bb.rename(t, score: "name")).contains("renaming \"name\" to \"score\" would give two columns named \"score\"; drop or rename \"score\" first"))
#assert(catch(() => bb.select(t, "w", "w")).contains("listed twice"))
#assert(catch(() => bb.sort(t)).contains("at least one column"))
#assert(catch(() => bb.sort(t, "w", reverse: true)).contains("unexpected argument \"reverse\""))
#assert(catch(() => bb.head(t, -1)).contains("non-negative"))
#assert(catch(() => bb.sort(bb.from-cols((c: ([a], [b]))), "c")).contains("can't be sorted"))

// mutate keeps the types of columns it doesn't touch, even with no rows left.
#let typed = bb.from-cols((k: ("a", "b"), i: (1, 2)))
#let gone = bb.pipe(typed, bb.filter(r => false), bb.mutate(j: r => 1))
#assert.eq(bb.schema(gone), (k: str, i: int, j: str))
#assert.eq(bb.schema(bb.mutate(bb.read-csv(bytes("a,b\n,1\n"), schema: (a: int)), c: r => 1)).a, int)
#assert.eq(bb.schema(bb.mutate(typed, i: r => r.i * 1.5)).i, float) // a replaced column is typed again
// Sorting datetimes and bools.
#let mixed = bb.from-cols((d: (datetime(year: 2024, month: 3, day: 1), none, datetime(year: 2023, month: 1, day: 1)), b: (true, false, none)))
#assert.eq(bb.col(bb.sort(mixed, "d"), "d").map(v => if v == none { none } else { v.year() }), (2023, 2024, none))
#assert.eq(bb.col(bb.sort(mixed, "b", desc: true), "b"), (true, false, none))
// Argument mistakes.
#assert(catch(() => bb.rename(typed, x: "k", y: "k")).contains("bamboo.rename: column \"k\" is renamed twice"))
#assert(catch(() => bb.head(typed, 2, 3)).contains("bamboo.head: expected at most one row count"))
#assert(catch(() => bb.select((1, 2), "a")).contains("bamboo.select: expected a frame (or, for a pipe step, a column name or function), found array"))
#assert(catch(() => bb.head(2.5)).contains("bamboo.head: expected a frame (or, for a pipe step, a row count), found float"))
// Step forms of rename, drop and tail match their direct forms.
#assert.eq(bb.pipe(typed, bb.rename(key: "k")), bb.rename(typed, key: "k"))
#assert.eq(bb.pipe(typed, bb.drop("k")), bb.drop(typed, "k"))
#assert.eq(bb.pipe(typed, bb.tail(1)), bb.tail(typed, 1))
// Descending ties keep their order in a column without missing values.
#assert.eq(bb.col(bb.sort(bb.from-cols((k: (1, 2, 1), i: (0, 1, 2))), "k", desc: true), "i"), (1, 0, 2))
// Mixed directions: one per key; missing values last, ties stable, 0.0 equals -0.0.
#let mx = bb.from-cols((
  g: ("b", "a", "b", "a", "a", none),
  v: (1.0, 2.0, 3.0, none, -0.0, 5.0),
  i: (0, 1, 2, 3, 4, 5),
))
#assert.eq(bb.col(bb.sort(mx, "g", "v", desc: (false, true)), "i"), (1, 4, 3, 2, 0, 5))
#assert.eq(bb.col(bb.sort(mx, "g", "v", desc: (true, false)), "i"), (0, 2, 4, 1, 3, 5))
#assert.eq(bb.col(bb.sort(bb.from-cols((a: (1, 1, 1), v: (0.0, -0.0, 0.0), i: (0, 1, 2))), "a", "v", desc: (false, true)), "i"), (0, 1, 2))
#assert.eq(bb.sort(mx, "g", "v", desc: (true, true)), bb.sort(mx, "g", "v", desc: true))
#assert.eq(bb.col(bb.pipe(mx, bb.sort("g", "i", desc: (false, true))), "i"), (4, 3, 1, 2, 0, 5))
#assert(catch(() => bb.sort(mx, "g", "v", desc: (true,))).contains("bamboo.sort: desc must be true, false or one of them per key"))
#assert(catch(() => bb.sort(mx, "g", desc: "yes")).contains("desc must be"))

// head and tail per group, keeping row order
#let hg = bb.from-cols((g: ("a", "b", "a", "a", "b", none), x: (1, 2, 3, 4, 5, 6)))
#assert.eq(bb.col(bb.head(hg, 2, by: "g"), "x"), (1, 2, 3, 5, 6))
#assert.eq(bb.col(bb.tail(hg, 1, by: "g"), "x"), (4, 5, 6))
#assert.eq(bb.col(bb.head(hg, 0, by: "g"), "x"), ())
#assert.eq(bb.col(bb.head(hg, 9, by: ("g", "x")), "x"), (1, 2, 3, 4, 5, 6))
#assert.eq(bb.col(bb.head(hg, 2, by: ()), "x"), (1, 2))
#assert.eq(bb.pipe(hg, bb.sort("x", desc: true), bb.head(1, by: "g")), bb.head(bb.sort(hg, "x", desc: true), 1, by: "g"))
#assert.eq(bb.col(bb.pipe(hg, bb.sort("x", desc: true), bb.head(1, by: "g")), "x"), (6, 5, 4))
#assert(catch(() => bb.head(hg, 2, by: "nope")).contains("no column named \"nope\""))
#assert(catch(() => bb.tail(hg, 2, by: 3)).contains("by must name"))

// select and drop by type and name
#let wide = bb.from-cols((id: ("a",), q1: (1,), q2: (2.5,), note: ("x",), q10: (3,)))
#assert.eq(bb.names(bb.select(wide, types: (int, float))), ("q1", "q2", "q10"))
#assert.eq(bb.names(bb.select(wide, "id", types: int)), ("id", "q1", "q10"))
#assert.eq(bb.names(bb.select(wide, matches: regex("^q[0-9]$"))), ("q1", "q2"))
#assert.eq(bb.names(bb.select(wide, matches: "q1")), ("q1", "q10"))
#assert.eq(bb.names(bb.select(wide, types: int, matches: "1")), ("q1", "q10"))
#assert.eq(bb.names(bb.drop(wide, types: str)), ("q1", "q2", "q10"))
#assert.eq(bb.names(bb.pipe(wide, bb.select("id", matches: "note"))), ("id", "note"))
#assert(catch(() => bb.select(wide, types: "int")).contains("types must be a type"))
#assert(catch(() => bb.select(wide, matches: 1)).contains("matches must be text or a regex"))

// distinct keeping the last row
#let dk = bb.from-cols((k: (1, 2, 1, 2, 3), v: ("a", "b", "c", "d", "e")))
#assert.eq(bb.col(bb.distinct(dk, "k", keep: "last"), "v"), ("c", "d", "e"))
#assert.eq(bb.col(bb.distinct(dk, "k"), "v"), ("a", "b", "e"))
#assert.eq(bb.col(bb.distinct(dk, keep: "last"), "v"), ("a", "b", "c", "d", "e"))
#assert(catch(() => bb.distinct(dk, keep: "none")).contains("keep must be"))

// value-counts as shares
#let vc = bb.value-counts(dk, "k", normalize: true)
#assert.eq(bb.names(vc), ("k", "share"))
#assert.eq(bb.col(vc, "share"), (0.4, 0.4, 0.2))
#assert.eq(bb.schema(bb.value-counts(bb.head(dk, 0), "k", normalize: true)).share, float)
#assert(catch(() => bb.value-counts(bb.rename(dk, share: "v"), "share", normalize: true)).contains("named \"share\""))

// split: (key, frame) pairs in group-by order
#let sp = bb.split(bb.from-cols((g: ("b", "a", none, "b"), h: (1, 1, 1, 2), x: (1, 2, 3, 4))), "g")
#assert.eq(sp.map(((k, f)) => (k, bb.col(f, "x"))), (("a", (2,)), ("b", (1, 4)), (none, (3,))))
#let sp2 = bb.split(bb.from-cols((g: ("b", "a", "b"), h: (2, 1, 1))), "g", "h")
#assert.eq(sp2.map(((k, f)) => k), (("a", 1), ("b", 1), ("b", 2)))
#let sl = bb.split(bb.levels(bb.from-cols((g: ("lo", "hi", "lo"))), g: ("lo", "hi")), "g")
#assert.eq(sl.map(((k, f)) => k), ("lo", "hi"))
#assert.eq(bb.levels(sl.first().last()), (g: ("lo", "hi")))
#assert.eq(bb.split(bb.head(dk, 0), "k"), ())
#assert(catch(() => bb.split(dk)).contains("name at least one column"))
#assert.eq(bb.names(bb.value-counts(bb.from-cols((count: (1, 1))), "count", normalize: true)), ("count", "share"))
#assert(catch(() => bb.value-counts(bb.from-cols((count: (1, 1))), "count")).contains("named \"count\""))
#assert.eq(bb.split(bb.from-cols(("rows of": (1, 1))), "rows of").len(), 1)
// common slips get messages that say what to write instead
#let sl = bb.from-cols((region: ("N", "S", "N"), price: (1.5, 2.0, none), qty: (2, 3, 4)))
#assert(catch(() => bb.mutate(sl, s: bb.sum)).contains("bamboo.sum: got a row of values instead of a column name; call it with its column: bamboo.sum(\"x\"), not bamboo.sum"))
#assert(catch(() => bb.mutate(sl, s: bb.cumsum)).contains("bamboo.cumsum: got a row of values"))
#assert(catch(() => bb.mutate(sl, s: bb.count)).contains("bamboo.count: got a row of values"))
#assert(catch(() => bb.lag(sl, "qty")).contains("bamboo.lag: takes a column name, not a frame"))
#assert(catch(() => bb.sum(sl, "price")).contains("bamboo.sum: takes a column name, not a frame"))
#assert(catch(() => bb.row-sum(sl, "price")).contains("takes a column name, not a frame"))
#assert(catch(() => bb.group-by(sl, "region", n: bb.count)).contains("found function (call it: count(\"x\"), not count)"))
#assert(catch(() => bb.group-by(sl, by: "region", n: bb.count())).contains("group-by takes the key columns without a name: group-by(t, \"region\", n: count()), not by: \"region\""))
#assert(catch(() => bb.pivot(sl, "region", columns: "qty", value: bb.sum)).contains("not sum)"))
#assert(catch(() => bb.mutate(sl, x: bb.rolling(bb.mean, 2))).contains("call the aggregation: mean(\"x\"), not mean"))
#assert(catch(() => bb.mutate(sl, one: 1)).contains("found int 1; for one value on every row, use a formula such as one: \"1\""))
#assert(catch(() => bb.mutate(sl, one: (1, 2))).contains("found an array of 2 values"))
#assert(catch(() => bb.mutate(sl, x: sl)).contains("values, found frame"))
#assert(catch(() => bb.mutate(sl, x: bb.each(("price", "qty"), bb.cumsum))).contains("spread each() into mutate"))
#assert(catch(() => bb.select(sl, ("price", "qty"))).contains("found array; to pass an array of names, spread it: select(t, ..names)"))
#assert(catch(() => bb.mutate(sl, x: r => if r.qty == 4 { "big" } else { r.qty })).contains("mixes int and str (row 1: 2, row 3: \"big\")"))
#assert(catch(() => bb.replace(sl, region: (N: 1))).contains("values not in the mapping are kept"))
#assert(catch(() => bb.head(sl, -1)).contains("non-negative integer, found -1"))
#assert(catch(() => bb.quantile("x", "0.5")).contains("found \"0.5\""))
#assert(catch(() => bb.table(sl, format: (price: bb.number))).contains("format for \"price\" is bamboo.number itself; call it to make a format, e.g. number() or number(digits: 2)"))
#assert(catch(() => bb.table(sl, totals: (qty: bb.sum))).contains("found function (call it"))
#assert(catch(() => bb.mutate(sl, x: (:))).contains("values, found dictionary"))
#assert(catch(() => bb.group-by(sl, "region", n: bb.count)).contains("(call it: count(\"x\"), not count)"))
#assert(catch(() => bb.cut(sl, "price")).contains("bamboo.cut: takes a column name, not a frame"))
#assert(catch(() => bb.mutate(sl, x: bb.period)).contains("bamboo.period: got a row of values"))
#assert(catch(() => bb.mutate(sl, y: bb.cut)).contains("call it with its column: bamboo.cut(\"x\", …), not bamboo.cut"))

// complete: every combination, in order, with fill for added rows only
#let cmp = bb.from-cols((region: ("N", "S", "N", "S", none), month: (1, 1, 3, 3, 2), units: (5, 6, none, 8, 9), note: ("a", "b", "c", "d", "e")))
#let c1 = bb.complete(cmp, "region", month: range(1, 4), fill: (units: 0))
#assert.eq(bb.col(c1, "region"), ("N", "N", "N", "S", "S", "S", none))
#assert.eq(bb.col(c1, "month"), (1, 2, 3, 1, 2, 3, 2))
#assert.eq(bb.col(c1, "units"), (5, 0, none, 6, 0, 8, 9)) // the missing value that was there stays
#assert.eq(bb.col(c1, "note"), ("a", none, "c", "b", none, "d", "e"))
#assert.eq(bb.schema(c1), bb.schema(cmp))
#assert.eq(bb.nrow(bb.complete(cmp, "region", "month")), 7) // 2 regions × 3 months seen, plus the none row
#let c2 = bb.complete(bb.levels(cmp, region: ("S", "N", "W")), "region")
#assert.eq(bb.col(c2, "region"), ("S", "S", "N", "N", "W", none))
#assert.eq(bb.col(bb.complete(bb.from-cols((x: (1.5, 2.5), y: (1, 1))), x: (1, 1.5)), "x"), (1.0, 1.5, 2.5))
#let dups = bb.from-cols((k: ("a", "a", "b"), v: (1, 2, 3)))
#assert.eq(bb.col(bb.complete(dups, "k", fill: (v: 0)), "v"), (1, 2, 3))
#assert.eq(bb.nrow(bb.complete(bb.head(cmp, 0), "region", month: (1, 2))), 0)
#assert(catch(() => bb.complete(cmp, "region", fill: (units: "x"))).contains("fill for \"units\" must be int"))
#assert(catch(() => bb.complete(cmp, "region", fill: (region: "x"))).contains("being completed"))
#assert(catch(() => bb.complete(cmp, month: 3)).contains("as an array"))
#assert(catch(() => bb.complete(cmp, month: ("x",))).contains("must be int"))
#assert(catch(() => bb.complete(cmp)).contains("name the columns"))
#assert(catch(() => bb.complete(bb.from-cols((a: range(1000), b: range(1000), c: range(1000))), "a", "b", "c")).contains("would make 1000000000 rows"))
#assert.eq(bb.col(bb.pipe(cmp, bb.complete("region")), "region").len(), 5)

// separate: pieces into new columns in the old one's place
#let sp = bb.from-cols((id: (1, 2, 3, 4), name: ("Smith, John", "Doe, Jane, Jr", none, "Solo"), q: ("2025-Q1", "2024-Q3", "2025-Q2", "x")))
#assert.eq(bb.names(bb.separate(sp, "name", into: ("last", "first"), sep: ", ", extra: "merge")), ("id", "last", "first", "q"))
#assert.eq(bb.col(bb.separate(sp, "name", into: ("last", "first"), sep: ", ", extra: "merge"), "first"), ("John", "Jane, Jr", none, none))
#assert.eq(bb.col(bb.separate(sp, "name", into: ("last", "first"), sep: ", ", extra: "drop"), "first"), ("John", "Jane", none, none))
#assert(catch(() => bb.separate(sp, "name", into: ("last", "first"), sep: ", ")).contains("row 2 splits into 3 pieces, \"Doe, Jane, Jr\", but into names 2; use extra: \"merge\" or extra: \"drop\""))
#assert.eq(bb.col(bb.separate(sp, "name", into: (none, "first"), sep: regex(",\s*"), extra: "drop"), "first"), ("John", "Jane", none, none))
#let qs = bb.separate(bb.head(sp, 3), "q", into: ("year", "quarter"), sep: "-Q", convert: true)
#assert.eq((bb.schema(qs).year, bb.col(qs, "quarter")), (int, (1, 3, 2)))
#assert.eq(bb.schema(bb.separate(sp, "q", into: ("year", "quarter"), sep: "-Q", convert: true)).year, str) // "x" isn't a number
#assert.eq(bb.names(bb.separate(sp, "q", into: ("q", "n"), sep: "-")), ("id", "name", "q", "n"))
#assert(catch(() => bb.separate(sp, "q", into: ("id", "n"), sep: "-")).contains("already a column named \"id\""))
#assert(catch(() => bb.separate(sp, "id", into: ("a", "b"))).contains("has type int; separate splits text"))
#assert(catch(() => bb.separate(sp, "q", into: ("a", "b"), sep: regex("x*"))).contains("sep matches empty text"))
#assert(catch(() => bb.separate(sp, "q", into: "a")).contains("into must be an array"))
#assert.eq(bb.nrow(bb.pipe(sp, bb.separate("q", into: ("y", "z"), sep: "-"))), 4)
#assert.eq(bb.col(bb.separate(bb.from-cols((s: ("1,2", "3,"))), "s", into: ("a", "b"), convert: true), "b"), (2, none))
#assert.eq(bb.col(bb.complete(bb.from-cols((x: (0.0, 1.0), y: (1, 2))), x: (-0.0, 1.0, 2.0)), "y"), (1, 2, none))
