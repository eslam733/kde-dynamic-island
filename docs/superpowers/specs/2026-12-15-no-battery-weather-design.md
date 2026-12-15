# Weather or date in the closed island when there is no battery

## Why
On a computer with no battery (a desktop PC or a virtual machine) the closed island hides
the battery and shows only the time, so desktops get a plainer island than laptops.

## What
- No battery: show the weather (icon and temperature, e.g. 🌤️ 18°) where the battery goes,
  in the same small grey text as the battery percentage.
- Weather off, or no reading yet: show the short date instead (e.g. "Mon 15"), in the
  island's language.
- Laptops: unchanged, the battery stays.
- A meeting or prayer countdown stays in the middle as today.
- No new setting. Turning weather off in the settings also removes it from the closed island.
- KDE (Plasma 5 and 6) and GNOME.

## Approaches
1. Weather, falling back to the date (chosen): the weather is already fetched every 30
   minutes for the open island, so it costs no extra network calls.
2. Only the date: always available, but less useful (the panel clock usually shows it).
3. A setting to choose what goes there: more to explain for a small gain; not now.

## How
- `islandStyle.js` (shared, also built into the GNOME extension) gets
  `idleSideInfo(batteryPercent, weatherText)` returning "battery", "weather" or "date",
  tested in `tests/island_style.test.mjs`.
- KDE: `IslandView.qml` idle layer shows weather or date when it says so.
- GNOME: `faces.js` IdleFace does the same; the weather comes from the open panel's
  day info, which already fetches it.
