# ReadyStock analysis (D5)

A Python notebook that follows the data science workflow on ReadyStock usage data. It checks the app's formulas and thresholds for the paper. The app itself needs none of this.

| File | What it is |
|---|---|
| `make_sample_data.py` | Makes the synthetic data (fixed seed): a household of 5 over 90 days with a typhoon week, in the same JSON layout as Settings > Back Up |
| `data/readystock_sample_backup.json` | The clean data, also used for the D7 demo |
| `data/readystock_sample_backup_dirty.json` | The same data with planted problems, for the cleaning section |
| `data/dirty_rows_planted.json` | Which rows were spoiled and how, so the notebook can check its cleaning |
| `readystock_analysis.ipynb` | The notebook, saved with its outputs |
| `output/` | Tables (CSV) and figures (PNG) for the paper, plus `app_crosscheck.json` |

`test/analysis_crosscheck_test.dart` reads `output/app_crosscheck.json` and recomputes the same numbers with the app's Dart code. If the two disagree, `flutter test` fails.

## Run (Windows PowerShell)

Needs Python 3.13. One way to get it is [uv](https://docs.astral.sh/uv/): `uv python install 3.13`.

    cd analysis
    uv venv .venv --python 3.13
    uv pip install --python .venv -r requirements.txt
    .venv\Scripts\python make_sample_data.py
    .venv\Scripts\jupyter-nbconvert --to notebook --execute --inplace readystock_analysis.ipynb

To work in it interactively, open the notebook in VS Code and pick `.venv` as the kernel.

The data is synthetic, and the per-person daily needs are placeholders until the cited NDRRMC values are added (plan item C2). The notebook ends with the findings and its limitations.
