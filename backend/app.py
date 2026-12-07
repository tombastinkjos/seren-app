"""SEREN inference backend.

Run:   pip install -r requirements.txt && python app.py
Serves POST /predict for the Flutter app (Configuration -> Python backend URL).

Request : {"model": "random_forest" | "xgboost" | "svm", "features": {"gsr_mean": 5.1, ...}}
Response: {"probabilities": {"low": 0.1, "moderate": 0.3, "high": 0.6}}

Models are loaded from models/<model>.joblib (see train.py). Each file must
hold {"model": <fitted sklearn-compatible estimator>, "columns": [feature names],
"classes": ["low", "moderate", "high"]}. If a model file is missing the
endpoint answers 503 instead of inventing a prediction.
"""
from pathlib import Path

import joblib
import numpy as np
from flask import Flask, jsonify, request
from flask_cors import CORS

MODEL_DIR = Path(__file__).parent / "models"
LEVELS = ["low", "moderate", "high"]
_cache = {}

app = Flask(__name__)
CORS(app)  # lets the Flutter web build call the API


def load(name):
    if name not in _cache:
        path = MODEL_DIR / f"{name}.joblib"
        if not path.exists():
            return None
        _cache[name] = joblib.load(path)
    return _cache[name]


@app.get("/health")
def health():
    available = [p.stem for p in MODEL_DIR.glob("*.joblib")]
    return jsonify(status="ok", models=available)


@app.post("/predict")
def predict():
    body = request.get_json(silent=True) or {}
    name = body.get("model")
    feats = body.get("features")
    if not name or not isinstance(feats, dict):
        return jsonify(error="expected {'model': str, 'features': {...}}"), 400

    bundle = load(name)
    if bundle is None:
        return jsonify(error=f"model '{name}' not found in models/"), 503

    cols = bundle["columns"]
    classes = bundle.get("classes", LEVELS)
    # Missing features (e.g. a signal disabled in the app) are filled with NaN;
    # train with a model/imputer that tolerates that, or train per signal set.
    x = np.array([[feats.get(c, np.nan) for c in cols]], dtype=float)

    proba = bundle["model"].predict_proba(x)[0]
    out = {lvl: 0.0 for lvl in LEVELS}
    for cls, p in zip(classes, proba):
        out[str(cls)] = float(p)
    return jsonify(probabilities=out)


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000)
