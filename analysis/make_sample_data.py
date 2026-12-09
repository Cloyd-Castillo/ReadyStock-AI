"""Synthetic ReadyStock data for the D5 notebook and the D7 demo.

Writes two files in data/ with the same JSON layout as the app's
Settings > Back Up (LocalStore.getBackup()):

- readystock_sample_backup.json        clean: 90 days of a household of 5
- readystock_sample_backup_dirty.json  the same with planted problems for
                                       the notebook's cleaning section

and the clean data again, compact, as the app's demo asset
(assets/demo/readystock_demo.json, D7).

Everything comes from a fixed NumPy seed, so running it again gives the same
files. The numbers are made up for teaching; the per-person daily needs are
placeholders until the cited NDRRMC values (plan item C2) are filled in.

Run from this folder:  .venv\\Scripts\\python make_sample_data.py
"""

from __future__ import annotations

import copy
import json
from dataclasses import dataclass, field
from datetime import datetime, timedelta, timezone
from pathlib import Path

import numpy as np

SEED = 20261205
DAYS = 90
HOUSEHOLD = 5
TARGET_DAYS = 3
PH = timezone(timedelta(hours=8))
START = datetime(2026, 9, 1, tzinfo=PH)  # day 0
NOW = START + timedelta(days=DAYS, hours=12)  # 2026-11-30 12:00 PH, "export time"
DISASTER = range(61, 68)  # 7 days, 2026-11-01 .. 2026-11-07: a typhoon week
MARKET_DAY = 5  # Saturday (Monday = 0): restocks happen on market days

OUT = Path(__file__).parent / "data"
# The same clean data, compact, bundled in the app for Settings > Load Demo Data.
DEMO_ASSET = Path(__file__).parent.parent / "assets" / "demo" / "readystock_demo.json"


@dataclass
class Item:
    name: str
    category: str
    unit: str
    priority: str
    icon: str
    start_qty: int
    rate: float  # household units per day on a normal day
    per_person_daily: float | None = None
    min_stock: int = 0
    created_day: int = 0
    disaster_factor: float = 1.0
    trend: tuple[float, float] | None = None  # rate multiplier at day 0 -> day 89
    step: tuple[int, float] | None = None  # from day d, rate x factor
    restock_to: int | None = None  # buy up to this on market day when low
    expiry_days: int | None = None  # days from NOW; negative = expired
    notes: str = ""
    history: list = field(default_factory=list)


ITEMS = [
    # name, category, unit, priority, icon, start, rate ...
    Item("Drinking Water", "Food", "Bottles", "Essential", "water", 60, 6.0,
         per_person_daily=3, min_stock=30, disaster_factor=2.0, restock_to=60,
         notes="1-liter bottles"),
    Item("Rice", "Food", "Packs", "Essential", "rice", 25, 1.2,
         per_person_daily=0.3, min_stock=6, step=(45, 1.4), disaster_factor=1.3,
         restock_to=25, notes="1 kg packs; relatives stay from mid-October"),
    Item("Canned Sardines", "Food", "Cans", "Essential", "default", 24, 1.0,
         per_person_daily=0.4, min_stock=8, disaster_factor=2.5, restock_to=24,
         expiry_days=400),
    Item("Instant Noodles", "Food", "Packs", "Important", "default", 20, 0.8,
         per_person_daily=0.3, min_stock=6, disaster_factor=2.5, restock_to=20,
         expiry_days=150),
    Item("Corned Beef", "Food", "Cans", "Important", "default", 12, 0.4,
         per_person_daily=0.2, min_stock=4, disaster_factor=2.0, restock_to=12,
         expiry_days=500),
    Item("Biscuits", "Food", "Packs", "Others", "default", 15, 0.7,
         min_stock=5, disaster_factor=2.0, restock_to=15, expiry_days=20),
    Item("Powdered Milk", "Food", "Packs", "Important", "default", 10, 0.3,
         per_person_daily=0.1, min_stock=3, restock_to=10, expiry_days=12,
         notes="near expiry: waste-risk example"),
    Item("3-in-1 Coffee", "Food", "Packs", "Others", "default", 40, 2.0,
         trend=(0.8, 1.6), min_stock=10, restock_to=40),
    Item("Paracetamol", "Medical", "Pieces", "Essential", "medical", 30, 0.25,
         per_person_daily=0.2, min_stock=10, disaster_factor=6.0, restock_to=30,
         expiry_days=300),
    Item("Oral Rehydration Salts", "Medical", "Packs", "Important", "medical",
         10, 0.05, min_stock=4, disaster_factor=8.0, expiry_days=-10,
         notes="expired: counts as none in readiness"),
    Item("First Aid Kit", "Medical", "Kits", "Essential", "medical", 1, 0.0,
         min_stock=1),
    Item("Bandages", "Medical", "Pieces", "Important", "medical", 20, 0.15,
         min_stock=5, disaster_factor=8.0, restock_to=20),
    Item("Alcohol 70%", "Medical", "Bottles", "Important", "medical", 4, 0.08,
         min_stock=1, restock_to=4),
    Item("Face Masks", "Medical", "Pieces", "Others", "medical", 50, 1.5,
         trend=(1.4, 0.4), min_stock=10, restock_to=50),
    Item("AA Batteries", "Tools", "Pieces", "Essential", "tools", 16, 0.2,
         per_person_daily=0.2, min_stock=8, disaster_factor=10.0, restock_to=16),
    Item("Candles", "Tools", "Pieces", "Important", "tools", 12, 0.05,
         min_stock=6, disaster_factor=40.0, restock_to=12),
    Item("Flashlight", "Tools", "Pieces", "Essential", "tools", 2, 0.0,
         min_stock=1),
    Item("Battery Radio", "Tools", "Pieces", "Important", "tools", 1, 0.0,
         min_stock=1),
    Item("Matches", "Tools", "Boxes", "Others", "tools", 5, 0.08,
         min_stock=2, disaster_factor=4.0, restock_to=5),
    Item("Go Bag", "Disaster Kit", "Kits", "Essential", "default", 1, 0.0,
         min_stock=1),
    Item("Whistle", "Disaster Kit", "Pieces", "Others", "default", 3, 0.0),
    Item("Emergency Blanket", "Disaster Kit", "Pieces", "Important", "default",
         5, 0.0, min_stock=5, disaster_factor=1.0),
    Item("Water Purification Tablets", "Disaster Kit", "Pieces", "Important",
         "water", 40, 0.0, min_stock=20, created_day=55, expiry_days=700,
         notes="bought before the typhoon"),
    Item("Bath Soap", "Others", "Pieces", "Important", "default", 10, 0.25,
         min_stock=3, restock_to=10),
    Item("Toilet Paper", "Others", "Pieces", "Important", "default", 12, 0.6,
         min_stock=4, disaster_factor=1.5, restock_to=12),
]
# Disaster-only use for items with no daily use.
DISASTER_ONLY = {"Water Purification Tablets": 3.0, "Emergency Blanket": 0.3}


def at(day: int, hour: float) -> datetime:
    return START + timedelta(days=day, hours=hour)


def iso(t: datetime) -> str:
    """Same format as the app: UTC, milliseconds, 'Z'."""
    return t.astimezone(timezone.utc).isoformat(timespec="milliseconds").replace(
        "+00:00", "Z")


def daily_rate(item: Item, day: int) -> float:
    rate = item.rate
    if item.trend:
        a, b = item.trend
        rate *= a + (b - a) * day / (DAYS - 1)
    if item.step and day >= item.step[0]:
        rate *= item.step[1]
    if day in DISASTER:
        rate = rate * item.disaster_factor + DISASTER_ONLY.get(item.name, 0.0)
    return rate


def simulate(rng: np.random.Generator) -> list[tuple]:
    """Events as (time, item index, type, amount, source)."""
    events = []
    for i, item in enumerate(ITEMS):
        qty = item.start_qty
        events.append((at(item.created_day, 5.5 + rng.uniform(0, 0.4)), i, "added",
                       qty, "create"))
        for day in range(item.created_day, DAYS):
            # Restock early on market days (before the day's use) when below twice min stock.
            weekday = at(day, 0).weekday()
            if (item.restock_to and weekday == MARKET_DAY
                    and qty < 2 * max(item.min_stock, 1)
                    and day not in DISASTER):
                buy = item.restock_to - qty
                if buy > 0:
                    events.append((at(day, 6 + rng.uniform(0, 0.4)), i, "added",
                                   buy, "adjust"))
                    qty += buy
            used = int(rng.poisson(daily_rate(item, day)))
            used = min(used, qty)
            if used == 0:
                continue
            # One to three deductions spread over the day.
            parts = min(used, int(rng.integers(1, 4)))
            cuts = np.sort(rng.choice(np.arange(1, used), parts - 1,
                                      replace=False)) if parts > 1 else []
            amounts = np.diff(np.concatenate(([0], cuts, [used]))).astype(int)
            hours = np.sort(rng.uniform(6.5, 21.5, parts))
            for amount, hour in zip(amounts, hours):
                events.append((at(day, hour), i, "used", int(amount), "adjust"))
            qty -= used
            # One count correction through Edit (source "edit"): a recount,
            # not consumption, so the forecast must leave it out.
            if day == 80 and item.name in {"Rice", "Toilet Paper"} and qty > 0:
                events.append((at(day, 22.5), i, "used", 1, "edit"))
                qty -= 1
    events.sort(key=lambda e: e[0])
    return events


def hex_uid(rng: np.random.Generator) -> str:
    return "".join(f"{b:02x}" for b in rng.integers(0, 256, 16))


def build(rng: np.random.Generator) -> dict:
    events = simulate(rng)
    supplies = []
    for i, item in enumerate(ITEMS):
        expiry = None
        if item.expiry_days is not None:
            expiry = (NOW + timedelta(days=item.expiry_days)).date().isoformat()
        supplies.append({
            "id": i + 1,
            "uid": hex_uid(rng),
            "name": item.name,
            "category": item.category,
            "quantity": 0,  # set from the history below
            "unit": item.unit,
            "priority": item.priority,
            "icon": item.icon,
            "min_stock": item.min_stock,
            "per_person_daily": item.per_person_daily,
            "expiry_date": expiry,
            "notes": item.notes,
            "sample": False,
            "created_at": None,
            "updated_at": None,
            "dirty": True,
        })

    history = []
    for n, (t, i, kind, amount, source) in enumerate(events, start=1):
        s = supplies[i]
        s["quantity"] += amount if kind == "added" else -amount
        assert s["quantity"] >= 0, s["name"]
        s["created_at"] = s["created_at"] or iso(t)
        s["updated_at"] = iso(t)
        unit = s["unit"]
        verb = "Added" if kind == "added" else "Used"
        history.append({
            "id": n,
            "uid": hex_uid(rng),
            "supply_id": s["id"],
            "supply_uid": s["uid"],
            "synced": False,
            "supply_name": s["name"],
            "type": kind,
            "amount": amount,
            "unit": unit,
            "title": f"{verb} {amount} {unit} of {s['name']}",
            "source": source,
            "created_at": iso(t),
        })

    return {
        "version": 1,
        "exported_at": iso(NOW),
        "settings": {
            "notifications_enabled": True,
            "language": "English",
            "household_size": HOUSEHOLD,
            "target_days": TARGET_DAYS,
            "disaster_mode": False,
            "tutorial_version_done": 3,
            "region": "NCR",
        },
        "supplies": supplies,
        "usage_history": history,
        "notifications": [],
        "shopping_list": [],
    }


def make_dirty(clean: dict, rng: np.random.Generator) -> tuple[dict, list]:
    """A copy with the problems from plan Section 9, and a log of what was
    planted (so the notebook can check its cleaning found them)."""
    dirty = copy.deepcopy(clean)
    rows = dirty["usage_history"]
    used = [r for r in rows if r["type"] == "used" and r["source"] == "adjust"]
    picks = rng.choice(len(used), 12, replace=False)
    planted = []

    # Missing amounts (2) and a deleted item's rows (supply_id null) (2).
    for k in picks[0:2]:
        planted.append(("missing_amount", used[k]["id"]))
        used[k]["amount"] = None
    for k in picks[2:4]:
        planted.append(("missing_supply_id", used[k]["id"]))
        used[k]["supply_id"] = None
    # Wrong date formats (3): impossible month, slashes, text.
    bad_dates = ["2026/13/05 08:00", "11/03/2026", "yesterday"]
    for k, text in zip(picks[4:7], bad_dates):
        planted.append(("bad_date", used[k]["id"]))
        used[k]["created_at"] = text
    # Typing mistakes: 10x the real amount (3).
    for k in picks[7:10]:
        planted.append(("typo_10x", used[k]["id"]))
        used[k]["amount"] = used[k]["amount"] * 10
    # Exact duplicate rows (2).
    for k in picks[10:12]:
        planted.append(("duplicate", used[k]["id"]))
        rows.append(copy.deepcopy(used[k]))
    rows.sort(key=lambda r: r["id"])
    return dirty, planted


def main() -> None:
    rng = np.random.default_rng(SEED)
    clean = build(rng)
    dirty, planted = make_dirty(clean, rng)
    OUT.mkdir(exist_ok=True)
    (OUT / "readystock_sample_backup.json").write_text(
        json.dumps(clean, indent=1), encoding="utf-8")
    DEMO_ASSET.parent.mkdir(parents=True, exist_ok=True)
    DEMO_ASSET.write_text(json.dumps(clean, separators=(",", ":")), encoding="utf-8")
    (OUT / "readystock_sample_backup_dirty.json").write_text(
        json.dumps(dirty, indent=1), encoding="utf-8")
    (OUT / "dirty_rows_planted.json").write_text(
        json.dumps([{"problem": p, "id": i} for p, i in planted], indent=1),
        encoding="utf-8")
    n = len(clean["usage_history"])
    print(f"{len(clean['supplies'])} supplies, {n} history rows, "
          f"{len(planted)} planted problems")


if __name__ == "__main__":
    main()
