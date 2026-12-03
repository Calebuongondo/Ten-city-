#!/usr/bin/env python3
"""Build a Nairobi CBD roads/buildings tile from Geofabrik's Kenya OSM extract.

The full country PBF is downloaded only on the GitHub Actions runner, then
clipped locally. No large binary extract is committed to this repository.
"""
import json
import math
import os
import subprocess
import urllib.request
from pathlib import Path

# Starter CBD tile: south, west, north, east (WGS84).
SOUTH, WEST, NORTH, EAST = -1.2950, 36.8080, -1.2700, 36.8350
CENTER_LAT = (SOUTH + NORTH) / 2
CENTER_LON = (WEST + EAST) / 2
R = 6378137.0
PBF_URL = "https://download.geofabrik.de/africa/kenya-latest.osm.pbf"

def run(*args):
    print("+", " ".join(map(str, args)), flush=True)
    subprocess.run(list(map(str, args)), check=True)

def download_pbf(path):
    request = urllib.request.Request(PBF_URL, headers={"User-Agent": "TEN-CITY/0.2 (OpenStreetMap data import)"})
    last_error = None
    for attempt in range(1, 4):
        try:
            print(f"Downloading Kenya OSM extract (attempt {attempt}/3)...", flush=True)
            with urllib.request.urlopen(request, timeout=180) as response, open(path, "wb") as out:
                while True:
                    chunk = response.read(1024 * 1024)
                    if not chunk:
                        break
                    out.write(chunk)
            if os.path.getsize(path) < 10_000_000:
                raise RuntimeError("Downloaded PBF is unexpectedly small.")
            print(f"Downloaded {os.path.getsize(path):,} bytes.", flush=True)
            return
        except Exception as exc:
            last_error = exc
            if os.path.exists(path):
                os.remove(path)
    raise RuntimeError(f"Could not download Geofabrik Kenya PBF: {last_error}")

def local_xy(lat, lon):
    x = math.radians(lon - CENTER_LON) * R * math.cos(math.radians(CENTER_LAT))
    z = -math.radians(lat - CENTER_LAT) * R
    return [round(x, 2), round(z, 2)]

def geometry_lines(geometry):
    if not geometry:
        return []
    kind, coords = geometry.get("type"), geometry.get("coordinates", [])
    if kind == "LineString":
        return [coords]
    if kind == "MultiLineString":
        return coords
    return []

def geometry_polygon(geometry):
    if not geometry:
        return None
    kind, coords = geometry.get("type"), geometry.get("coordinates", [])
    if kind == "Polygon" and coords:
        return coords[0]
    if kind == "MultiPolygon" and coords and coords[0]:
        return coords[0][0]
    return None

def main():
    work = Path("build/osm")
    work.mkdir(parents=True, exist_ok=True)
    kenya = work / "kenya-latest.osm.pbf"
    cbd = work / "nairobi-cbd.osm.pbf"
    filtered = work / "nairobi-cbd-filtered.osm.pbf"
    geojson = work / "nairobi-cbd.geojson"

    download_pbf(kenya)
    # Clip locally; complete_ways preserves roads/buildings crossing the tile edge.
    run("osmium", "extract", "--bbox", f"{WEST},{SOUTH},{EAST},{NORTH}",
        "--strategy=complete_ways", "-o", cbd, kenya)
    run("osmium", "tags-filter", cbd, "w/building", "r/building", "w/highway", "-o", filtered)
    run("osmium", "export", filtered, "-o", geojson)

    with open(geojson, encoding="utf-8") as f:
        source = json.load(f)

    buildings, roads = [], []
    widths = {"motorway": 14, "trunk": 12, "primary": 10, "secondary": 8,
              "tertiary": 7, "residential": 5, "unclassified": 5,
              "service": 3.5, "footway": 2, "pedestrian": 3, "living_street": 4}
    for feature in source.get("features", []):
        props = feature.get("properties") or {}
        tags = props.get("tags") or props
        geometry = feature.get("geometry") or {}
        osm_id = props.get("@id", props.get("id", ""))
        building = tags.get("building")
        if building:
            ring = geometry_polygon(geometry)
            if ring and len(ring) >= 4:
                points = [local_xy(lat, lon) for lon, lat in ring]
                if points[0] != points[-1]:
                    points.append(points[0])
                levels, height = tags.get("building:levels"), tags.get("height")
                estimated = not bool(height or levels)
                try:
                    metres = float(str(height).replace(" m", "")) if height else float(levels) * 3.2 if levels else 9.0
                except (TypeError, ValueError):
                    metres, estimated = 9.0, True
                buildings.append({
                    "osm_id": osm_id, "name": tags.get("name", ""),
                    "building": building, "height_m": round(max(3.0, min(metres, 180.0)), 1),
                    "height_estimated": estimated, "footprint_xz": points,
                })

        highway = tags.get("highway")
        if highway:
            for line in geometry_lines(geometry):
                if len(line) >= 2:
                    roads.append({
                        "osm_id": osm_id, "name": tags.get("name", ""),
                        "highway": highway, "width_m": widths.get(highway, 4.0),
                        "centerline_xz": [local_xy(lat, lon) for lon, lat in line],
                    })

    if not buildings and not roads:
        raise RuntimeError("No building or road features found; refusing to publish an empty tile.")

    result = {
        "metadata": {
            "title": "TEN CITY - Nairobi CBD starter tile",
            "source": "© OpenStreetMap contributors",
            "license": "Open Database License (ODbL)",
            "attribution_url": "https://www.openstreetmap.org/copyright",
            "extract_provider": "Geofabrik Kenya", "extract_url": PBF_URL,
            "bbox_south_west_north_east": [SOUTH, WEST, NORTH, EAST],
            "local_origin_lat_lon": [CENTER_LAT, CENTER_LON],
            "coordinate_units": "metres; X east, Z south",
            "building_height_note": "Values marked height_estimated are approximations, not verified building heights.",
        },
        "buildings": buildings, "roads": roads,
    }
    os.makedirs("generated", exist_ok=True)
    with open("generated/nairobi_cbd.json", "w", encoding="utf-8") as f:
        json.dump(result, f, ensure_ascii=False, separators=(",", ":"))
    print(f"SUCCESS: saved {len(buildings)} buildings and {len(roads)} road segments.")
    print("Output: generated/nairobi_cbd.json")

if __name__ == "__main__":
    main()
