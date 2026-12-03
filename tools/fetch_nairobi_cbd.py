#!/usr/bin/env python3
"""Fetch real OpenStreetMap building footprints and roads for Nairobi CBD.

Coordinates are converted to local metres around the CBD. Missing building
heights are marked estimated; they are not claimed to be surveyed heights.
"""
import json
import math
import os
import time
import urllib.request
import urllib.parse

# Nairobi CBD starter tile: south, west, north, east (WGS84).
SOUTH, WEST, NORTH, EAST = -1.2950, 36.8080, -1.2700, 36.8350
CENTER_LAT = (SOUTH + NORTH) / 2
CENTER_LON = (WEST + EAST) / 2
R = 6378137.0

QUERY = f"""
[out:json][timeout:180];
(
  way["building"]({SOUTH},{WEST},{NORTH},{EAST});
  way["highway"]({SOUTH},{WEST},{NORTH},{EAST});
);
out body;
>;
out skel qt;
"""

ENDPOINTS = [
    "https://overpass-api.de/api/interpreter",
    "https://overpass.kumi.systems/api/interpreter",
    "https://overpass.private.coffee/api/interpreter",
]

def local_xy(lat, lon):
    x = math.radians(lon - CENTER_LON) * R * math.cos(math.radians(CENTER_LAT))
    z = -math.radians(lat - CENTER_LAT) * R
    return [round(x, 2), round(z, 2)]

def main():
    data = None
    error = None
    for endpoint in ENDPOINTS:
        try:
            req = urllib.request.Request(
                endpoint,
                data=urllib.parse.urlencode({"data": QUERY}).encode(),
                headers={
                    "User-Agent": "TEN-CITY/0.1 (OpenStreetMap data import)",
                    "Content-Type": "application/x-www-form-urlencoded",
                    "Accept": "application/json",
                },
            )
            with urllib.request.urlopen(req, timeout=210) as response:
                body = response.read().decode("utf-8").strip()
                if not body.startswith("{"):
                    raise ValueError(f"Overpass returned non-JSON response: {body[:160]!r}")
                data = json.loads(body)
            break
        except Exception as exc:
            error = exc
            time.sleep(2)
    if data is None:
        raise SystemExit(f"Could not retrieve OSM data from Overpass: {error}")

    nodes = {
        el["id"]: (el["lat"], el["lon"])
        for el in data.get("elements", [])
        if el["type"] == "node"
    }
    buildings, roads = [], []
    for el in data.get("elements", []):
        if el["type"] != "way":
            continue
        tags = el.get("tags", {})
        coords = [nodes[n] for n in el.get("nodes", []) if n in nodes]
        if len(coords) < 2:
            continue
        points = [local_xy(lat, lon) for lat, lon in coords]

        if "building" in tags and len(points) >= 4:
            if points[0] != points[-1]:
                points.append(points[0])
            levels = tags.get("building:levels")
            height = tags.get("height")
            estimated = not bool(height or levels)
            try:
                metres = float(height) if height else float(levels) * 3.2 if levels else 9.0
            except (TypeError, ValueError):
                metres, estimated = 9.0, True
            buildings.append({
                "osm_id": el["id"],
                "name": tags.get("name", ""),
                "building": tags.get("building", "yes"),
                "height_m": round(max(3.0, min(metres, 180.0)), 1),
                "height_estimated": estimated,
                "footprint_xz": points,
            })

        if "highway" in tags:
            highway = tags["highway"]
            widths = {
                "motorway": 14, "trunk": 12, "primary": 10,
                "secondary": 8, "tertiary": 7, "residential": 5,
                "unclassified": 5, "service": 3.5, "footway": 2,
                "pedestrian": 3, "living_street": 4,
            }
            roads.append({
                "osm_id": el["id"],
                "name": tags.get("name", ""),
                "highway": highway,
                "width_m": widths.get(highway, 4.0),
                "centerline_xz": points,
            })

    result = {
        "metadata": {
            "title": "TEN CITY - Nairobi CBD starter tile",
            "source": "© OpenStreetMap contributors",
            "license": "Open Database License (ODbL)",
            "attribution_url": "https://www.openstreetmap.org/copyright",
            "bbox_south_west_north_east": [SOUTH, WEST, NORTH, EAST],
            "local_origin_lat_lon": [CENTER_LAT, CENTER_LON],
            "coordinate_units": "metres; X east, Z south",
            "building_height_note": "Values marked height_estimated are placeholders, not verified building heights.",
        },
        "buildings": buildings,
        "roads": roads,
    }
    os.makedirs("generated", exist_ok=True)
    with open("generated/nairobi_cbd.json", "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    print(f"Saved {len(buildings)} buildings and {len(roads)} roads.")
    print("Output: generated/nairobi_cbd.json")

if __name__ == "__main__":
    main()
