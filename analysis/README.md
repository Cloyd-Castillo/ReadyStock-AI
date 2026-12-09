# ReadyStock AI: evaluation notebook

A Python notebook that re-implements the app's three AI algorithms (linear regression forecast, uniform-cost search ration planner, z-score check), tests them on synthetic household usage data, and picks the app's thresholds. The results are summarized in the main [README](../README.md#8-results). The app itself needs none of this.

| File | What it is |
|---|---|
| `make_sample_data.py` | Makes the synthetic data (fixed seed): a household of 5 over 90 days with a typhoon week, in the same JSON layout as Settings > Back Up |
| `data/readystock_sample_backup.json` | The clean data, also used by Settings > Load Demo Data (a compact copy is in `assets/demo/`) |
| `data/readystock_sample_backup_dirty.json` | The same data with planted problems, for the cleaning section |
| `data/dirty_rows_planted.json` | Which rows were spoiled and how, so the notebook can check its cleaning |
| `readystock_analysis.ipynb` | The notebook, saved with its outputs |
| `output/` | Result tables (CSV) and figures (PNG), plus `app_crosscheck.json` |

`test/analysis_crosscheck_test.dart` reads `output/app_crosscheck.json` and recomputes the same numbers with the app's Dart code. If the two disagree, `flutter test` fails.

## Run (Windows PowerShell)

Needs Python 3.13. One way to get it is [uv](https://docs.astral.sh/uv/): `uv python install 3.13`.

    cd analysis
    uv venv .venv --python 3.13
    uv pip install --python .venv -r requirements.txt
    .venv\Scripts\python make_sample_data.py
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace readystock_analysis.ipynb

To work in it interactively, open the notebook in VS Code and pick `.venv` as the kernel.

The data is synthetic, and the per-person daily needs are placeholders until official NDRRMC values are added. The notebook ends with its findings, limitations and references.

The real-data analysis (14 years of typhoons from the GDACS API) is the Data Science project: [fettiwaa/ReadyStock-DS](https://github.com/fettiwaa/ReadyStock-DS).
