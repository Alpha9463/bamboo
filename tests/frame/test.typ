#import "/src/lib.typ" as bb

#let t = bb.from-cols((x: (1, 2, none), y: (1.5, 2, 3), s: ("a", none, "c")))
#assert(bb.is-frame(t))
#assert(not bb.is-frame((x: (1, 2))))
#assert.eq(bb.names(t), ("x", "y", "s"))
#assert.eq(bb.schema(t), (x: int, y: float, s: str))
#assert.eq(bb.col(t, "y"), (1.5, 2.0, 3.0)) // ints in a float column become floats
#assert.eq(bb.nrow(t), 3)
#assert.eq(bb.rows(t).at(1), (x: 2, y: 2.0, s: none))

// from-rows: columns in first-seen order, missing keys become none.
#let r = bb.from-rows(((a: 1), (b: "x", a: 2), (:)))
#assert.eq(bb.names(r), ("a", "b"))
#assert.eq(bb.col(r, "b"), (none, "x", none))
#assert.eq(bb.nrow(r), 3)
#assert.eq(bb.rows(bb.from-rows(())), ())
#assert.eq(bb.from-rows(bb.rows(t)), t)

// Errors name the function and the problem.
#assert.eq(catch(() => bb.nrow((x: (1,)))), "panicked with: bamboo.nrow: expected frame, found dictionary")
#assert(catch(() => bb.from-cols((x: (1, 2), y: (1,)))).contains("different lengths (x: 2, y: 1)"))
#assert(catch(() => bb.from-cols((x: (1, "a")))).contains("column \"x\" mixes int and str"))
#assert(catch(() => bb.from-cols((x: 1))).contains("must be an array"))
#assert(catch(() => bb.from-rows((1,))).contains("row 1 is int"))
#assert(catch(() => bb.col(t, "z")).contains("no column named \"z\" (columns: \"x\", \"y\", \"s\")"))
#assert(catch(() => bb.col(t, "S")).contains("no column named \"S\"; did you mean \"s\"? (columns:"))

// A column mixing dates and datetimes holds datetimes; plain dates become midnight.
#let dt = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 2), datetime(year: 2024, month: 1, day: 1, hour: 3, minute: 0, second: 0))))
#assert.eq(bb.col(dt, "d").first(), datetime(year: 2024, month: 1, day: 2, hour: 0, minute: 0, second: 0))
#assert.eq(bb.col(bb.sort(dt, "d"), "d").first().hour(), 3)
// NaN is rejected with a clear message.
#assert(catch(() => bb.from-cols((x: (1.0, float.nan)))).contains("bamboo.from-cols: column \"x\" contains NaN"))
// Zero columns.
#let empty = bb.from-cols((:))
#assert.eq((bb.nrow(empty), bb.names(empty), bb.rows(empty)), (0, (), ()))
#assert.eq(bb.nrow(bb.from-rows(((:), (:)))), 2)
// Times of day can't share a column with dates.
#assert(catch(() => bb.from-cols((t: (datetime(hour: 9, minute: 0, second: 0), datetime(year: 2024, month: 1, day: 1))))).contains("mixes times of day with dates"))
#assert.eq(catch(() => bb.from-cols((x: none))), "panicked with: bamboo.from-cols: column \"x\" must be an array, found none")
#assert(catch(() => bb.col(bb.from-cols((price: (1,))), "prcie")).contains("did you mean \"price\"?"))
