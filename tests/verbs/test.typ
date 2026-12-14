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
#assert(catch(() => bb.rename(t, score: "name")).contains("duplicate a column"))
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
