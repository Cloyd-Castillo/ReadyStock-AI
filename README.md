# ReadyStock

Flutter app for tracking emergency supplies. Everything is stored **on the phone**
and works offline. No server or Node/npm is needed. The only exception is the optional
Family Sync, which uses a small server on a laptop (see below).

## Features

The original app tracks supplies, stock changes, low/out-of-stock alerts and usage
history. This branch adds the following.

### AI and data science (the AI/DS final project)

- **Days-left forecast.** It estimates how many days each item will last from its usage
  history. The estimate shows on the item's details and drives the "likely to run out
  soon" and "likely to expire before you use it" alerts. Use "Deduct Stock" whenever you
  use an item, and the estimate appears.
- **Unusual amount check.** If you add or deduct far more than usual, the app asks you
  to confirm first.
- **Readiness score.** Tap the Readiness card on the dashboard to open it. It shows
  whether your supplies cover your household for the number of days you're preparing
  for. Set the household size and the number of days in Settings, and set a "daily need
  per person" on your important items.
- **Shopping list.** It's on the Readiness screen. Items you're short of are added
  automatically with how many to buy, and you can add your own. Tick items off as you
  shop, and tap "Copy to Share" to paste the list into a message.
- **Disaster Mode and ration plan.** Turn on Disaster Mode in Settings and enter how
  many days until help arrives. The app then plans daily water and food rations that
  last until then with the smallest cuts, using uniform-cost search. If no plan lasts,
  it lists what to restock.
- **Typhoon alerts.** Choose your region in Settings. The app checks the GDACS feed at
  most once an hour (it needs internet) and notifies you about storms near you. Always
  follow PAGASA advisories as well.
- **Load Demo Data.** In Settings. It fills the app with 90 days of sample data for a
  demo.

`analysis/` has two Jupyter notebooks. One analyzes 14 years of real typhoon data from
the GDACS API. The other checks the app's algorithms and thresholds on synthetic usage
data. See [Data science](#data-science-real-typhoon-data-from-the-gdacs-api) below and
`analysis/README.md`.

### Extra features (not part of the AI/DS deliverables)

- **English and Filipino.** Go to Settings > Language. The whole app switches right
  away.
- **Tutorial and Help & Guide.** A first-run tutorial walks through the app. Settings >
  Help & Guide has searchable guides, common problems, and a way to replay the tutorial.
- **Family Sync (optional).** Members of a household share one inventory through a
  server on the same Wi-Fi. Setup is below.

## AI: algorithms and how they are integrated

This branch is a fork of the 3rd-year ReadyStock app. It adds AI algorithms to the
existing app instead of building a new one. Every algorithm is written in plain Dart
with no packages. It runs on the phone and works offline, and each one has unit tests.

| Algorithm | Question it answers | Code | Where it shows in the app | Tests |
|---|---|---|---|---|
| **Linear regression** (ordinary least squares), with a **moving average** fallback | How many units of this item does the household use per day, so how many days are left? | [`lib/data/forecast.dart`](lib/data/forecast.dart), [`lib/data/insights.dart`](lib/data/insights.dart) | Item details ("days left"), "likely to run out soon" and "likely to expire before you use it" alerts, Readiness screen | [`test/forecast_test.dart`](test/forecast_test.dart), [`test/insights_test.dart`](test/insights_test.dart) |
| **Uniform-cost search** (compared with breadth-first search) | Relief is H days away. What daily water and food rations last until then with the least hardship? | [`lib/data/ration_planner.dart`](lib/data/ration_planner.dart) | Settings > Disaster Mode > ration plan | [`test/ration_planner_test.dart`](test/ration_planner_test.dart) |
| **Z-score anomaly detection** | Is this add or deduct amount a typing slip? | [`lib/data/insights.dart`](lib/data/insights.dart) (`zScore`, `isUnusualAmount`) | "Are you sure?" prompt on Add / Deduct Stock | [`test/insights_test.dart`](test/insights_test.dart) |

`lib/data/store.dart` connects them to the app's data (`forecastDailyUsage`,
`isUnusualAmount`, `planRations`). The screens read the results through
`ApiService.instance`. [`test/analysis_crosscheck_test.dart`](test/analysis_crosscheck_test.dart)
recomputes the notebook's numbers with the app's Dart code, so `flutter test` fails if
the Python analysis and the app disagree.

### 1. Usage forecast: linear regression

**Idea.** The app learns each item's usage rate from its own history. For the last 30
days it builds the *cumulative* units used per day, `c(t)`, and fits a straight line
`c(t) = b0 + b1·t` by ordinary least squares:

    b1 = Σ (t − t̄)(c − c̄) / Σ (t − t̄)²        b0 = c̄ − b1·t̄

The slope `b1` is the learned rate in units per day. The forecast is then
`days left = quantity / rate`.

**Fallback.** With fewer than 10 days of use in the window, the line is not trusted.
The app then uses a 7-day **moving average**, `rate = units used in the last k days / k`,
taken over fewer days for a new item.

**What the forecast drives** (`lib/data/insights.dart`):

- "Running out soon": days left < 3.
- Waste risk: `W = max(0, q − rate·E)`, the units likely to expire unused, where `E` is
  the days to expiry.
- Readiness score: `S = 100 · Σ w·min(1, q/R) / Σ w`, where `R = n·u·T` is the units a
  household of `n` needs for `T` days at `u` per person per day. Weights `w` are
  Essential 3, Important 2, Others 1. A warning shows below 70.

<img src="analysis/output/fig2_rice_regression.png" width="520" alt="Regression line fitted to cumulative rice usage">

**Results** (`analysis/readystock_analysis.ipynb`, section 5). The test is a rolling
evaluation over 8 test weeks. Each model learns from the days before a cutoff and
predicts the units used over the next 7 days. The score is the mean absolute error
(MAE), in units:

| Test week | Moving average | Regression | Regression better in |
|---|---|---|---|
| Normal (61 item-weeks) | 3.29 | **2.76** | 61% |
| Typhoon week (18 item-weeks) | 3.42 | **2.98** | 72% |

### 2. Ration planner: uniform-cost search

Disaster Mode asks how many days until help arrives, `H`. The app treats the ration plan
as a search problem:

| Part | Definition |
|---|---|
| State | `(d, Lw, Lf)`: day, and the water and food rations given so far, in quarter rations |
| Initial state | `(0, 0, 0)` |
| Actions | Each day, a level for water and for food: 100%, 75% or 50% |
| Constraint | Every item must last: `q − n·u·L/4 ≥ 0` (impossible moves are removed) |
| Goal | `d = H` |
| Step cost | `3·(1 − water level) + 2·(1 − food level)`: cutting water counts more |

**Uniform-cost search** (Dijkstra's algorithm on this state graph) expands the cheapest
path first, so the first goal it removes from the priority queue is the plan with the
least hardship. If no plan reaches day `H`, the app lists the items to restock.

**Results** (notebook section 10, demo household of 5). BFS finds *a* plan, but which
plan depends on the order it tries actions in. UCS always returns the cheapest plan:

| Relief in | UCS cost | UCS nodes expanded | BFS cost (100% first) | BFS cost (50% first) |
|---|---|---|---|---|
| 3 days | **0.0** | 3 | 0.0 | 7.5 |
| 4 days | **3.0** | 45 | 3.0 | 10.0 |
| 5 days | **6.0** | 98 | 6.0 | 12.5 |
| 6 days | **9.0** | 142 | 9.0 | 15.0 |
| 7 days | no plan | 175 | no plan | no plan |

### 3. Unusual amount check: z-score

Each new add or deduct amount `x` is compared with that item's past amounts:
`z = (x − mean) / sd`. With at least 5 past amounts, the app asks for confirmation when
`|z| > 3`.

**Results** (notebook section 6d). The threshold was chosen from the data:

| Threshold | False alarms on normal amounts | Planted 10× slips caught | 5× slips caught |
|---|---|---|---|
| \|z\| > 2 | 9.5% | 3 of 3 | 93% |
| **\|z\| > 3 (app)** | **3.2%** | **3 of 3** | **89%** |

At 2, the app would question about 1 in 10 normal entries. At 3, it questions about 1 in
30 and still catches the large typing slips.

The forecast and z-score results come from synthetic data: a household of 5 over 90
days with a typhoon week, from `analysis/make_sample_data.py`. They show that the method
works, and should be checked again on real household data.

## Data science: real typhoon data from the GDACS API

[`analysis/gdacs_typhoon_analysis.ipynb`](analysis/gdacs_typhoon_analysis.ipynb) uses
the same public API as the app's typhoon alerts: GDACS, the UN and European Commission
disaster alert system. It is free and needs no key.
[`analysis/fetch_gdacs.py`](analysis/fetch_gdacs.py) downloads every tropical cyclone
from 2012 to 2025 (1,357 storms) and the wind zones of the 83 storms that affected the
Philippines. Change `eventlist` to reuse it for earthquakes, floods or volcanoes.

The workflow is: ask, get the data (API), explore, clean, analyze, findings,
limitations, references. Findings:

| Question | Finding | What it means for ReadyStock |
|---|---|---|
| Storms per year | 5.9 a year affect the Philippines (2 to 10) | Keep supplies all year |
| Months | 83% start from July to December; peak in Oct, Nov, Sep | Remind users to restock before July and September |
| Duration | Median 6 days; 89% last longer than the app's 3-day default | Suggest a 5 to 7 day readiness target |
| Back-to-back storms | 24% start within a week of the previous storm | Often no time to restock, which supports the shopping list and ration plan |
| Regions | Cagayan Valley, Cordillera and Ilocos are hit most (about 2.4 a year); most of Mindanao 2 to 4 times in 14 years | A region-based readiness target |
| Alerts | About 3.9 nationwide Orange/Red alerts a year | Alert count is low; the 500 km rule is still needed for Green-alert storms |

<img src="analysis/output/gdacs_fig2_months.png" width="420" alt="Start month of storms affecting the Philippines"> <img src="analysis/output/gdacs_fig4_region_exposure.png" width="420" alt="Typhoon exposure by region">

The notebook lists its limitations: GDACS's "affected" list, peak and not landfall
wind, region centres as points, and only 14 years of data.

## References

- GDACS. (n.d.). *GDACS API* [Data set and documentation]. United Nations and European Commission Joint Research Centre. https://www.gdacs.org/gdacsapi/swagger/index.html
- PAGASA. (n.d.). *About tropical cyclone* and *Tropical cyclone information*. https://www.pagasa.dost.gov.ph/information/about-tropical-cyclone, https://www.pagasa.dost.gov.ph/climate/tropical-cyclone-information
- FEMA. (n.d.). *Build a kit*. Ready.gov. https://www.ready.gov/kit
- Russell, S., & Norvig, P. (2020). *Artificial intelligence: A modern approach* (4th ed.). Pearson. (search problems, BFS, uniform-cost search)
- Dijkstra, E. W. (1959). A note on two problems in connexion with graphs. *Numerische Mathematik, 1*, 269–271. https://doi.org/10.1007/BF01386390
- Hyndman, R. J., & Athanasopoulos, G. (2021). *Forecasting: Principles and practice* (3rd ed.). OTexts. https://otexts.com/fpp3/ (moving averages, MAE)
- Montgomery, D. C., Peck, E. A., & Vining, G. G. (2012). *Introduction to linear regression analysis* (5th ed.). Wiley.
- Iglewicz, B., & Hoaglin, D. C. (1993). *How to detect and handle outliers*. ASQC Quality Press.
- Sinnott, R. W. (1984). Virtues of the haversine. *Sky and Telescope, 68*(2), 159. (distance from a storm to a region)
- Shimrat, M. (1962). Algorithm 112: Position of point relative to polygon. *Communications of the ACM, 5*(8), 434. https://doi.org/10.1145/368637.368653
- Wickham, H. (2014). Tidy data. *Journal of Statistical Software, 59*(10). https://doi.org/10.18637/jss.v059.i10
- McKinney, W. (2010). Data structures for statistical computing in Python. *Proc. 9th Python in Science Conference*, 56–61. https://doi.org/10.25080/Majora-92bf1922-00a
- Harris, C. R., et al. (2020). Array programming with NumPy. *Nature, 585*, 357–362. https://doi.org/10.1038/s41586-020-2649-2
- Hunter, J. D. (2007). Matplotlib: A 2D graphics environment. *Computing in Science & Engineering, 9*(3), 90–95. https://doi.org/10.1109/MCSE.2007.55

## Screenshots

First-run tutorial, on an Android phone:

| Dashboard | Days left | Readiness | Family Sync |
|---|---|---|---|
| <img src="screenshots/tutorial_dashboard.png" width="200"> | <img src="screenshots/tutorial_days_left.png" width="200"> | <img src="screenshots/tutorial_readiness.png" width="200"> | <img src="screenshots/tutorial_family_sync.png" width="200"> |

With the demo data loaded:

| Item details | Readiness | Ration plan | Notifications |
|---|---|---|---|
| <img src="screenshots/03_item_rice.png" width="200"> | <img src="screenshots/06_readiness.png" width="200"> | <img src="screenshots/07_relief_plan.png" width="200"> | <img src="screenshots/08_notifications.png" width="200"> |

## Run

    flutter pub get
    flutter run                 # pick your emulator or a USB-connected phone

## Download

Get the ready-made APK from the
[v1.0.0 release](https://github.com/fettiwaa/ReadyStock-DS/releases/tag/v1.0.0)
(`ReadyStock-v1.0.0.apk`). Open it on the phone and allow "install from unknown
sources" when asked. It is a demo build signed with a debug key.

## Build an APK to install on any Android phone

    flutter build apk --release

The file is at `build/app/outputs/flutter-apk/app-release.apk`. Copy it to the
phone and open it (allow "install from unknown sources" when asked).

## Notes

- Data is saved per device. Uninstalling the app deletes it, and phones do not
  share data with each other. Settings > Back Up copies a JSON export to the clipboard.
- All logic (stock status, low/out/expiry notifications, history, dashboard numbers)
  is in `lib/data/store.dart`. The screens call it through `ApiService.instance`.

## Class demo

Settings > Load Demo Data fills the app with 90 days of sample supplies and usage, moved so they end today. The data comes from `analysis/make_sample_data.py`, which also feeds the notebook in `analysis/`.

## Family Sync over Wi-Fi (demo)

Family Sync is optional. One laptop runs `readystock-backend`, and phones on the same
Wi-Fi connect to it. Run these steps in PowerShell on Windows.

1. Install Node.js 22.13 or newer from nodejs.org, then start the server:

       cd readystock-backend
       npm ci
       npm start

   It prints `ReadyStock API listening on http://0.0.0.0:3000`. Keep the window open.

2. Find the laptop's Wi-Fi address (for example `192.168.1.10`):

       Get-NetIPAddress -AddressFamily IPv4 -InterfaceAlias Wi-Fi | Select-Object IPAddress

   `ipconfig` shows it too, as "IPv4 Address" under the Wi-Fi adapter. The address
   can change when you join another network.

3. Let phones reach port 3000. Run this in PowerShell **as Administrator**:

       Get-NetConnectionProfile          # NetworkCategory should be Private
       New-NetFirewallRule -DisplayName "ReadyStock demo (TCP 3000)" -Direction Inbound `
         -Protocol TCP -LocalPort 3000 -Action Allow -Profile Private

   If the Wi-Fi is listed as Public, change it to Private in Windows Settings (Network &
   internet > Wi-Fi > your network) only on a network you trust, such as your home.
   To remove the rule later:

       Remove-NetFirewallRule -DisplayName "ReadyStock demo (TCP 3000)"

4. Check from the phone: open `http://192.168.1.10:3000/api/health` in its browser. It
   should show `{"status":"ok"}`.

5. In the app, open Settings > Family Sync and enter the address with the port,
   e.g. `192.168.1.10:3000`. Create an account, then:
   - one person creates a household and shares the 6-character invite code;
   - everyone else joins with that code.

   The Android emulator reaches the laptop at `10.0.2.2:3000`.

**Demo only.** The app talks to the server over plain HTTP, so traffic on the Wi-Fi is
not encrypted. To allow it, `android/app/src/main/res/xml/network_security_config.xml`
permits cleartext in every build, because Android cannot limit it to LAN addresses.
The GDACS typhoon feed stays HTTPS-only. A real deployment needs the API served over
HTTPS, and that exception removed. Server details and endpoints are in
`readystock-backend/README.md`.

## Tests

    flutter test                      # app
    cd readystock-backend; npm test   # Family Sync server
