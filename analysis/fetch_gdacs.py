"""Download tropical cyclone (TC) events from the GDACS public API into a CSV.

GDACS (Global Disaster Alert and Coordination System, a UN/European Commission
service) has a free JSON API with no key. ReadyStock's typhoon alerts read the
same endpoint (lib/data/typhoon.dart). This script pulls whole years of events
so the notebook gdacs_typhoon_analysis.ipynb can work offline.

Usage (from analysis/):
    .venv\\Scripts\\python fetch_gdacs.py            # 2012-2025
    .venv\\Scripts\\python fetch_gdacs.py 2015 2020  # a custom range

Writes data/gdacs_tc_events.csv, data/gdacs_ph_wind_zones.json (the wind-zone
polygons of storms that GDACS lists as affecting the Philippines) and
data/gdacs_fetch_info.json.
Only the Python standard library is used.
"""

from __future__ import annotations

import csv
import json
import sys
import time
import urllib.error
import urllib.parse
import urllib.request
from datetime import datetime, timezone
from pathlib import Path

ENDPOINT = "https://www.gdacs.org/gdacsapi/api/events/geteventlist/SEARCH"
GEOMETRY_ENDPOINT = "https://www.gdacs.org/gdacsapi/api/polygons/getgeometry"
PAGE_SIZE = 100
TIMEOUT_S = 60
FIRST_FULL_YEAR = 2012  # GDACS TC data is sparse before this
LAST_FULL_YEAR = 2025

HERE = Path(__file__).resolve().parent
OUT_CSV = HERE / "data" / "gdacs_tc_events.csv"
OUT_ZONES = HERE / "data" / "gdacs_ph_wind_zones.json"
OUT_INFO = HERE / "data" / "gdacs_fetch_info.json"

COLUMNS = [
    "eventid",
    "episodeid",
    "eventname",
    "alertlevel",
    "alertscore",
    "fromdate",
    "todate",
    "country",
    "iso3",
    "affected_iso3",
    "source",
    "max_wind_kmh",
    "severitytext",
    "lon",
    "lat",
]


def page_url(year: int, page: int) -> str:
    query = {
        "eventlist": "TC",
        "alertlevel": "Green;Orange;Red",
        "fromDate": f"{year}-01-01",
        "toDate": f"{year}-12-31",
        "pageSize": str(PAGE_SIZE),
        "pageNumber": str(page),
    }
    return f"{ENDPOINT}?{urllib.parse.urlencode(query, safe=';')}"


def get_json(url: str, what: str) -> dict | None:
    """GET a GDACS URL. None for 204 No Content or an empty body."""
    request = urllib.request.Request(url, headers={"User-Agent": "readystock-analysis"})
    try:
        with urllib.request.urlopen(request, timeout=TIMEOUT_S) as response:
            if response.status == 204:
                return None
            body = response.read().decode("utf-8")
    except urllib.error.URLError as e:
        raise RuntimeError(f"GDACS request failed for {what}: {e}") from e
    return json.loads(body) if body.strip() else None


def fetch_page(year: int, page: int) -> list[dict]:
    """One page of events. An empty list means there are no more pages."""
    data = get_json(page_url(year, page), f"{year} page {page}")
    if data is None:
        return []
    features = data.get("features")
    if not isinstance(features, list):
        raise RuntimeError(f"GDACS response for {year} page {page} has no features list")
    return features


def fetch_year(year: int) -> list[dict]:
    features: list[dict] = []
    page = 1
    while True:
        batch = fetch_page(year, page)
        features.extend(batch)
        if len(batch) < PAGE_SIZE:
            return features
        page += 1
        time.sleep(1)  # be polite to a free public service


def to_row(feature: dict) -> dict | None:
    p = feature.get("properties") or {}
    if p.get("eventtype") != "TC":
        return None
    coords = (feature.get("geometry") or {}).get("coordinates") or [None, None]
    severity = p.get("severitydata") or {}
    affected = p.get("affectedcountries") or []
    return {
        "eventid": p.get("eventid"),
        "episodeid": p.get("episodeid"),
        "eventname": p.get("eventname"),
        "alertlevel": p.get("alertlevel"),
        "alertscore": p.get("alertscore"),
        "fromdate": p.get("fromdate"),
        "todate": p.get("todate"),
        "country": p.get("country"),
        "iso3": p.get("iso3"),
        "affected_iso3": ";".join(
            c["iso3"] for c in affected if isinstance(c, dict) and isinstance(c.get("iso3"), str)
        ),
        "source": p.get("source"),
        "max_wind_kmh": severity.get("severity"),
        "severitytext": severity.get("severitytext"),
        "lon": coords[0],
        "lat": coords[1],
    }


def affects_philippines(row: dict) -> bool:
    return "PHL" in (row["iso3"] or "") or "PHL" in (row["affected_iso3"] or "")


def round_ring(ring: list) -> list:
    return [[round(x, 2), round(y, 2)] for x, y, *_ in ring]


def fetch_wind_zones(row: dict) -> dict:
    """Outer rings of the event's Green/Orange/Red wind-zone polygons."""
    query = urllib.parse.urlencode(
        {"eventtype": "TC", "eventid": row["eventid"], "episodeid": row["episodeid"]}
    )
    data = get_json(f"{GEOMETRY_ENDPOINT}?{query}", f"geometry of {row['eventname']}") or {}
    zones: dict[str, list] = {}
    for feature in data.get("features") or []:
        cls = (feature.get("properties") or {}).get("Class", "")
        geometry = feature.get("geometry") or {}
        if cls not in ("Poly_Green", "Poly_Orange", "Poly_Red"):
            continue
        if geometry.get("type") == "Polygon":
            polygons = [geometry["coordinates"]]
        elif geometry.get("type") == "MultiPolygon":
            polygons = geometry["coordinates"]
        else:
            continue
        level = cls.removeprefix("Poly_")
        zones.setdefault(level, []).extend(round_ring(poly[0]) for poly in polygons if poly)
    return {"eventid": row["eventid"], "eventname": row["eventname"], "zones": zones}


def main(first: int, last: int) -> None:
    rows: list[dict] = []
    for year in range(first, last + 1):
        features = fetch_year(year)
        year_rows = [r for r in (to_row(f) for f in features) if r]
        print(f"{year}: {len(year_rows)} events")
        rows.extend(year_rows)
        time.sleep(1)

    OUT_CSV.parent.mkdir(exist_ok=True)
    with OUT_CSV.open("w", newline="", encoding="utf-8") as f:
        writer = csv.DictWriter(f, fieldnames=COLUMNS)
        writer.writeheader()
        writer.writerows(rows)

    ph_rows = {r["eventid"]: r for r in rows if affects_philippines(r)}  # one per event
    zones = []
    for row in ph_rows.values():
        zones.append(fetch_wind_zones(row))
        time.sleep(1)
    OUT_ZONES.write_text(json.dumps(zones, separators=(",", ":")) + "\n", encoding="utf-8")
    print(f"Wrote wind zones of {len(zones)} Philippine storms to {OUT_ZONES.relative_to(HERE)}")

    info = {
        "endpoint": ENDPOINT,
        "years": [first, last],
        "rows": len(rows),
        "philippine_storms_with_zones": len(zones),
        "fetched_utc": datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ"),
    }
    OUT_INFO.write_text(json.dumps(info, indent=2) + "\n", encoding="utf-8")
    print(f"Wrote {len(rows)} rows to {OUT_CSV.relative_to(HERE)}")


if __name__ == "__main__":
    args = [int(a) for a in sys.argv[1:3]]
    first_year = args[0] if args else FIRST_FULL_YEAR
    last_year = args[1] if len(args) > 1 else LAST_FULL_YEAR
    main(first_year, last_year)
