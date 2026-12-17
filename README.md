<p align="center"><img src="assets/logo/readystock_logo.png" alt="ReadyStock logo" width="360"></p>

# ReadyStock AI

> **AI Final Project:** integrating Artificial Intelligence algorithms into **ReadyStock**, a household emergency-supply tracker (3rd-year Application Development final project, Flutter, fully offline).

This repository is a fork of the 3rd-year team's ReadyStock app ([heeyzelnut/ReadyStock](https://github.com/heeyzelnut/ReadyStock)). It adds **three AI algorithms** to the existing app. It does not build a new app.

| # | Algorithm | AI family | Where it lives in the app | What it does |
|---|---|---|---|---|
| 1 | **Linear regression** (ordinary least squares), with a moving-average fallback | Machine learning / time-series forecasting | *Item Details → Usage Forecast*, *Readiness*, *Notifications* | Learns how fast the household uses each item and predicts how many **days of supply are left**. Warns before an item runs out or expires unused |
| 2 | **Uniform-cost search** (compared with breadth-first search) | Search / problem solving | *Readiness → Disaster Mode → ration plan* | "Relief arrives in H days": finds the daily water and food rations that **last until relief with the least hardship** |
| 3 | **Z-score anomaly detection** | Statistical anomaly detection | *Item Details → Add / Deduct Stock* | Spots amounts that are far from the household's usual use (typing slips such as 60 instead of 6) and asks the user to confirm |

All three are written **from scratch in plain Dart** (no ML, statistics or search libraries). They run **on the phone, offline**, with no server, account or API key.

> **Same app, two projects.** This repository and the Data Science repository, [fettiwaa/ReadyStock-DS](https://github.com/fettiwaa/ReadyStock-DS) (real typhoon data from the GDACS API), contain the **same app code and the same APK**. Only the README and the files in `analysis/` differ. The app's full documentation (all features, install, Family Sync setup) is in [APP_README.md](APP_README.md).

---

## Table of contents

1. [Team](#1-team)
2. [Problem and motivation](#2-problem-and-motivation)
3. [Algorithm 1: Linear regression usage forecast](#3-algorithm-1-linear-regression-usage-forecast)
4. [Algorithm 2: Uniform-cost search ration planner](#4-algorithm-2-uniform-cost-search-ration-planner)
5. [Algorithm 3: Z-score unusual amount check](#5-algorithm-3-z-score-unusual-amount-check)
6. [Implementation, integration and workflow](#6-implementation-integration-and-workflow)
7. [How to run (app and scripts)](#7-how-to-run-app-and-scripts)
8. [Results](#8-results)
9. [Testing and verification](#9-testing-and-verification)
10. [Limitations and future work](#10-limitations-and-future-work)
11. [References](#11-references)

---

## 1. Team

| | |
|---|---|
| Team | **SSNA** |
| Members | Jaycee Andal, Cloyd Castillo, Paul Andrew Macatangay, Josh Medina |
| Course | CS 4102 |
| Partner project | ReadyStock by **Team Druzhna** (3rd Year, CS 3104): Aguilar, Azelle Ann; Cobales, Jade Ann; Vinluan, Joshua Philip; Fabellar, Frances Iroll. [heeyzelnut/ReadyStock](https://github.com/heeyzelnut/ReadyStock) |
| Data Science Final Project | [fettiwaa/ReadyStock-DS](https://github.com/fettiwaa/ReadyStock-DS) |
| Video | [Watch the video presentation](https://drive.google.com/file/d/1Ht_wzIhCpm-F46ZvmPpNt7-k_ksyf8lK/view?usp=sharing) |

## 2. Problem and motivation

The Philippines is hit by typhoons every year. When a storm cuts roads, power and stores, a household lives on what it has at home. The original ReadyStock app records supplies and warns when an item is low, out of stock or near expiry, but it cannot answer the questions a family actually asks before and during a storm:

- *How many days will our rice and water last at the rate we use them?*
- *Are we ready for our whole household for the number of days we are preparing for?*
- *Relief is 5 days away. How much can we use each day so it lasts?*
- *Did I just type 60 instead of 6?*

Answering these needs the app to **learn from the household's own usage history**, **search for the best plan**, and **detect unusual entries**. That is what the three algorithms add.

## 3. Algorithm 1: Linear regression usage forecast

**Code:** [`lib/data/forecast.dart`](lib/data/forecast.dart) (regression), [`lib/data/insights.dart`](lib/data/insights.dart) (moving average and the formulas that use the forecast)

### How it works

1. For each item, take the usage (stock deductions) of the **last 30 days** and build the **cumulative** units used per day, `c(t)`, for day `t = 0, 1, 2, …`.
2. Fit a straight line `c(t) = b0 + b1·t` by **ordinary least squares**, in closed form:

        b1 = Σ (t − t̄)(c − c̄) / Σ (t − t̄)²        b0 = c̄ − b1·t̄

3. The slope `b1` is the learned **usage rate** (units per day), never below 0.
4. **Fallback:** with fewer than **10 distinct days** of use in the window, the line is not trusted. The app uses a **7-day moving average** instead (`units used in the last 7 days / 7`, or over fewer days for a new item).
5. **Days left** = `quantity / rate`.

Fitting the *cumulative* total, instead of the daily amounts, smooths out days with zero use: an item used every other day still gives a straight line.

### Workflow

```mermaid
flowchart TD
    A["User taps Deduct Stock"] --> B["Usage event saved<br/>(item, amount, date)"]
    B --> C{"10 or more days with use<br/>in the last 30 days?"}
    C -- yes --> D["Linear regression on<br/>cumulative usage<br/>rate = slope b1"]
    C -- no --> E["7-day moving average<br/>rate = units used / days"]
    D --> F["Days left = quantity / rate"]
    E --> F
    F --> G["Item Details:<br/>Average Use, Days Left"]
    F --> H{"Days left below 3?"}
    H -- yes --> I["Notification:<br/>may run out soon"]
    F --> J["Waste risk, urgency,<br/>readiness score"]
    J --> K["Readiness screen<br/>and shopping list"]
```

### What the forecast drives

| Output | Formula | Shown in |
|---|---|---|
| Days left | `D = q / r` | Item Details → Usage Forecast |
| "May run out soon" | `D < 3` days (threshold chosen from data, see [Results](#8-results)) | Notifications, Readiness → Most Urgent |
| Waste risk ("use first") | `W = max(0, q − r·E)`, `E` = days to expiry | Notifications, Readiness → Use First |
| Readiness score | `S = 100 · Σ w·min(1, q/R) / Σ w`, `R = n·u·T` | Readiness (warning below 70) |
| Urgency ranking | `U = w · max(0, 1 − D/T)` | Readiness → Most Urgent |

`q` = quantity, `r` = usage rate, `n` = household size, `u` = daily need per person, `T` = days to prepare for, `w` = priority weight (Essential 3, Important 2, Others 1).

<img src="screenshots/ai/forecast.png" width="230" alt="Item details with the usage forecast"> <img src="screenshots/ai/notifications.png" width="230" alt="Forecast-based notifications"> <img src="analysis/output/fig2_rice_regression.png" width="420" alt="Regression line fitted to cumulative rice usage">

## 4. Algorithm 2: Uniform-cost search ration planner

**Code:** [`lib/data/ration_planner.dart`](lib/data/ration_planner.dart)

When **Disaster Mode** is on, the user enters how many days until relief arrives (`H`). The app treats the ration plan as a **search problem**:

| Part | Definition |
|---|---|
| State | `(d, Lw, Lf)`: day `d`, and the total water and food rations given so far, in quarter rations |
| Initial state | `(0, 0, 0)` |
| Actions | Each day, a ration level for water and for food: **100%, 75% or 50%** |
| Transition | `(d + 1, Lw + lw, Lf + lf)` |
| Constraint | Every item must last: `q − n·u·L/4 ≥ 0` for its group (impossible moves are removed) |
| Goal test | `d = H` |
| Step cost | `3·(1 − water level) + 2·(1 − food level)`: cutting water counts as more hardship than cutting food |

**Uniform-cost search** expands the path with the lowest total cost first (a priority queue ordered by cost, the same idea as Dijkstra's algorithm). The first goal it takes out of the queue is therefore the **plan with the least hardship**. Consecutive days with the same rations are grouped ("Day 2–5"). If no plan reaches day `H`, the app lists the items to restock.

### Workflow

```mermaid
flowchart TD
    A["Disaster Mode on,<br/>relief in H days"] --> B["Items with a daily need,<br/>grouped into water and food"]
    B --> C["Put the start state<br/>(day 0) in a priority queue"]
    C --> D["Take the cheapest state<br/>from the queue"]
    D --> E{"Day = H?"}
    E -- yes --> F["Plan found:<br/>least total hardship"]
    E -- no --> G["Try 100%, 75%, 50%<br/>for water and for food"]
    G --> H{"Does every item<br/>still last?"}
    H -- yes --> I["Add the next state with<br/>cost + hardship"]
    H -- no --> J["Drop that move"]
    I --> D
    D -- "queue is empty" --> K["No plan:<br/>list items to restock"]
```

**Why not breadth-first search?** Every goal is at the same depth `H`, so BFS returns whichever plan it happens to generate first, which depends on the order it tries actions. UCS always returns the cheapest plan (see [Results](#8-results)).

<img src="screenshots/ai/ration_plan.png" width="230" alt="Disaster Mode ration plan"> <img src="screenshots/ai/readiness.png" width="230" alt="Readiness screen">

## 5. Algorithm 3: Z-score unusual amount check

**Code:** [`lib/data/insights.dart`](lib/data/insights.dart) (`zScore`, `isUnusualAmount`), used in [`lib/data/store.dart`](lib/data/store.dart)

Before saving an Add or Deduct Stock entry `x`, the app compares it with that item's past amounts:

    z = (x − mean) / sd        (population standard deviation)

With at least **5 past amounts**, an entry with **|z| > 3** opens an "Unusual amount" dialog asking the user to confirm. The cutoff of 3 was chosen from data (see [Results](#8-results)): at 2 the app questioned too many normal entries.

### Workflow

```mermaid
flowchart TD
    A["User enters an Add or<br/>Deduct amount x"] --> B{"5 or more past amounts<br/>for this item?"}
    B -- no --> F["Save the entry"]
    B -- yes --> C["z = (x - mean) / sd"]
    C --> D{"abs(z) above 3?"}
    D -- no --> F
    D -- yes --> E["Dialog: Unusual amount.<br/>Continue?"]
    E -- Continue --> F
    E -- Cancel --> G["Nothing is saved"]
```

<img src="screenshots/ai/unusual_amount.png" width="230" alt="Unusual amount dialog">

## 6. Implementation, integration and workflow

The algorithms are added to the app's existing layers. No screen calls an algorithm directly.

```
Screens (lib/screens/, lib/main.dart)
   │  ApiService.instance  (lib/api/api_service.dart)
   ▼
LocalStore (lib/data/store.dart)  ── reads supplies, usage history, settings
   │
   ├── forecast.dart        linear regression (+ moving-average fallback)
   ├── insights.dart        days left, waste risk, readiness, urgency, z-score
   ├── ration_planner.dart  uniform-cost search
   └── typhoon.dart         typhoon alerts (GDACS API; see below)
```

| File | Role |
|---|---|
| [`lib/data/forecast.dart`](lib/data/forecast.dart) | Least-squares fit, cumulative usage, regression rate with fallback, MAE |
| [`lib/data/insights.dart`](lib/data/insights.dart) | Pure formulas: moving average, days left, waste risk, readiness score, urgency, z-score |
| [`lib/data/ration_planner.dart`](lib/data/ration_planner.dart) | Uniform-cost search over ration plans |
| [`lib/data/store.dart`](lib/data/store.dart) | Connects the algorithms to the app's data (`forecastDailyUsage`, `isUnusualAmount`, `planRations`) and writes the notifications |
| [`lib/screens/readiness_screen.dart`](lib/screens/readiness_screen.dart) | New Readiness screen: score, Disaster Mode, ration plan, Most Urgent, Shopping List, Use First |
| [`lib/screens/item_details_screen.dart`](lib/screens/item_details_screen.dart) | Usage Forecast card and the unusual-amount dialog |
| [`lib/screens/settings_screen.dart`](lib/screens/settings_screen.dart) | Household size, days to prepare for, Disaster Mode, region, Load Demo Data |
| [`lib/data/store_demo.dart`](lib/data/store_demo.dart) | Settings → Load Demo Data: 90 days of sample usage so the forecasts work right away in a demo |

Pure algorithm files have no Flutter imports and no clock of their own, so each one is tested directly.

**Supporting features** (not AI algorithms, but built on their results):
- **Shopping list** on the Readiness screen: items the household is short of are added automatically with how many to buy.
- **Typhoon alerts** ([`lib/data/typhoon.dart`](lib/data/typhoon.dart)): checks the public **GDACS** API at most once an hour and notifies the user about storms within 500 km of their region (haversine distance) or Orange/Red storms affecting the Philippines. The alert includes the current readiness score. This reuses the API analyzed in the Data Science project.

The app also has features that are **not part of the AI project**: English/Filipino, a first-run tutorial with Help & Guide, and the optional Family Sync server (`readystock-backend/`). They are described in [APP_README.md](APP_README.md).

### User flow

1. Settings → set household size, days to prepare for, and region. (For a demo: Settings → **Load Demo Data**.)
2. Add supplies with a priority, expiry date and **daily need per person** for key items.
3. Tap **Deduct Stock** whenever an item is used. The app learns the usage rate.
4. Item Details shows **Average Use** and **Days Left**. Notifications warn before items run out or expire unused.
5. Dashboard → **Readiness**: score, most urgent items, shopping list.
6. In an emergency, turn on **Disaster Mode**, set the days until relief, and follow the **ration plan**.

## 7. How to run (app and scripts)

### Download

Get the ready-made APK from the
[v1.0.0 release](https://github.com/Cloyd-Castillo/ReadyStock-AI/releases/tag/v1.0.0)
(`ReadyStock-v1.0.0.apk`, the same file as the Data Science release). Open it on an Android phone and allow "install from
unknown sources" when asked. It is a demo build signed with a debug key. For a quick
demo, open Settings → **Load Demo Data**.

### App (from source)

Needs the Flutter SDK (stable).

    flutter pub get
    flutter run                      # an emulator or a USB-connected Android phone
    flutter build apk --release      # APK at build/app/outputs/flutter-apk/app-release.apk

### Tests

    flutter test
    flutter analyze

### Evaluation notebook (Python)

[`analysis/`](analysis/) re-implements the algorithms in Python, tests them on 90 days of synthetic household data, and picks the thresholds. Needs Python 3.13 (for example through [uv](https://docs.astral.sh/uv/)):

    cd analysis
    uv venv .venv --python 3.13
    uv pip install --python .venv -r requirements.txt
    .venv\Scripts\python make_sample_data.py
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace readystock_analysis.ipynb

See [`analysis/README.md`](analysis/README.md) for the files.

## 8. Results

From [`analysis/readystock_analysis.ipynb`](analysis/readystock_analysis.ipynb), on synthetic data: a household of 5 over 90 days, with a typhoon week of higher use. Full tables are in [`analysis/output/`](analysis/output/).

### Forecast accuracy (Algorithm 1)

Rolling evaluation over 8 test weeks: each model learns from the days before a cutoff and predicts the units used over the next 7 days. Score: mean absolute error (MAE), in units, lower is better.

| Test week | Moving average | **Linear regression** | Regression better in |
|---|---|---|---|
| Normal (61 item-weeks) | 3.29 | **2.76** | 61% of item-weeks |
| Typhoon week (18 item-weeks) | 3.42 | **2.98** | 72% of item-weeks |

The regression is more accurate overall, which supports using it once an item has at least 10 days of use. The moving average still won for items with irregular use (Paracetamol, Face Masks).

**"May run out soon" threshold.** 3 days gave the best balance of catching real run-outs and avoiding false warnings:

| Threshold | Recall | Precision | F-score |
|---|---|---|---|
| 2 days | 0.42 | 0.86 | 0.567 |
| **3 days (app)** | **0.62** | **0.72** | **0.667** |
| 4 days | 0.73 | 0.55 | 0.629 |

### Ration planner (Algorithm 2): UCS vs BFS

Demo household of 5. Cost = total hardship (lower is better).

| Relief in | UCS cost | UCS nodes expanded | BFS cost (100% tried first) | BFS cost (50% tried first) |
|---|---|---|---|---|
| 3 days | **0.0** | 3 | 0.0 | 7.5 |
| 4 days | **3.0** | 45 | 3.0 | 10.0 |
| 5 days | **6.0** | 98 | 6.0 | 12.5 |
| 6 days | **9.0** | 142 | 9.0 | 15.0 |
| 7 days | no plan | 175 | no plan | no plan |

UCS always returns the cheapest plan. BFS matches it only when the action order happens to favour full rations; with 50% tried first, it returns plans with up to 7.5 more hardship. At 7 days no plan exists, and the app lists what to restock.

### Unusual amount check (Algorithm 3)

| Cutoff | False alarms on normal entries | Planted 10× slips caught | 5× slips caught | 2× slips caught |
|---|---|---|---|---|
| \|z\| > 2 | 9.5% | 3 of 3 | 93% | 45% |
| \|z\| > 2.5 | 5.1% | 3 of 3 | 92% | 31% |
| **\|z\| > 3 (app)** | **3.2%** | **3 of 3** | **89%** | 23% |

At 2 the app would question about 1 in 10 normal entries; at 3, about 1 in 30, while still catching the large typing slips.

## 9. Testing and verification

`flutter test`: **259 tests, all passing.** `flutter analyze`: no errors or warnings. The Family Sync server has its own **44** tests (`cd readystock-backend; npm test`).

Tests for the AI algorithms and their integration:

| Test file | Tests | Covers |
|---|---|---|
| `forecast_test.dart` | 20 | Least squares, cumulative usage, regression vs fallback, MAE |
| `insights_test.dart` | 22 | Moving average, days left, waste risk, readiness, urgency, z-score cutoff |
| `ration_planner_test.dart` | 16 | UCS optimality, constraints, infeasible plans, grouping of days |
| `store_insights_test.dart` | 23 | Algorithms wired to real store data, settings |
| `insights_ui_test.dart`, `readiness_screen_test.dart` | 9, 19 | Forecast card, unusual-amount dialog, Readiness screen, ration plan UI |
| `shopping_list_test.dart` | 17 | Shopping list built from the readiness gap |
| `typhoon_test.dart`, `typhoon_ui_test.dart` | 37, 6 | GDACS parsing, haversine distance, alert rules, screens |
| `demo_data_test.dart` | 9 | Load Demo Data |
| `analysis_crosscheck_test.dart` | 3 | Recomputes the notebook's numbers with the app's Dart code: **the app and the Python analysis must agree** |

Other app tests: `store_test.dart` (7) and `widget_test.dart` (3) from the original app; `i18n_test.dart` (20), `tutorial_test.dart` (16), `sync_test.dart` (25), `account_screen_test.dart` (5) and `android_config_test.dart` (2) for the extra features.

The notebook writes `analysis/output/app_crosscheck.json`; `analysis_crosscheck_test.dart` reads it and checks the Dart forecast, readiness and z-score give the same values.

## 10. Limitations and future work

**Limitations**
- The results come from **synthetic** usage data, not real households.
- The **daily need per person** values in the demo data are placeholders until official NDRRMC guidance is added.
- The forecast assumes usage is roughly steady over the last 30 days; sudden changes (guests, a storm) take time to show.
- The ration planner groups items into water and food and uses three ration levels.
- Typhoon alerts need internet; the rest of the app works offline.
- The APK is a debug-signed demo build.

**Future work**
- **Short term:** use real NDRRMC per-person needs; suggest a longer readiness target in typhoon season.
- **Mid term:** pilot with real households and re-check the forecast and thresholds on their data; per-item seasonal patterns.
- **Long term:** more ration levels and item groups (medicine, hygiene); combine the forecast with typhoon forecasts to warn earlier.

## 11. References

- Russell, S., & Norvig, P. (2020). *Artificial intelligence: A modern approach* (4th ed.). Pearson. (problem formulation, breadth-first search, uniform-cost search)
- Dijkstra, E. W. (1959). A note on two problems in connexion with graphs. *Numerische Mathematik, 1*, 269–271. https://doi.org/10.1007/BF01386390
- Hyndman, R. J., & Athanasopoulos, G. (2021). *Forecasting: Principles and practice* (3rd ed.). OTexts. https://otexts.com/fpp3/ (moving averages, train/test evaluation, MAE)
- Montgomery, D. C., Peck, E. A., & Vining, G. G. (2012). *Introduction to linear regression analysis* (5th ed.). Wiley. (ordinary least squares)
- Iglewicz, B., & Hoaglin, D. C. (1993). *How to detect and handle outliers*. ASQC Quality Press. (z-scores)
- Sinnott, R. W. (1984). Virtues of the haversine. *Sky and Telescope, 68*(2), 159. (distance from a storm to a region)
- Global Disaster Alert and Coordination System (GDACS). (n.d.). *GDACS API*. United Nations and European Commission Joint Research Centre. https://www.gdacs.org/gdacsapi/swagger/index.html
- PAGASA. (n.d.). *About tropical cyclone*. https://www.pagasa.dost.gov.ph/information/about-tropical-cyclone
- Wickham, H. (2014). Tidy data. *Journal of Statistical Software, 59*(10). https://doi.org/10.18637/jss.v059.i10
- McKinney, W. (2010). Data structures for statistical computing in Python. *Proceedings of the 9th Python in Science Conference*, 56–61. https://doi.org/10.25080/Majora-92bf1922-00a
- Harris, C. R., et al. (2020). Array programming with NumPy. *Nature, 585*, 357–362. https://doi.org/10.1038/s41586-020-2649-2
- Hunter, J. D. (2007). Matplotlib: A 2D graphics environment. *Computing in Science & Engineering, 9*(3), 90–95. https://doi.org/10.1109/MCSE.2007.55
- Flutter. (n.d.). *Flutter documentation*. https://docs.flutter.dev
