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
  assert(msg.contains("bamboo.read-csv: column \"n\", row 3: cannot read \"x\" as int"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("n\n1\n"), schema: (nope: int), engine: engine))
  assert(msg.contains("no column named \"nope\" (columns: \"n\")"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("a,a\n1,2\n"), engine: engine))
  assert(msg.contains("duplicate column names: \"a\""), message: engine + ": " + msg)
}
// Both engines report problems in the same order: values, then duplicates, then schema names.
#for engine in ("plugin", "typst") {
  let msg = catch(() => bb.read-csv(bytes("a\nx\n"), schema: (a: int, zz: str), engine: engine))
  assert(msg.contains("cannot read \"x\" as int"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("a,a\n1,2\n"), schema: (zz: str), engine: engine))
  assert(msg.contains("duplicate column names"), message: engine + ": " + msg)
  let msg = catch(() => bb.read-csv(bytes("d\n2024-01-01 10:00:00\n"), schema: (d: "date"), engine: engine))
  assert(msg.contains("cannot read \"2024-01-01 10:00:00\" as date"), message: engine + ": " + msg)
}
#assert(catch(() => bb.read-csv(bytes("a\n"), engine: "fast")).contains("engine must be"))
#assert(catch(() => bb.read-csv(bytes("a\n"), delimiter: ";;")).contains("delimiter"))
#assert(catch(() => bb.read-csv(bytes("a\n"), schema: (a: array))).contains("schema type"))

// trim, thousands and date-format: both engines give the same frame
#let both(data, ..opts) = {
  let (p, t) = ("plugin", "typst").map(e => bb.read-csv(bytes(data), engine: e, ..opts))
  assert.eq(p, t)
  p
}
#let messy = " id , amount ,day, note\n1,\"1,234\",3/1/2024, a \n 2 ,\"-12,345.5\",31/12/1999,\u{a0}b\u{a0}\n3,NA ,2024-02-01,\u{200b}c\n"
#let m = both(messy, trim: true, thousands: ",", date-format: "[day]/[month]/[year]")
#assert.eq(bb.names(m), ("id", "amount", "day", "note"))
#assert.eq(bb.schema(m), (id: int, amount: float, day: datetime, note: str))
#assert.eq(bb.col(m, "amount"), (1234.0, -12345.5, none))
#assert.eq(bb.col(m, "day"), (datetime(year: 2024, month: 1, day: 3), datetime(year: 1999, month: 12, day: 31), datetime(year: 2024, month: 2, day: 1)))
#assert.eq(bb.col(m, "note"), ("a", "b", "\u{200b}c")) // Unicode whitespace is trimmed; a zero-width space is not whitespace
#assert.eq(bb.names(both(messy)), (" id ", " amount ", "day", " note"))
// badly grouped numbers stay text; other separators work
#assert.eq(bb.schema(both("a\n\"1,23\"\n\"1,234,5\"\n", thousands: ",")).a, str)
#assert.eq(bb.schema(both("a\n\"1,234.5,6\"\n", thousands: ",")).a, str)
#assert.eq(bb.col(both("a\n1 234 567\n12\n", thousands: " "), "a"), (1234567, 12))
#assert.eq(bb.col(both("a\n1\u{2009}234e2\n", thousands: "\u{2009}"), "a"), (123400.0,))
#assert.eq(bb.col(both("a\n1'000\n", thousands: "'"), "a"), (1000,))
#assert.eq(bb.col(both("a;b\n1,000;2\n", delimiter: ";", thousands: ","), "a"), (1000,))
// date formats: times make datetimes, real dates only, ISO still works, compact formats
#let dt = both("t\n2/1/1970 0:01\n1970-01-01\n", date-format: "[day]/[month]/[year] [hour]:[minute]")
#assert.eq(bb.col(dt, "t"), (datetime(year: 1970, month: 1, day: 2, hour: 0, minute: 1, second: 0), datetime(year: 1970, month: 1, day: 1, hour: 0, minute: 0, second: 0)))
#assert.eq(bb.schema(both("d\n31/2/2024\n", date-format: "[day]/[month]/[year]")).d, str)
// digits only also read as numbers, which are detected first, so force the type
#assert.eq(bb.schema(both("d\n20240105\n", date-format: "[year][month][day]")).d, int)
#assert.eq(bb.col(both("d\n20240105\n2024015\n", date-format: "[year][month][day]", schema: (d: "date")), "d"), (datetime(year: 2024, month: 1, day: 5), datetime(year: 2024, month: 1, day: 5)))
#assert(catch(() => bb.read-csv(bytes("d\n202415\n"), date-format: "[year][month][day]", schema: (d: "date"))).contains("cannot read \"202415\" as date")) // month takes exactly 2 digits here, so not 2024-1-5
#assert(catch(() => bb.read-csv(bytes("d\n202415\n"), engine: "typst", date-format: "[year][month][day]", schema: (d: "date"))).contains("cannot read \"202415\" as date"))
#assert.eq(bb.col(both("d\nmonth 3, day 1, 2025\n", delimiter: ";", date-format: "month [month], day [day], [year]"), "d"), (datetime(year: 2025, month: 3, day: 1),))
#assert.eq(bb.col(both("d\n3/1/2025\n", date-format: "[month]/[day]/[year]", schema: (d: "datetime")), "d"), (datetime(year: 2025, month: 3, day: 1, hour: 0, minute: 0, second: 0),))
#assert(catch(() => bb.read-csv(bytes("d\n3/1/2025 1:00\n"), date-format: "[month]/[day]/[year] [hour]:[minute]", schema: (d: "date"))).contains("cannot read \"3/1/2025 1:00\" as date"))
#assert(catch(() => bb.read-csv(bytes("d\n3/1/2025 1:00\n"), engine: "typst", date-format: "[month]/[day]/[year] [hour]:[minute]", schema: (d: "date"))).contains("cannot read \"3/1/2025 1:00\" as date"))
// option errors
#assert(catch(() => bb.read-csv(bytes("a\n"), date-format: "[month]/[day]")).contains("needs [year], [month] and [day], once each"))
#assert(catch(() => bb.read-csv(bytes("a\n"), date-format: "[year]-[month]-[day] [weekday]")).contains("unknown component [weekday]"))
#assert(catch(() => bb.read-csv(bytes("a\n"), date-format: "[year]-[month]-[day] [hour")).contains("a [ has no matching ]"))
#assert(catch(() => bb.read-csv(bytes("a\n"), date-format: "[year]-[month]-[day] [second]")).contains("[second] needs [minute]"))
#assert(catch(() => bb.read-csv(bytes("a\n"), date-format: 5)).contains("date-format must be a string"))
#assert(catch(() => bb.read-csv(bytes("a\n"), thousands: ".")).contains("thousands and decimal must differ"))
#assert(catch(() => bb.read-csv(bytes("a\n"), thousands: ",,")).contains("thousands must be a single character"))
#assert(catch(() => bb.read-csv(bytes("a\n"), trim: "yes")).contains("trim must be true or false"))

// decimal commas, with or without a thousands separator
#let eu = both("a;b;c;d\n1.234,5;1.234;2,0;1.5\n-0,25;7;3;x\n", delimiter: ";", thousands: ".", decimal: ",")
#assert.eq(bb.schema(eu), (a: float, b: int, c: float, d: str))
#assert.eq(bb.col(eu, "a"), (1234.5, -0.25))
#assert.eq(bb.col(eu, "b"), (1234, 7))
#assert.eq(bb.col(both("a\n\"1,5\"\n\"2,5e3\"\n", decimal: ","), "a"), (1.5, 2500.0))
#assert.eq(bb.schema(both("a\n\"1,5\"\n2.5\n", decimal: ",")).a, str) // a point of its own is no number
#assert.eq(bb.col(both("a\n1 234,5\n", delimiter: ";", thousands: " ", decimal: ","), "a"), (1234.5,))
#assert.eq(bb.col(both("a\n1'234.5\n", thousands: "'"), "a"), (1234.5,))
#assert.eq(bb.col(both("a\n1\u{66b}5\n", decimal: "\u{66b}"), "a"), (1.5,))
#assert(catch(() => bb.read-csv(bytes("a\n"), thousands: ",", decimal: ",")).contains("thousands and decimal must differ"))
#assert(catch(() => bb.read-csv(bytes("a\n"), decimal: "1")).contains("decimal must be a single character"))
#assert(catch(() => bb.read-csv(bytes("a\n"), decimal: ",,")).contains("decimal must be a single character"))
#assert(catch(() => bb.read-csv(bytes("a\n\"1,5\"\n"), decimal: ",", schema: (a: int))).contains("cannot read"))

// skip, comment, header and names
#let messy = "Sales export\nGenerated today\n# a note\nregion,units\nN,1\n# another\nS,2\n"
#assert.eq(both(messy, skip: 2, comment: "#"), bb.from-cols((region: ("N", "S"), units: (1, 2))))
#assert.eq(both("\u{feff}title\na,b\n1,2\n", skip: 1), bb.from-cols((a: (1,), b: (2,))))
#assert(catch(() => bb.read-csv(bytes("x\n"), skip: 5)).contains("leaves no lines"))
#assert.eq(both("N;1\nS;2\n", header: false, names: ("r", "u"), delimiter: ";", schema: (u: float)), bb.from-cols((r: ("N", "S"), u: (1.0, 2.0))))
#assert.eq(bb.names(both("\na,b\n1,2\n", names: ("x \"q\"", "y"))), ("x \"q\"", "y"))
#assert.eq(both("a,b\n\"1\n2\",3\n", names: ("x", "y")), bb.from-cols((x: ("1\n2",), y: (3,))))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), header: false, names: ("a", "b", "c"))).contains("names has 3 names, but the data has 2 columns"))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), header: false)).contains("give the column names"))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), skip: -1)).contains("skip must be"))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), comment: ",")).contains("comment must be"))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), names: "a")).contains("names must be an array of non-empty"))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), header: 0)).contains("header must be"))
#assert(catch(() => bb.read-csv(bytes("\"x\",2,3\n"), header: false, names: ("p", "q"))).contains("names has 2 names, but the data has 3 columns"))
#assert(catch(() => bb.read-csv(bytes("\"a\nb\",2,3\n"), header: false, names: ("p", "q"))).contains("the data has 3 columns"))
#assert.eq(both("\n\"a\nb\",\"c\"\"\",3\n", header: false, names: ("p", "q", "r")), bb.from-cols((p: ("a\nb",), q: ("c\"",), r: (3,))))
#assert(catch(() => bb.read-csv(bytes("1,2\n"), header: false, names: ("a", ""))).contains("non-empty"))
// CR-only line ends, and a quote inside an unquoted field
#assert.eq(both("x,y\r1,2\r3,4\r", names: ("a", "b")), bb.from-cols((a: (1, 3), b: (2, 4))))
#assert.eq(both("t\rx,y\r1,2\r", skip: 1), bb.from-cols((x: (1,), y: (2,))))
#assert.eq(both("5\" pipe,2\n3,4\n", header: false, names: ("a", "b")), bb.from-cols((a: ("5\" pipe", "3"), b: (2, 4))))
#assert.eq(both("\"x\ny\",z\n1,2\n", names: ("a", "b")), bb.from-cols((a: (1,), b: (2,))))
#assert.eq(both("x\ty\r\n\"1\t2\"\t3\r\n", names: ("a", "b"), delimiter: "\t"), bb.from-cols((a: ("1\t2",), b: (3,))))
#assert.eq(both("t\ra,b\r\"p\nq\",1\r", skip: 1), bb.from-cols((a: ("p\nq",), b: (1,))))
#assert.eq(both("a,b\r#c,d\r\"p\nq\",1\r", comment: "#"), bb.from-cols((a: ("p\nq",), b: (1,))))
// rows with the wrong number of fields, and schema typos
#assert(catch(() => bb.read-csv(bytes("a,b\n\n1,2\n3,4,5\n"))).contains("bamboo.read-csv: row 3 has 3 fields, but the header has 2 (look for an extra delimiter, or a quote that isn't closed)"))
#assert(catch(() => bb.read-csv(bytes("a,b\n\"1,2\n3,4\n"))).contains("row 2 has 1 field, but"))
#assert(catch(() => bb.read-csv(bytes("price\n1\n"), schema: (Price: "float"))).contains("schema: no column named \"Price\"; did you mean \"price\"?"))
#assert(catch(() => bb.read-csv("a,b\n1,2")).contains("got CSV text, not a file name"))
#assert(catch(() => bb.read-csv(bytes("a\n1\n"), na: "NA")).contains("e.g. na: (\"NA\",) with the comma"))
// ragged rows count rows as read-csv does, after skipped and comment lines
#assert(catch(() => bb.read-csv(bytes("title\n# note\na,b\n1,2\n3\n"), skip: 1, comment: "#")).contains("row 3 has 1 field"))
#assert(catch(() => bb.read-csv(bytes("1,2\n3\n"), header: false, names: ("a", "b"))).contains("row 3 has 1 field"))
