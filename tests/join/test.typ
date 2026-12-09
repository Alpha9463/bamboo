#import "/src/lib.typ" as bb

#let sales = bb.from-cols((id: (1, 2, 3, 4, none), amount: (10, 20, 30, 40, 50)))
#let people = bb.from-cols((id: (1, 2, 2, 5, none), name: ("Ann", "Bo", "Bea", "Eve", "Nil"), amount: (1, 2, 3, 4, 5)))

#let inner = bb.join(sales, people, on: "id")
#assert.eq(bb.names(inner), ("id", "amount", "name", "amount_right"))
#assert.eq(bb.col(inner, "id"), (1, 2, 2)) // one row per match; missing keys never match
#assert.eq(bb.col(inner, "name"), ("Ann", "Bo", "Bea"))
#assert.eq(bb.col(inner, "amount_right"), (1, 2, 3))

#let left = bb.join(sales, people, on: "id", how: "left")
#assert.eq(bb.col(left, "id"), (1, 2, 2, 3, 4, none))
#assert.eq(bb.col(left, "name"), ("Ann", "Bo", "Bea", none, none, none))

#let full = bb.join(sales, people, on: "id", how: "full")
#assert.eq(bb.col(full, "id"), (1, 2, 2, 3, 4, none, 5, none))
#assert.eq(bb.col(full, "amount"), (10, 20, 20, 30, 40, 50, none, none))
#assert.eq(bb.col(full, "name"), ("Ann", "Bo", "Bea", none, none, none, "Eve", "Nil"))

#assert.eq(bb.col(bb.join(sales, people, on: "id", how: "semi"), "id"), (1, 2))
#assert.eq(bb.col(bb.join(sales, people, on: "id", how: "anti"), "id"), (3, 4, none))
#assert.eq(bb.names(bb.join(sales, people, on: "id", how: "semi")), ("id", "amount"))

// Several keys, custom suffix, pipe form.
#let a = bb.from-cols((x: (1, 1, 2), y: ("a", "b", "a"), v: (1, 2, 3)))
#let b = bb.from-cols((x: (1, 2), y: ("b", "a"), v: (10, 30)))
#let ab = bb.join(a, b, on: ("x", "y"), suffix: "_b")
#assert.eq(bb.rows(ab), ((x: 1, y: "b", v: 2, v_b: 10), (x: 2, y: "a", v: 3, v_b: 30)))
#assert.eq(bb.pipe(a, bb.join(b, on: ("x", "y"), suffix: "_b")), ab)

// Errors.
#let floats = bb.from-cols((id: (1.0, 2.0)))
#assert(catch(() => bb.join(sales, floats, on: "id")).contains("key \"id\" is int on the left but float on the right"))
#assert(catch(() => bb.join(sales, people)).contains("on must name the key"))
#assert(catch(() => bb.join(sales, people, on: "id", how: "outer")).contains("how must be"))
#assert(catch(() => bb.join(sales, people, on: "name")).contains("no column named \"name\""))
#assert(catch(() => bb.join(sales, (id: (1,)), on: "id")).contains("expected frame"))
#assert(catch(() => bb.join(a, b, on: ("x", "y"), suffix: "")).contains("suffix"))

// A full join whose left keys are all missing takes the key type from the right.
#let jl = bb.from-cols((id: (none, none), v: (1, 2)))
#let jr = bb.from-cols((id: (1, 2), w: (3, 4)))
#let jf = bb.join(jl, jr, on: "id", how: "full")
#assert.eq(bb.schema(jf).id, int)
#assert.eq(bb.col(jf, "id"), (none, none, 1, 2))
#assert.eq(bb.nrow(bb.join(jf, jr, on: "id")), 2) // the result joins again
#assert.eq(bb.schema(bb.join(bb.from-cols((id: (), v: ())), jr, on: "id", how: "full")).id, int)
// -0.0 and 0.0 are the same key.
#assert.eq(bb.nrow(bb.join(bb.from-cols((k: (-0.0,))), bb.from-cols((k: (0.0,), x: (1,))), on: "k")), 1)
#assert(catch(() => bb.join(sales, people, on: "id", foo: 1)).contains("bamboo.join: unexpected argument \"foo\""))

// A date-only key matches midnight on that day, and a full join's key column holds datetimes.
#let dl = bb.from-cols((k: (datetime(year: 2024, month: 1, day: 1),), a: (1,)))
#let dr = bb.from-cols((k: (datetime(year: 2024, month: 1, day: 1, hour: 0, minute: 0, second: 0), datetime(year: 2024, month: 1, day: 2, hour: 5, minute: 0, second: 0)), b: (2, 3)))
#assert.eq(bb.col(bb.join(dl, dr, on: "k"), "b"), (2,))
#let df = bb.join(dl, dr, on: "k", how: "full")
#assert.eq(bb.nrow(df), 2)
#assert.eq(bb.col(bb.sort(df, "k"), "k").map(v => v.hour()), (0, 5))
#assert.eq(bb.nrow(bb.group-by(df, "k", n: bb.count())), 2)
// A plain date key matches midnight on that day, in every join kind.
#let dl = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 1), datetime(year: 2024, month: 1, day: 2)), l: (1, 2)))
#let dr = bb.from-cols((d: (datetime(year: 2024, month: 1, day: 1, hour: 0, minute: 0, second: 0), datetime(year: 2024, month: 1, day: 3, hour: 0, minute: 0, second: 0)), r: (10, 30)))
#assert.eq(bb.col(bb.join(dl, dr, on: "d"), "r"), (10,))
#assert.eq(bb.col(bb.join(dl, dr, on: "d", how: "left"), "r"), (10, none))
#assert.eq(bb.nrow(bb.join(dl, dr, on: "d", how: "full")), 3)
#assert.eq(bb.col(bb.join(dl, dr, on: "d", how: "semi"), "l"), (1,))
#assert.eq(bb.col(bb.join(dl, dr, on: "d", how: "anti"), "l"), (2,))

// keys with different names pair as left: "right"; the result keeps the left name
#let custs = bb.from-cols((cust: (1, 2, 2, 5), id: ("x", "y", "z", "w"), name: ("Ann", "Bo", "Bea", "Eve")))
#let j = bb.join(sales, custs, on: (id: "cust"))
#assert.eq(bb.names(j), ("id", "amount", "id_right", "name"))
#assert.eq(bb.col(j, "id"), (1, 2, 2))
#assert.eq(bb.col(j, "name"), ("Ann", "Bo", "Bea"))
#assert.eq(bb.col(bb.join(sales, custs, on: (id: "cust"), how: "full"), "id"), (1, 2, 2, 3, 4, none, 5))
#assert.eq(bb.col(bb.join(sales, custs, on: (id: "cust"), how: "anti"), "id"), (3, 4, none))
#assert.eq(bb.join(sales, bb.rename(people, pid: "id"), on: (id: "pid"), how: "left"), bb.join(sales, people, on: "id", how: "left"))
#assert.eq(bb.pipe(sales, bb.join(custs, on: (id: "cust"))), j)
#assert(catch(() => bb.join(sales, custs, on: (id: "nope"))).contains("no column named \"nope\""))
#assert(catch(() => bb.join(sales, custs, on: (id: "id"))).contains("key \"id\" is int on the left but str on the right"))
#assert(catch(() => bb.join(sales, custs, on: (id: "name"))).contains("key \"id\" is int on the left but \"name\" is str on the right"))
#assert(catch(() => bb.join(sales, custs, on: (id: 1))).contains("on must name the key"))
#assert(catch(() => bb.join(sales, custs, on: (id: "cust", amount: "cust"))).contains("listed twice"))
#assert(catch(() => bb.join(sales, sales, on: (1,))).contains("column names must be strings"))
