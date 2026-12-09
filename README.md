# ReadyStock Typhoon Readiness

**How often and when do typhoons hit the Philippines, how long do they last, and how many days of supplies should a household keep?**

Data Science Final Project, built on **ReadyStock**, the 3rd-year team's emergency-supply tracker app (app documentation: [APP_README.md](APP_README.md)). Data: the **GDACS API** (Global Disaster Alert and Coordination System, United Nations and European Commission), tropical cyclones from **2012 to 2025**.

| | |
|---|---|
| Team | **SSNA** |
| Members | Josh Medina, Jaycee Andal, Cloyd Castillo |
| Course | CS 4102 |
| Instructor | Paul Andrew Macatangay |
| Partner project | ReadyStock by **Team Druzhna** (3rd Year, CS 3104, instructor: Fabellar, Frances Iroll): Aguilar, Azelle Ann; Cobales, Jade Ann; Vinluan, Joshua Philip. [heeyzelnut/ReadyStock](https://github.com/heeyzelnut/ReadyStock) |
| AI Final Project | [Cloyd-Castillo/ReadyStock-AI](https://github.com/Cloyd-Castillo/ReadyStock-AI) |
| Video | [Video presentation link: to follow] |

---

## Contents

1. [Summary](#1-summary)
2. [Background: the ReadyStock app](#2-background-the-readystock-app)
3. [Problem statement and objectives](#3-problem-statement-and-objectives)
4. [Dataset](#4-dataset)
5. [Methodology and workflow](#5-methodology-and-workflow)
6. [Findings](#6-findings)
7. [Recommendations for ReadyStock](#7-recommendations-for-readystock)
8. [Reusing the API in the app](#8-reusing-the-api-in-the-app)
9. [How to run](#9-how-to-run)
10. [Output files and data dictionary](#10-output-files-and-data-dictionary)
11. [Limitations](#11-limitations)
12. [Project structure](#12-project-structure)
13. [References](#13-references)

---

## 1. Summary

We downloaded every tropical cyclone that GDACS recorded from 2012 to 2025 (**1,357 storms** after cleaning) and studied the **83** that affected the Philippines. Main results:

- About **6 storms a year** affect the Philippines (2 to 10), and the count rose over the period.
- **83%** start from **July to December**, peaking in **October**.
- The median storm lasts **6 days**, and **89%** last longer than the app's default readiness target of **3 days**.
- **24%** of storms start within a week of the previous one, so there is often no time to restock.
- **Northern Luzon** (Cagayan Valley, Cordillera, Ilocos) is hit most; most of Mindanao rarely.

These results give ReadyStock data-based targets: prepare for 5–7 days in typhoon season, remind households before July and September, and adjust advice by region.

## 2. Background: the ReadyStock app

ReadyStock (by Team Druzhna, 3rd year) is an offline Android app where a household records its emergency supplies (water, food, medicine, tools), tracks stock changes, and gets alerts for low, out-of-stock and expiring items. Our team added AI features (see the [AI repository](https://github.com/Cloyd-Castillo/ReadyStock-AI)), including a **readiness score**: whether the household's supplies cover everyone for a chosen number of days (default **3**), and **typhoon alerts** that read the same GDACS API used here.

## 3. Problem statement and objectives

**Problem.** Families prepare for typhoons without knowing how long storms actually last, when they come, or how often they arrive back to back. A 3-day kit may not be enough.

**Objectives.** Using real data from a reusable public API:

1. Count how many typhoons affect the Philippines each year and check the trend.
2. Find the months when they come.
3. Measure how strong they are and how long they last, and compare with the app's 3-day target.
4. Measure how often one storm follows another.
5. Find which regions are hit most.
6. Estimate how often the app's typhoon alert would fire.

## 4. Dataset

| Item | Detail |
|---|---|
| Source | **GDACS API**, United Nations and European Commission Joint Research Centre. Free, JSON, no API key. [Documentation](https://www.gdacs.org/gdacsapi/swagger/index.html) |
| Endpoint 1 | `/gdacsapi/api/events/geteventlist/SEARCH?eventlist=TC&fromDate=…&toDate=…`: every tropical cyclone (TC) event, 100 per page |
| Endpoint 2 | `/gdacsapi/api/polygons/getgeometry?eventtype=TC&eventid=…`: a storm's Green, Orange and Red wind-zone polygons |
| Period | Storms that started from **2012 to 2025** (GDACS data is sparse before 2012). Downloaded 2026-12-09 |
| Size | `gdacs_tc_events.csv`: **1,367 rows × 15 columns** as downloaded. `gdacs_ph_wind_zones.json`: wind zones of the **83** storms affecting the Philippines |
| Script | [`analysis/fetch_gdacs.py`](analysis/fetch_gdacs.py) (Python standard library only) |

The column meanings are in the [data dictionary](#10-output-files-and-data-dictionary).

## 5. Methodology and workflow

```mermaid
flowchart LR
    A["GDACS API<br/>(event list + wind zones)"] --> B["fetch_gdacs.py<br/>download 2012–2025"]
    B --> C["Raw data<br/>CSV + JSON"]
    C --> D["Clean<br/>duplicates, blanks,<br/>labels, dates"]
    D --> E["Explore and analyze<br/>counts, trend, months,<br/>duration, gaps, regions"]
    E --> F["Findings<br/>6 insights + charts"]
    F --> G["Recommendations<br/>for ReadyStock"]
    A -.->|same API, hourly| H["ReadyStock app<br/>typhoon alerts"]
    G -.-> H
```

### Data cleaning

| Step | Problem found | What was done | Rows after |
|---|---|---|---|
| 0 | — | Downloaded | 1,367 |
| 1 | Storms that cross New Year appear in both years (9 duplicates) | Removed duplicate events | 1,358 |
| 2 | One storm started on 31 Dec 2011 | Kept storms that started 2012–2025 | **1,357** |
| 3 | Blank or space-only country codes (storms that stayed at sea) | Treated blank as "no country" | 1,357 |
| 4 | Wrong labels: 261 storms called "Tropical Depression" with winds of 118 km/h or more; the text wind differs from the numeric wind in 431 rows | Classified each storm from `max_wind_kmh` with the **PAGASA scale** (TD ≤ 61, TS 62–88, STS 89–117, TY 118–184, STY ≥ 185 km/h) | 1,357 |
| 5 | Dates stored as text | Converted to dates; computed duration in days | 1,357 |
| 6 | — | Kept storms GDACS lists as affecting the Philippines | **83** |

### Analysis methods

| Method | Used for |
|---|---|
| Descriptive statistics (counts, mean, median, quartiles) | Storms per year, month, strength, duration |
| Least-squares trend line and Pearson correlation *r* | Is the yearly count changing? |
| Frequency analysis and histograms | Months, duration, gaps between storms |
| Cross-tabulation | Peak strength vs GDACS alert level |
| Geospatial **point-in-polygon** test (ray casting) | Which region centres were inside each storm's wind zones |

Tools: Python 3.13, Jupyter, pandas, NumPy, Matplotlib. Notebook: [`analysis/gdacs_typhoon_analysis.ipynb`](analysis/gdacs_typhoon_analysis.ipynb).

## 6. Findings

### Finding 1: Typhoons hit the Philippines every year, and the count rose

**83 storms** in 14 years, **5.9 a year** (2 to 10). The count rose by about **+0.42 storms a year** (r = 0.70), while the worldwide count barely changed (r = 0.20). 2024 and 2025 had **10 each**. (14 years is short, so this is a pattern to watch, not a proven trend.)

<img src="analysis/output/gdacs_fig1_per_year.png" width="600" alt="Storms affecting the Philippines per year">

### Finding 2: Typhoon season is July to December, peaking in October

**83%** of storms (69 of 83) started from July to December. Busiest months: **October (17), November (15), September (12)**.

<img src="analysis/output/gdacs_fig2_months.png" width="600" alt="Start month of storms affecting the Philippines">

### Finding 3: Most storms last longer than a 3-day kit

Median duration **6 days** (middle half 4.5 to 8, longest 14). **89%** lasted longer than 3 days. Red-alert storms lasted longest (median 6.8 days). Almost half (**41 of 83**) peaked as **Super Typhoons**, and **37** reached GDACS **Red** alert.

<img src="analysis/output/gdacs_fig3_strength_duration.png" width="750" alt="Peak strength and duration">

### Finding 4: One in four storms comes within a week of the last one

**20 of 82** storms (**24%**) started within **7 days** of the previous one (median gap 35 days). Example: **six storms from 20 October to 11 November 2024** (Trami, Kong-rey, Yinxing, Man-yi, Toraji, Usagi), four of them at Red alert.

### Finding 5: Northern Luzon is hit most; most of Mindanao rarely

Storms whose wind zone covered the region's centre, 2012–2025: **Cagayan Valley 38 (2.5 a year), Cordillera 36, Ilocos 34**, Central Luzon 30, Bicol 27, NCR 26, CALABARZON 26. Most of Mindanao: 2 to 4 in 14 years.

<img src="analysis/output/gdacs_fig4_region_exposure.png" width="600" alt="Typhoon exposure by region">

### Finding 6: Serious storms are rare enough that alerts will not overwhelm users

Orange or Red storms affecting the Philippines: **54 in 14 years = 3.9 a year**, the rate of the app's nationwide alert. Some Green-alert storms still covered region centres (up to **6** for Eastern Visayas), which is why the app also alerts for storms within 500 km of the user's region.

## 7. Recommendations for ReadyStock

| Finding | Recommendation |
|---|---|
| 3: storms last 6 days (median) | Suggest a **5–7 day** readiness target instead of 3, at least from September to November |
| 2: season is July–December | Remind households to check supplies **before July** and **before September** |
| 4: back-to-back storms | Keep the shopping list and Disaster Mode ration plan prominent; restock right after a storm |
| 5: exposure differs by region | Use the region the user already sets to suggest a longer target for northern Luzon, Bicol and Eastern Visayas |
| 6: about 3.9 serious storms a year | Keep the current alert rule (Orange/Red nationwide, any storm within 500 km) |

## 8. Reusing the API in the app

The same GDACS endpoint drives ReadyStock's **typhoon alerts** ([`lib/data/typhoon.dart`](lib/data/typhoon.dart)):

1. At most once an hour, when online, the app requests tropical cyclones from the last 30 days (`eventlist=TC`, 15-second timeout).
2. It keeps current storms that are within **500 km** of the user's region centre (haversine distance) or that affect the Philippines at **Orange or Red** alert.
3. It notifies the user with the storm name, alert level and the household's current **readiness score**, and reminds them to follow PAGASA.

`fetch_gdacs.py` reuses the API for history instead of live data. Changing `eventlist` reuses it for other hazards: `EQ` (earthquakes), `FL` (floods), `VO` (volcanoes), `DR` (droughts).

## 9. How to run

Needs Python 3.13 (for example through [uv](https://docs.astral.sh/uv/)). From the repository root, in PowerShell:

    cd analysis
    uv venv .venv --python 3.13
    uv pip install --python .venv -r requirements.txt

    # optional: download fresh data (needs internet, about 2 minutes)
    .venv\Scripts\python fetch_gdacs.py

    # run the analysis; figures and tables go to output/
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace gdacs_typhoon_analysis.ipynb

The saved data in `analysis/data/` lets the notebook run offline with the same numbers. To run the app itself, see [APP_README.md](APP_README.md).

## 10. Output files and data dictionary

### `analysis/data/gdacs_tc_events.csv`

| Column | Type | Meaning |
|---|---|---|
| `eventid`, `episodeid` | integer | GDACS event ID; latest episode (forecast update) |
| `eventname` | text | Storm name and year, e.g. `HAIYAN-13` |
| `alertlevel` | text | Green / Orange / Red: GDACS's estimate of humanitarian impact |
| `alertscore` | integer | 1 / 2 / 3 for the same levels |
| `fromdate`, `todate` | date-time (UTC) | Storm start and end |
| `country`, `iso3` | text | Main countries affected |
| `affected_iso3` | text | All affected countries, `;`-separated ISO-3 codes |
| `source` | text | Warning centre that provided the track (JTWC, NOAA, JRC, …) |
| `max_wind_kmh` | number | Strongest wind over the storm's life, km/h |
| `severitytext` | text | GDACS's label (unreliable; see cleaning step 4) |
| `lon`, `lat` | number | Storm's last position |

### Other files

| File | Content |
|---|---|
| `analysis/data/gdacs_ph_wind_zones.json` | Green/Orange/Red wind-zone polygons of the 83 Philippine storms |
| `analysis/data/gdacs_fetch_info.json` | Download date, endpoint and row counts |
| `analysis/output/gdacs_fig1_per_year.png` … `gdacs_fig4_region_exposure.png` | The four figures above |
| `analysis/output/gdacs_region_exposure.csv` | Storms per region and wind zone (Finding 5) |
| `analysis/output/gdacs_strength_alert.csv` | Peak strength × alert level (Finding 3) |

## 11. Limitations

- **"Affecting the Philippines" is GDACS's list.** PAGASA counts about 20 tropical cyclones a year in the Philippine Area of Responsibility, with about 8 or 9 crossing the country; GDACS lists about 6 a year as affecting it.
- **Peak wind, not landfall wind**, and **storm life, not local impact time**.
- **Region centres are points**: 18 of 83 storms touched no region centre.
- **14 years** is short for a trend, and GDACS's sources changed over the period.
- GDACS is not the official Philippine warning authority; PAGASA is.

## 12. Project structure

```
ReadyStock-DS/
├── README.md                      this file (Data Science project)
├── APP_README.md                  the app: features, install, Family Sync setup
├── analysis/
│   ├── fetch_gdacs.py             downloads the GDACS data
│   ├── gdacs_typhoon_analysis.ipynb   the analysis (saved with outputs)
│   ├── data/                      gdacs_tc_events.csv, gdacs_ph_wind_zones.json, gdacs_fetch_info.json
│   ├── output/                    figures and tables
│   ├── readystock_analysis.ipynb  AI evaluation notebook (documented in the AI repository)
│   └── requirements.txt
├── lib/                           the Flutter app (same code as the AI repository)
├── test/                          app tests
└── readystock-backend/            optional Family Sync server
```

## 13. References

- Global Disaster Alert and Coordination System (GDACS). (n.d.). *GDACS API* [Data set and documentation]. United Nations and European Commission Joint Research Centre. Retrieved December 9, 2026, from https://www.gdacs.org/gdacsapi/swagger/index.html
- GDACS. (n.d.). *Tropical cyclone model and alert levels*. Retrieved December 9, 2026, from https://www.gdacs.org/Knowledge/models_tc.aspx
- PAGASA. (n.d.). *About tropical cyclone* (tropical cyclone categories). Retrieved December 9, 2026, from https://www.pagasa.dost.gov.ph/information/about-tropical-cyclone
- PAGASA. (n.d.). *Tropical cyclone information*. Retrieved December 9, 2026, from https://www.pagasa.dost.gov.ph/climate/tropical-cyclone-information
- U.S. Federal Emergency Management Agency. (n.d.). *Build a kit*. Ready.gov. https://www.ready.gov/kit
- United Nations. (n.d.). *Goal 11*, *Goal 13*. Sustainable Development Goals. https://sdgs.un.org/goals/goal11, https://sdgs.un.org/goals/goal13
- Shimrat, M. (1962). Algorithm 112: Position of point relative to polygon. *Communications of the ACM, 5*(8), 434. https://doi.org/10.1145/368637.368653
- Sinnott, R. W. (1984). Virtues of the haversine. *Sky and Telescope, 68*(2), 159.
- Wickham, H. (2014). Tidy data. *Journal of Statistical Software, 59*(10). https://doi.org/10.18637/jss.v059.i10
- McKinney, W. (2010). Data structures for statistical computing in Python. *Proceedings of the 9th Python in Science Conference*, 56–61. https://doi.org/10.25080/Majora-92bf1922-00a
- Harris, C. R., et al. (2020). Array programming with NumPy. *Nature, 585*, 357–362. https://doi.org/10.1038/s41586-020-2649-2
- Hunter, J. D. (2007). Matplotlib: A 2D graphics environment. *Computing in Science & Engineering, 9*(3), 90–95. https://doi.org/10.1109/MCSE.2007.55
