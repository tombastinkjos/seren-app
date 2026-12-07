"""Train and export models for the SEREN backend.

Usage:  python train.py path/to/dataset.csv

The CSV needs the feature columns the app sends (gsr_mean, gsr_std, gsr_min,
gsr_max, gsr_slope, hr_*, spo2_*) and a `label` column with values
low / moderate / high. Use windows of the same length as the app's analysis
window (Configuration -> Analysis window).
"""
import sys
from pathlib import Path

import joblib
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.impute import SimpleImputer
from sklearn.model_selection import train_test_split
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler
from sklearn.svm import SVC
from xgboost import XGBClassifier

LEVELS = ["low", "moderate", "high"]
OUT = Path(__file__).parent / "models"


def main(csv):
    df = pd.read_csv(csv)
    cols = [c for c in df.columns if c != "label"]
    y = df["label"].map({l: i for i, l in enumerate(LEVELS)})
    X_tr, X_te, y_tr, y_te = train_test_split(
        df[cols], y, test_size=0.2, stratify=y, random_state=42
    )

    models = {
        "random_forest": make_pipeline(
            SimpleImputer(strategy="median"),
            RandomForestClassifier(n_estimators=300, random_state=42),
        ),
        "svm": make_pipeline(
            SimpleImputer(strategy="median"),
            StandardScaler(),
            SVC(probability=True, random_state=42),
        ),
        # XGBoost handles NaN natively.
        "xgboost": XGBClassifier(
            n_estimators=300, max_depth=4, learning_rate=0.05,
            objective="multi:softprob", random_state=42,
        ),
    }

    OUT.mkdir(exist_ok=True)
    for name, model in models.items():
        model.fit(X_tr, y_tr)
        print(f"{name}: held-out accuracy {model.score(X_te, y_te):.3f}")
        joblib.dump({"model": model, "columns": cols, "classes": LEVELS},
                    OUT / f"{name}.joblib")


if __name__ == "__main__":
    if len(sys.argv) != 2:
        sys.exit(__doc__)
    main(sys.argv[1])
