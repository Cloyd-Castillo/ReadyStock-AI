# ReadyStock analysis

Two Python notebooks. The app itself needs neither of them.

1. **`gdacs_typhoon_analysis.ipynb`: real data.** 14 years of tropical cyclones from the GDACS API (the same API the app's typhoon alerts use): how many affect the Philippines, in which months, how strong and how long, back-to-back storms, exposure by region, and how often the app would alert.
2. **`readystock_analysis.ipynb`: the app's AI algorithms.** Synthetic usage data, used to check the forecast (moving average vs linear regression), the thresholds, the z-score check, and uniform-cost vs breadth-first search. This notebook belongs to the AI Final Project and is documented in [ReadyStock-AI](https://github.com/Cloyd-Castillo/ReadyStock-AI). It stays here because an app test (`test/analysis_crosscheck_test.dart`) reads its output.

| File | What it is |
|---|---|
| `fetch_gdacs.py` | Downloads the GDACS data (Python standard library only): `python fetch_gdacs.py [first_year last_year]` |
| `data/gdacs_tc_events.csv` | Every tropical cyclone GDACS returns for 2012 to 2025, as downloaded (storms that cross New Year appear twice; the notebook cleans this) |
| `data/gdacs_ph_wind_zones.json` | Green/Orange/Red wind-zone polygons of the storms that GDACS lists as affecting the Philippines |
| `data/gdacs_fetch_info.json` | When the data was downloaded, and from where |
| `gdacs_typhoon_analysis.ipynb` | The real-data notebook, saved with its outputs. It writes `output/gdacs_*` |
| `make_sample_data.py` | Makes the synthetic data (fixed seed): a household of 5 over 90 days with a typhoon week, in the same JSON layout as Settings > Back Up |
| `data/readystock_sample_backup.json` | The clean data, also used by Settings > Load Demo Data |
| `data/readystock_sample_backup_dirty.json` | The same data with planted problems, for the cleaning section |
| `data/dirty_rows_planted.json` | Which rows were spoiled and how, so the notebook can check its cleaning |
| `readystock_analysis.ipynb` | The synthetic-data notebook, saved with its outputs |
| `output/` | Tables (CSV) and figures (PNG), plus `app_crosscheck.json` |

`test/analysis_crosscheck_test.dart` reads `output/app_crosscheck.json` and recomputes the same numbers with the app's Dart code. If the two disagree, `flutter test` fails.

## Run (Windows PowerShell)

Needs Python 3.13. One way to get it is [uv](https://docs.astral.sh/uv/): `uv python install 3.13`.

    cd analysis
    uv venv .venv --python 3.13
    uv pip install --python .venv -r requirements.txt
    .venv\Scripts\python make_sample_data.py
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace readystock_analysis.ipynb

    # real data (optional refresh; needs internet, about 2 minutes)
    .venv\Scripts\python fetch_gdacs.py
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace gdacs_typhoon_analysis.ipynb

To work in it interactively, open the notebook in VS Code and pick `.venv` as the kernel.

In `readystock_analysis.ipynb`, the data is synthetic, and the per-person daily needs are placeholders until official NDRRMC values are added. Both notebooks end with findings, limitations and references.
