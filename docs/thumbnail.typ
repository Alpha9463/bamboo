#import "/src/lib.typ" as bb

#set page(width: 12cm, height: auto, margin: 6mm, fill: none)

// style thumbnail for light and dark theme
#let theme = sys.inputs.at("theme", default: "light")
#let fg = if theme == "dark" { white } else { black }
#let accent = if theme == "dark" { rgb("#8fd19e") } else { rgb("#2f6f3e") }
#set text(fg, 11pt)

#align(center)[
  #text(26pt, weight: "bold", accent)[bamboo] \
  #text(12pt)[_Bring Any Messy Bunch Of Observations_]
]

#let sales = bb.read-csv(path("sales.csv"))
#let summary = bb.pipe(sales,
  bb.group-by("region", orders: bb.count(), units: bb.sum("units"), avg-price: bb.mean("price")),
  bb.sort("units", desc: true),
)
#set table(stroke: (x, y) => if y == 0 { (bottom: 0.8pt + accent) }, inset: (x: 8pt, y: 4pt))
#align(center, bb.table(summary, format: (avg-price: v => [#calc.round(v, digits: 2)])))
