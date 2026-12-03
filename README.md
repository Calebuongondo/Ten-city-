# TEN CITY — Real Nairobi Open-World Game

TEN CITY is a mobile-first Godot game project aiming to recreate Nairobi, Kenya as a navigable open world.

## Development approach

- Build the real city in manageable geographic tiles, starting with Nairobi CBD.
- Use OpenStreetMap (OSM) data for real road networks, building footprints, and mapped places.
- Add verified landmarks and custom 3D assets progressively; do not invent street layouts or label guessed buildings as real.
- Target Android performance from the beginning.

## Data and attribution

The planned base map source is OpenStreetMap. OSM data is available under the Open Database License (ODbL). Any distributed map-derived database or data must follow the ODbL and attribution requirements. Display an attribution such as: **© OpenStreetMap contributors** and link to https://www.openstreetmap.org/copyright.

OSM building heights and details are incomplete in some areas. Missing information must remain approximate or be researched before being presented as exact.

## Current status

- [x] Create the Godot project locally as `TEN CITY`.
- [ ] Upload the Godot project files to this repository.
- [ ] Prepare a Nairobi geographic data extraction workflow.
- [ ] Import the first verified Nairobi CBD tile into Godot.
- [ ] Add player movement, camera controls, and mobile UI.

## Important

This repository is the source-code home. Large map extracts and generated 3D tiles should be stored as workflow artifacts or suitable external assets, not committed as huge binary files.
