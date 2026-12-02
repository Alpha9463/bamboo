#set page(height: auto, margin: 5mm, fill: none)

// style thumbnail for light and dark theme
#let theme = sys.inputs.at("theme", default: "light")
#set text(white) if theme == "dark"

#set text(22pt)
#align(center)[*bamboo* \ #text(14pt)[_Bring Any Messy Bunch Of Observations_]]
