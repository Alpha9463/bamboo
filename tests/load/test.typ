#import "/src/lib.typ" as bb

#let both(source, ..args) = {
  let a = bb.read-csv(source, engine: "plugin", ..args)
  let b = bb.read-csv(source, engine: "typst", ..args)
  assert.eq(a, b, message: "plugin and typst engines disagree")
  a
}

// Every column type is detected, identically by both engines.
#let t = both(path("typed.csv"))
#assert.eq(bb.schema(t), (
  id: int, price: float, ok: bool, day: datetime, at: datetime,
  name: str, zip: int, mixed: datetime, empty: str,
))
#assert.eq(bb.nrow(t), 3)
#assert.eq(bb.col(t, "id"), (1, 2, -3))
#assert.eq(bb.col(t, "price"), (2.5, none, 5.0))
#assert.eq(bb.col(t, "ok"), (true, false, true))
#assert.eq(bb.col(t, "day"), (datetime(year: 2024, month: 2, day: 29), none, datetime(year: 1970, month: 1, day: 1)))
#assert.eq(bb.col(t, "at").first(), datetime(year: 2026, month: 12, day: 2, hour: 21, minute: 44, second: 0))
#assert.eq(bb.col(t, "name"), ("Ann", none, "Lee, Jr."))
#assert.eq(bb.col(t, "mixed").first(), datetime(year: 2024, month: 1, day: 1, hour: 0, minute: 0, second: 0))
#assert.eq(bb.col(t, "empty"), (none, none, none))

// Forced types keep text like leading zeros, and accept type names or "date".
#let f = both(path("typed.csv"), schema: (zip: str, id: float, at: "str"))
#assert.eq(bb.col(f, "zip"), ("007", "010", "123"))
#assert.eq(bb.schema(f).id, float)
#assert.eq(bb.col(f, "at").last(), none)

// Custom missing-value tokens and delimiter; bytes are accepted as a source.
#let g = both(bytes("a;b\n1;-\n-;x\n"), delimiter: ";", na: ("-",))
#assert.eq(bb.col(g, "a"), (1, none))
#assert.eq(bb.col(g, "b"), (none, "x"))

// Edge cases agree between engines: numbers vs words, unicode digits,
// impossible dates, long integers, a byte-order mark, header-only and empty input.
#let e = both(bytes("\u{feff}n,w,u,d,big\n+5,inf,٣,2023-02-29,1234567890123456789\n007,-nan,1,2024-13-01,1\n"))
#assert.eq(bb.names(e), ("n", "w", "u", "d", "big"))
#assert.eq(bb.schema(e), (n: int, w: str, u: str, d: str, big: float))
#assert.eq(bb.col(e, "n"), (5, 7))
#assert.eq(bb.nrow(both(bytes("a,b\n"))), 0)
#assert.eq(bb.names(both(bytes(""))), ())

// Errors.
#assert-panic(() => bb.read-csv("typed.csv"))
#assert(catch(() => bb.read-csv("typed.csv")).contains("pass path(\"typed.csv\")"))
#for engine in ("plugin", "typst") {
  let msg = catch(() => bb.read-csv(bytes("n\n1\nx\n"), schema: (n: int), engine: engine))
  assert(msg.contains("bamboo.read-csv: column `n`, row 3: cannot read `x` as int"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("n\n1\n"), schema: (nope: int), engine: engine))
  assert(msg.contains("no column named `nope`"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("a,a\n1,2\n"), engine: engine))
  assert(msg.contains("duplicate column names: \"a\""), message: engine + ": " + msg)
}
// Both engines report problems in the same order: values, then duplicates, then schema names.
#for engine in ("plugin", "typst") {
  let msg = catch(() => bb.read-csv(bytes("a\nx\n"), schema: (a: int, zz: str), engine: engine))
  assert(msg.contains("cannot read `x` as int"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("a,a\n1,2\n"), schema: (zz: str), engine: engine))
  assert(msg.contains("duplicate column names"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("d\n2024-01-01 10:00:00\n"), schema: (d: "date"), engine: engine))
  assert(msg.contains("cannot read `2024-01-01 10:00:00` as date"), message: engine + ": " + msg)
}
#assert(catch(() => bb.read-csv(bytes("a\n"), engine: "fast")).contains("engine must be"))
#assert(catch(() => bb.read-csv(bytes("a\n"), delimiter: ";;")).contains("delimiter"))
#assert(catch(() => bb.read-csv(bytes("a\n"), schema: (a: array))).contains("schema type"))
