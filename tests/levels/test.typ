#import "/src/lib.typ" as bb

#let t = bb.from-cols((
  size: ("M", "L", "S", none, "M", "XL"),
  n: (1, 2, 3, 4, 5, 6),
  q: (2, 1, 3, 2, 1, 3),
))
#let order = ("S", "M", "L", "XL")
#let o = bb.levels(t, size: order)

// sort, group-by, value-counts and pivot follow the levels; missing values still go last
#assert.eq(bb.levels(o), (size: order))
#assert.eq(bb.levels(t), (:))
#assert.eq(bb.col(bb.sort(o, "size"), "size"), ("S", "M", "M", "L", "XL", none))
#assert.eq(bb.col(bb.sort(o, "size", desc: true), "size"), ("XL", "L", "M", "M", "S", none))
#assert.eq(bb.col(bb.sort(o, "q", "size", desc: (false, true)), "n"), (2, 5, 1, 4, 6, 3))
#assert.eq(bb.col(bb.group-by(o, "size", n: bb.count()), "size"), ("S", "M", "L", "XL", none))
#assert.eq(bb.levels(bb.group-by(o, "size", n: bb.count())), (size: order))
#assert.eq(bb.col(bb.value-counts(bb.levels(t, size: ("XL", "L", "M", "S")), "size"), "size"), ("M", "XL", "L", "S", none))
#let pv = bb.pivot(bb.drop-missing(o), "q", columns: "size", value: bb.sum("n"))
#assert.eq(bb.names(pv), ("q", "S", "M", "L", "XL"))

// levels follow rows and columns through other verbs
#assert.eq(bb.levels(bb.filter(o, "n > 2")), (size: order))
#assert.eq(bb.levels(bb.select(o, "size")), (size: order))
#assert.eq(bb.levels(bb.drop(o, "size")), (:))
#assert.eq(bb.levels(bb.rename(o, s: "size")), (s: order))
#assert.eq(bb.levels(bb.head(o, 2)), (size: order))
#assert.eq(bb.levels(bb.distinct(o, "size")), (size: order))
#assert.eq(bb.levels(bb.concat(o, o)), (size: order))
#assert.eq(bb.levels(bb.concat(o, bb.mutate(t, size: `"XXL"`))), (:)) // a value outside the levels
#assert.eq(bb.levels(bb.unpivot(o, "n", "q")), (size: order))
#assert.eq(bb.levels(bb.join(o, bb.from-cols((size: ("S",), w: (1,))), on: "size")), (size: order))
#assert.eq(bb.levels(bb.join(bb.select(o, "n"), bb.select(o, "n", "size"), on: "n")), (size: order))
#assert.eq(bb.levels(bb.join(o, bb.from-cols((size: ("XXL",), w: (1,))), on: "size", how: "full")), (:))

// a replaced column keeps its levels while its values fit them
#assert.eq(bb.levels(bb.fill-missing(o, size: "S")), (size: order))
#assert.eq(bb.levels(bb.fill-missing(o, size: "?")), (:))
#assert.eq(bb.levels(bb.replace(o, size: (XL: "L"))), (size: order))
#assert.eq(bb.levels(bb.replace(o, size: (XL: "huge"))), (:))
#assert.eq(bb.levels(bb.mutate(o, size: bb.fill-forward("size"))), (size: order))
#assert.eq(bb.levels(bb.mutate(o, size: `size + "!"`)), (:))
#assert.eq(bb.levels(bb.mutate(o, x: "n * 2")), (size: order))
#assert.eq(bb.levels(bb.levels(o, size: none)), (:))

// cut's bins are levels, so they sort and group in order, not as text
#let b = bb.mutate(bb.from-cols((v: (150, 5, 700, 50, 1500))), bin: bb.cut("v", (0, 100, 500, 1000, 2000)))
#assert.eq(bb.levels(b).bin, ("[0, 100)", "[100, 500)", "[500, 1000)", "[1000, 2000]"))
#assert.eq(bb.col(bb.group-by(b, "bin", n: bb.count()), "bin"), ("[0, 100)", "[100, 500)", "[500, 1000)", "[1000, 2000]"))
#assert.eq(bb.levels(bb.mutate(bb.from-cols((v: (1, 5))), b: bb.cut("v", (0, 2, 4, 6), labels: ("lo", "lo", "hi")))).b, ("lo", "hi"))

// numbers and dates can have levels; numbers may mix
#let nums = bb.levels(bb.from-cols((k: (1.0, 2.0, 3.0))), k: (3, 1, 2))
#assert.eq(bb.col(bb.sort(nums, "k"), "k"), (3.0, 1.0, 2.0))
#let d1 = datetime(year: 2025, month: 1, day: 1)
#let d2 = datetime(year: 2025, month: 1, day: 2)
#assert.eq(bb.col(bb.sort(bb.levels(bb.from-cols((d: (d1, d2))), d: (d2, d1)), "d"), "d"), (d2, d1))

// as a pipe step, and errors
#assert.eq(bb.pipe(t, bb.levels(size: order)), o)
#assert(catch(() => bb.levels(t, size: ("S", "M"))).contains("has the value \"L\", which is not one of its levels"))
#assert(catch(() => bb.levels(t, size: ("S", "M", "L", "XL", "S"))).contains("list a value twice"))
#assert(catch(() => bb.levels(t, size: ())).contains("non-empty array"))
#assert(catch(() => bb.levels(t, n: ("a",))).contains("has type int, but the level \"a\" has type str"))
#assert(catch(() => bb.levels(t, size: (none, "S"))).contains("the level none"))
#assert(catch(() => bb.levels(t, nope: ("a",))).contains("no column named \"nope\""))
#assert(catch(() => bb.levels()).contains("expected a frame"))
#assert(catch(() => bb.levels(t, t)).contains("expected a frame, then levels"))

// review fixes: cut labels 1 and 1.0, mixed-type levels, concat into floats keeps fitting levels
#let mixed = bb.mutate(bb.from-cols((v: (1, 5, 3))), b: bb.cut("v", (0, 2, 4, 6), labels: (1, 1.0, 2)))
#assert.eq(bb.levels(mixed), (:))
#assert.eq(bb.col(bb.sort(mixed, "b"), "b"), (1.0, 1.0, 2.0))
#assert(catch(() => bb.levels(bb.from-cols((k: (none,))), k: (1, "a"))).contains("must all have one type"))
#let ints = bb.levels(bb.from-cols((k: (1, 2))), k: (3, 2, 1))
#assert.eq(bb.levels(bb.concat(ints, bb.from-cols((k: (1.0,))))), (k: (3.0, 2.0, 1.0)))
#assert(catch(() => bb.levels(bb.from-cols((n: (1, 2))), n: (1, 2, 1.5))).contains("has type int, but the level 1.5 has type float"))
