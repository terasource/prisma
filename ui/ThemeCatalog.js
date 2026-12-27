.pragma library

// This static local catalog mirrors the reviewed data-only example files.
// No URLs, file loaders, commands, provider data or marketplace metadata.
// tests/theme_catalog.test.js checks exact parity with examples/themes.
const maximum = 6
const manifest = {
  "format": "prizma-theme-catalog",
  "version": 1,
  "packs": [
    {
      "format": "prizma-theme",
      "version": 1,
      "author": "Example author",
      "license": "MIT",
      "theme": {
        "id": "community.boreal",
        "name": "Boreal",
        "about": "Cool slate panels and sea-glass indicators",
        "levels": "ring",
        "cards": "solid",
        "tabs": "words",
        "start": "own",
        "figures": "bold",
        "switcherLight": false,
        "preset": -1,
        "ground": "#101c22",
        "bright": "#7ce7db",
        "card": "#213237",
        "raised": "#2f4248",
        "chip": "#3a5057",
        "pressed": "#435b62",
        "quiet": "#c0d1d5",
        "soft": "#e0edf0",
        "faint": "#a4bac1",
        "edge": "#407ce7db",
        "outer": 20,
        "inner": 12,
        "icons": {
          "tab": "line"
        },
        "settings": {
          "pace": 120,
          "dockOpacity": 95
        },
        "glass": {
          "cornerRoundness": 55,
          "glassTransparency": 4,
          "shadowStrength": 55,
          "glowStrength": 0,
          "rimThickness": 35,
          "rimTransparency": 65,
          "rimColor": 0,
          "blurBehind": 0,
          "widgetSpacing": 8
        }
      }
    },
    {
      "format": "prizma-theme",
      "version": 1,
      "author": "Example author",
      "license": "MIT",
      "theme": {
        "id": "community.copper-dusk",
        "name": "Copper Dusk",
        "about": "Boreal example variation: copper amber and warm graphite",
        "levels": "bar",
        "cards": "solid",
        "tabs": "fill",
        "start": "own",
        "figures": "light",
        "switcherLight": false,
        "preset": 1,
        "ground": "#19130f",
        "bright": "#ffc684",
        "card": "#2d241d",
        "raised": "#3c3025",
        "chip": "#493b2e",
        "pressed": "#554535",
        "quiet": "#e4d1ba",
        "soft": "#f9ead6",
        "faint": "#cbb49b",
        "edge": "#40ffc684",
        "outer": 22,
        "inner": 14,
        "icons": {
          "tab": "line"
        },
        "settings": {
          "pace": 95,
          "dockOpacity": 95
        },
        "glass": {
          "cornerRoundness": 70,
          "glassTransparency": 4,
          "shadowStrength": 48,
          "glowStrength": 0,
          "rimThickness": 28,
          "rimTransparency": 72,
          "rimColor": 0,
          "blurBehind": 0,
          "widgetSpacing": 8
        }
      }
    },
    {
      "format": "prizma-theme",
      "version": 1,
      "author": "Example author",
      "license": "MIT",
      "theme": {
        "id": "community.violet-night",
        "name": "Violet Night",
        "about": "Boreal example variation: violet ink and crisp facets",
        "levels": "ring",
        "cards": "cut",
        "tabs": "dot",
        "start": "own",
        "figures": "bold",
        "switcherLight": false,
        "preset": 0,
        "ground": "#111221",
        "bright": "#bcadff",
        "card": "#202237",
        "raised": "#2b2e46",
        "chip": "#353953",
        "pressed": "#414562",
        "quiet": "#d3d5ed",
        "soft": "#e9ebff",
        "faint": "#bfc4dd",
        "edge": "#40bcadff",
        "outer": 0,
        "inner": 4,
        "icons": {
          "tab": "line"
        },
        "settings": {
          "pace": 115,
          "dockOpacity": 100
        },
        "glass": {
          "cornerRoundness": 20,
          "glassTransparency": 0,
          "shadowStrength": 38,
          "glowStrength": 0,
          "rimThickness": 12,
          "rimTransparency": 80,
          "rimColor": 0,
          "blurBehind": 0,
          "widgetSpacing": 8
        }
      }
    }
  ]
}

function checked(input, validatePack) {
    const keys = ["format", "version", "packs"]
    if (!input || typeof input !== "object" || Array.isArray(input) || Object.keys(input).length !== keys.length
        || !keys.every(key => Object.prototype.hasOwnProperty.call(input,key)) || input.format !== "prizma-theme-catalog"
        || input.version !== 1 || !Array.isArray(input.packs) || !input.packs.length || input.packs.length > maximum
        || typeof validatePack !== "function") return []
    const seen = new Set(), result = []
    for (const pack of input.packs) {
        if (!validatePack(pack) || seen.has(pack.theme.id)) return []
        const encoded = JSON.stringify(pack)
        if (encoded.length + "Prizma/2 ".length > 8192) return []
        seen.add(pack.theme.id)
        result.push(JSON.parse(encoded))
    }
    return result
}
