// A complete report made with bamboo: a messy CSV export in, a finished PDF out. Every result
// in the text, tables and charts is worked out below from bamboo-trial.csv, which is made up.
// In your own document, import the package as `#import "@preview/bamboo:<version>" as bb`; the
// report needs a version newer than 0.3.0, for `ols-table` and text predictors in `ols`, among others.
#import "/src/lib.typ" as bb
#import "@preview/lilaq:0.6.0" as lq

// ---- Loading and cleaning ----

// Title lines above the header, semicolons, decimal commas, day-first dates, comments, stray
// spaces and three ways to write "missing"; `names` replaces the export's long headers.
#let raw-data = bb.read-csv(path("bamboo-trial.csv"),
  skip: 3, delimiter: ";", decimal: ",", comment: "#", trim: true,
  date-format: "[day]/[month]/[year]", na: ("", "-", "n/a"),
  names: ("plot", "date", "feed", "water", "shade", "height"),
)
#let unique = bb.distinct(raw-data)

#let readings = bb.pipe(unique,
  bb.mutate(
    // "COMPOST", "compost" and "Compost" are one feed, and so are "Liquid" and "liquid feed"
    feed: `upper(feed.first()) + lower(feed.slice(1)).trim(" feed")`,
    // nothing here is under 10 cm: those heights were written in metres
    height: `if height < 10 { height * 100 } else { height }`,
  ),
  bb.levels(feed: ("None", "Compost", "Liquid")),
  bb.sort("plot", "date"),
  bb.mutate(visit: bb.row-number(), by: "plot"),
  bb.mutate(week: `2 * (visit - 1)`),
  bb.drop-missing("height"),
)

// One row per plot, with its growth in cm per week from its first to its last reading.
#let plots = bb.pipe(readings,
  bb.group-by("plot", "feed", "water", "shade",
    from: bb.first("height"), to: bb.last("height"),
    start: bb.first("date"), end: bb.last("date")),
  bb.mutate(growth: `(to - from) / (end - start).weeks()`),
)

// ---- Analysis ----

#let by-feed = bb.group-by(plots, "feed", plots: bb.count(), mean: bb.mean("growth"),
  sd: bb.sd("growth"), low: bb.ci-low("growth"), high: bb.ci-high("growth"))
#let mean-of = bb.col(by-feed, "feed").zip(bb.col(by-feed, "mean")).to-dict()

#let differ = bb.anova(plots, "growth", by: "feed")
// each pair of feeds, the first minus the second in the order of the levels; the text turns it round
#let pairs = bb.pairwise(plots, "growth", by: "feed")
#let (none-compost, none-liquid, feeds) = bb.rows(pairs)

// each feed is compared with the first of its levels, no feed
#let feed-only = bb.ols(plots, "growth", "feed")
#let site-only = bb.ols(plots, "growth", "water", "shade")
#let full = bb.ols(plots, "growth", "feed", "water", "shade")

// ---- Report ----

#let one = bb.number(digits: 1)
#let two = bb.number(digits: 2)

#let green = rgb("#2f6f3e")
#let colours = (None: luma(130), Compost: rgb("#b7791f"), Liquid: green)

#set document(title: "Does feeding make bamboo grow faster?", author: "Alex Anderson", date: none)
#set page(margin: (x: 2.4cm, y: 2.2cm), numbering: "1")
#set text(font: "Libertinus Serif", size: 10.5pt)
#set par(justify: true)
#show heading: set text(fill: green)
#show heading: set block(above: 1.3em, below: 0.7em)
#show figure.where(kind: table): set figure.caption(position: top)
#show figure.caption: set text(size: 0.9em)

#text(20pt, weight: "bold", fill: green)[Does feeding make bamboo grow faster?]
#v(-0.8em)
#text(fill: luma(90))[A #bb.nrow(plots)-plot trial, March to May 2026 · example report with made-up data]

#block(fill: green.lighten(90%), inset: 10pt, radius: 3pt, width: 100%)[
  *Yes.* Plots given liquid feed grew #one(mean-of.Liquid) cm a week and plots given compost
  #one(mean-of.Compost) cm, against #one(mean-of.None) cm without feed. The gain holds when
  water and shade are taken into account. The trial is too small to say which feed is better.
]

= Data

Each plot was given one of three treatments (no feed, compost or liquid feed) and measured
every two weeks. The field sheets reached us as a spreadsheet export:

#block(fill: luma(246), inset: 8pt, radius: 3pt, width: 100%,
  text(0.85em, raw(read("bamboo-trial.csv").split("\n").slice(0, 8).join("\n"))))

The file holds #bb.nrow(raw-data) readings. We removed #(bb.nrow(raw-data) - bb.nrow(unique))
that were entered twice, merged different spellings of the feeds, and corrected
#bb.nrow(bb.filter(unique, `height < 10`)) heights written in metres instead of centimetres.
Another #(bb.nrow(unique) - bb.nrow(readings)) have no height and are left out. That leaves
#bb.nrow(readings) readings of #bb.nrow(plots) plots. A plot's growth is the difference
between its first and last height, divided by the weeks between them.

= Growth by feed

#let over-time = bb.group-by(readings, "feed", "week", height: bb.mean("height"))
#figure(
  grid(columns: 2, column-gutter: 1.2em,
    lq.diagram(width: 6cm, height: 4.6cm, xlabel: [Week], ylabel: [Mean height (cm)],
      legend: (position: top + left),
      ..bb.split(over-time, "feed").map(((feed, t)) => lq.plot(
        ..bb.col(t, ("week", "height")), color: colours.at(feed), mark: "o", label: feed)),
    ),
    lq.diagram(width: 6cm, height: 4.6cm, xlabel: [Shade (%)], ylabel: [Growth (cm per week)],
      ..bb.split(plots, "feed").map(((feed, t)) => lq.scatter(
        ..bb.col(t, ("shade", "growth")), color: colours.at(feed), size: 6pt)),
    ),
  ),
  caption: [Mean height at each visit (left), and each plot's growth against its shade (right),
    in the same colours.],
) <charts>

Fed plots pulled ahead steadily (@charts). Growth differs between the three treatments
(@growth; #box($F(#differ.df-between, #differ.df-within) = #two(differ.statistic)$), #bb.p-value(differ.p-value)).
Compared in pairs, with p-values and intervals adjusted for the three comparisons, both feeds
did better than none (compost #bb.p-value(none-compost.p-value), liquid feed #bb.p-value(none-liquid.p-value)).
Which feed is better is not clear: liquid feed was ahead by
#one(-feeds.estimate) cm a week, with a 95% confidence interval from #one(-feeds.ci-high) to
#one(-feeds.ci-low) (#bb.p-value(feeds.p-value)).

#figure(
  bb.table(by-feed, digits: 1, bars: (mean: (align: left, fill: green.transparentize(65%))),
    labels: (feed: [Feed], plots: [Plots], mean: [Mean], sd: [SD], low: [from], high: [to]),
    header-groups: ("Growth (cm per week)": ("mean", "sd"), "95% CI": ("low", "high")),
    stroke: (x: none, y: 0.5pt + luma(190))),
  caption: [Growth by feed.],
) <growth>

= Taking water and shade into account

The plots also differed in how much water and shade they got. @models compares growth
explained by feed alone, by growing conditions alone, and by both. With both in the model,
compost adds #one(full.coef.at("feed: Compost")) cm a week and liquid feed #one(full.coef.at("feed: Liquid")) cm,
close to the estimates from feed alone. Ten percentage points more shade cost about
#one(-10 * full.coef.shade) cm a week, and ten litres more water a week added about
#one(10 * full.coef.water) cm a week. Feed, water and shade together explain
#bb.percent()(full.r2) of the variation in growth, against #bb.percent()(feed-only.r2) for feed alone.

#figure(
  bb.ols-table(feed-only, site-only, full, digits: 2,
    headers: ([Feed], [Conditions], [Both]),
    labels: (intercept: [Constant], "feed: Compost": [Compost], "feed: Liquid": [Liquid feed],
      water: [Water (litres per week)], shade: [Shade (%)]),
    stats: (n: [Plots], r2: $R^2$, adj-r2: [Adjusted $R^2$])),
  caption: [Growth in cm per week, by least squares. Feeds are compared with no feed.],
) <models>
