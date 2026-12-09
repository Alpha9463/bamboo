#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  name: ("a", "b", none, "a", "c"),
  x: (1, none, 3, 1, 5),
  y: (1.5, 2.5, none, 1.5, none),
))

// drop-missing: any named column (all by default).
#assert.eq(bb.col(bb.drop-missing(t), "name"), ("a", "a"))
#assert.eq(bb.col(bb.drop-missing(t, "x"), "name"), ("a", none, "a", "c"))
#assert.eq(bb.nrow(bb.pipe(t, bb.drop-missing("name", "y"))), 3)
#assert.eq(bb.schema(bb.drop-missing(t)), bb.schema(t))

// fill-missing: per column; the type must match, numbers may mix.
#let f = bb.fill-missing(t, x: 0, y: 0, name: "?")
#assert.eq(bb.col(f, "x"), (1, 0, 3, 1, 5))
#assert.eq(bb.col(f, "y"), (1.5, 2.5, 0.0, 1.5, 0.0))
#assert.eq(bb.schema(f), (name: str, x: int, y: float))
#assert.eq(bb.schema(bb.fill-missing(t, x: 0.5)).x, float)
#assert.eq(bb.schema(bb.fill-missing(bb.from-cols((e: (none, none))), e: 7)).e, int)
#assert.eq(bb.col(bb.pipe(t, bb.fill-missing(x: -1)), "x").at(1), -1)
#assert(catch(() => bb.fill-missing(t, x: "zero")).contains("bamboo.fill-missing: column \"x\" has type int, but the fill value has type str"))
#assert(catch(() => bb.fill-missing(t, x: none)).contains("is none"))
#assert(catch(() => bb.fill-missing(t, "x")).contains("write fills as column: value"))

// distinct: first row per combination, all columns kept, order kept.
#assert.eq(bb.col(bb.distinct(t), "name"), ("a", "b", none, "c"))
#assert.eq(bb.col(bb.distinct(t, "name"), "x"), (1, none, 3, 5))
#assert.eq(bb.nrow(bb.distinct(bb.from-cols((v: (0.0, -0.0, 1))))), 2)
#assert.eq(bb.nrow(bb.pipe(t, bb.distinct("y"))), 3)

// unpivot: one row per input row and column, other columns repeated.
#let wide = bb.from-cols((region: ("N", "S"), y2024: (10, 20), y2025: (11, none)))
#let long = bb.unpivot(wide, "y2024", "y2025", names-to: "year", values-to: "sales")
#assert.eq(bb.names(long), ("region", "year", "sales"))
#assert.eq(bb.col(long, "region"), ("N", "N", "S", "S"))
#assert.eq(bb.col(long, "year"), ("y2024", "y2025", "y2024", "y2025"))
#assert.eq(bb.col(long, "sales"), (10, 11, 20, none))
#assert.eq(bb.schema(long), (region: str, year: str, sales: int))
#assert.eq(bb.names(bb.pipe(wide, bb.unpivot("y2024"))), ("region", "y2025", "name", "value"))
// round trip with pivot
#let back = bb.pivot(long, "region", columns: "year", value: bb.first("sales"))
#assert.eq((bb.col(back, "y2024"), bb.col(back, "y2025")), ((10, 20), (11, none)))
#assert(catch(() => bb.unpivot(bb.mutate(wide, s: r => "x"), "y2024", "s")).contains("bamboo.unpivot: the columns have different types (int, str)"))
#assert(catch(() => bb.unpivot(wide, "y2024", names-to: "region")).contains("already a column"))
#assert(catch(() => bb.unpivot(wide)).contains("name the columns"))

// concat: same columns in any order; ints and floats become floats.
#let a = bb.from-cols((k: ("a",), v: (1,)))
#let b = bb.from-cols((v: (2.5,), k: ("b",)))
#let c = bb.concat(a, b, a)
#assert.eq((bb.names(c), bb.col(c, "v"), bb.col(c, "k")), (("k", "v"), (1.0, 2.5, 1.0), ("a", "b", "a")))
#assert.eq(bb.schema(c).v, float)
#assert.eq(bb.concat(a), a)
#assert.eq(bb.nrow(bb.concat(..(a, b, b))), 3)
#assert(catch(() => bb.pipe(a, bb.concat(b))).contains("bamboo.pipe: step 1 is frame, not a function"))
#assert.eq(bb.schema(bb.concat(bb.from-cols((k: (none,), v: (none,))), a)), (k: str, v: int))
#assert(catch(() => bb.concat(a, bb.from-cols((k: (1,), v: (1,))))).contains("bamboo.concat: column \"k\" has different types (str, int)"))
#assert(catch(() => bb.concat(a, bb.from-cols((k: ("x",))))).contains("frame 2 has columns \"k\", but frame 1 has \"k\", \"v\""))
#assert(catch(() => bb.concat()).contains("expected frames"))
// a date-only frame stacked on a datetime frame gives datetimes throughout
#let d1 = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 1),)))
#let d2 = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 2, hour: 3, minute: 0, second: 0),)))
#assert.eq(bb.col(bb.sort(bb.concat(d1, d2), "d"), "d").first().hour(), 0)
// concat rejects times of day stacked on dates, as from-cols does.
#assert(catch(() => bb.concat(d1, bb.from-cols((d: (datetime(hour: 9, minute: 0, second: 0),))))).contains("bamboo.concat: column \"d\" mixes times of day with dates"))
// Zero rows keep the schema.
#let none-rows = bb.from-cols((k: (), a: (), b: ()))
#let z = bb.from-cols((k: ("x",), a: (1,), b: (2.5,)))
#assert.eq(bb.schema(bb.unpivot(bb.head(z, 0), "a", "b")).value, float)
#assert.eq(bb.schema(bb.unpivot(bb.head(z, 0), "a")).value, int)
#assert.eq(bb.nrow(bb.unpivot(bb.head(z, 0), "a")), 0)
#assert.eq(bb.schema(bb.concat(bb.head(z, 0), bb.head(z, 0))), bb.schema(z))
// A date filled into a datetime column becomes midnight.
#let dd = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 1, hour: 5, minute: 0, second: 0), none)))
#assert.eq(bb.col(bb.fill-missing(dd, d: datetime(year: 2024, month: 2, day: 1)), "d").at(1).hour(), 0)
#assert.eq(catch(() => bb.select(none, "a")), "panicked with: bamboo.select: expected a frame (or, for a pipe step, a column name or function), found none")
// Zero rows keep their types through fill-missing and distinct; full columns aren't retyped.
#let z0 = bb.head(bb.from-cols((x: (1, none), y: (1.5, 2.0))), 0)
#assert.eq(bb.schema(bb.fill-missing(z0, x: 0, y: 1.0)), (x: int, y: float))
#assert.eq(bb.schema(bb.distinct(z0)), (x: int, y: float))
#assert.eq(bb.schema(bb.fill-missing(bb.from-cols((x: (1, 2))), x: 0.5)).x, int)
#assert(catch(() => bb.fill-missing(5, x: 1)).contains("bamboo.fill-missing: expected a frame"))
#assert(catch(() => bb.concat((a, b))).contains("concat(..frames)"))
// A full join can't mix times of day with dates in its key.
#let tl = bb.from-cols((k: (datetime(year: 2024, month: 1, day: 1),), l: (1,)))
#let tr = bb.from-cols((k: (datetime(hour: 9, minute: 0, second: 0),), r: (2,)))
#assert(catch(() => bb.join(tl, tr, on: "k", how: "full")).contains("bamboo.join: column \"k\" mixes times of day with dates"))

// replace: a dictionary for text, (old, new) pairs for any type and for missing values
#let codes = bb.from-cols((r: ("N", "S", none, "N"), q: (1, 2, 3, none), f: (1.0, -0.0, 2.5, none), d: (datetime(year: 2025, month: 1, day: 1), none, none, none)))
#assert.eq(bb.col(bb.replace(codes, r: (N: "North", S: "South")), "r"), ("North", "South", none, "North"))
#assert.eq(bb.col(bb.replace(codes, r: ((none, "?"), ("N", none))), "r"), (none, "S", "?", none))
#assert.eq(bb.col(bb.replace(codes, q: ((1, 10), (2.0, 20))), "q"), (10, 20, 3, none))
#assert.eq(bb.col(bb.replace(codes, f: ((0, 9.0), (1, 8.5))), "f"), (8.5, 9.0, 2.5, none))
#assert.eq(bb.col(bb.replace(codes, q: ((1, "one"), (2, "two"), (3, "three"), (none, "?"))), "q"), ("one", "two", "three", "?"))
#assert.eq(bb.schema(bb.replace(codes, q: ((1, 1.5),))).q, float)
#assert.eq(bb.schema(bb.replace(codes, q: ((7, 1.5),))).q, int) // nothing replaced: type kept
#assert.eq(bb.col(bb.replace(codes, d: ((datetime(year: 2025, month: 1, day: 1), none),)), "d"), (none,) * 4)
#assert.eq(bb.pipe(codes, bb.replace(r: (N: "n"))), bb.replace(codes, r: (N: "n")))
#assert(catch(() => bb.replace(codes, q: ("1": 5))).contains("so give (old, new) pairs"))
#assert(catch(() => bb.replace(codes, q: (("1", 5),))).contains("has type int, but \"1\" has type str"))
#assert(catch(() => bb.replace(codes, q: ((1, 5), (1.0, 6)))).contains("replaced twice"))
#assert(catch(() => bb.replace(codes, q: ((1, "one"),))).contains("mixes"))
#assert(catch(() => bb.replace(codes, q: (1, 2))).contains("array of (old, new) pairs"))
#assert(catch(() => bb.replace(codes, "r")).contains("write replacements as column: mapping"))
#assert.eq(bb.col(bb.replace(codes, q: ((1, 10), (none, 0))), "q"), (10, 2, 3, 0)) // the documented example
