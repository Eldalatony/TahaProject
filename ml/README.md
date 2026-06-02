# Safer City — Machine Learning

Three trained scikit-learn models power the admin console, served to the Flutter
app over a FastAPI HTTP service. Everything here is reproducible from a single
synthetic dataset.

## Models

| Task | File | Algorithm | Test metric |
|------|------|-----------|-------------|
| **Fraud detection** | `src/train_fraud.py` | RandomForestClassifier (binary) | F1 ≈ 0.96, ROC-AUC ≈ 1.0 |
| **Priority ranking** | `src/train_priority.py` | RandomForestClassifier (4-class) | Accuracy ≈ 0.74, macro-F1 ≈ 0.75 |
| **Duplicate detection** | `src/train_duplicates.py` | TF-IDF + DBSCAN clustering | Pairwise F1 ≈ 0.98, ARI ≈ 0.98 |

The rule-based `lib/services/claim_intelligence.dart` in the Flutter app is the
**baseline** these models are compared against (and the offline fallback).

## Layout

```
ml/
  requirements.txt
  data/generate_dataset.py   synthetic labeled claims -> data/claims.csv
  src/features.py            feature engineering shared by training + API
  src/train_fraud.py         train + evaluate + save models/fraud_model.joblib
  src/train_priority.py      train + evaluate + save models/priority_model.joblib
  src/train_duplicates.py    fit TF-IDF + evaluate clustering
  src/evaluate.py            confusion-matrix figures -> reports/
  api/main.py                FastAPI /analyze endpoint
  models/                    saved .joblib artifacts (generated)
  reports/                   confusion-matrix PNGs (generated)
```

## Setup

```bash
pip install -r ml/requirements.txt
```

## Reproduce everything

```bash
# 1. generate the dataset
python ml/data/generate_dataset.py

# 2. train + evaluate all three models
python ml/src/train_fraud.py
python ml/src/train_priority.py
python ml/src/train_duplicates.py

# 3. (optional) save confusion-matrix figures for the report
python ml/src/evaluate.py
```

## Run the inference API

```bash
cd ml/api
uvicorn main:app --reload --port 8000
# interactive docs at http://127.0.0.1:8000/docs
```

`POST /analyze` takes `{ "claims": [...] }` and returns, per detected issue
cluster: the duplicate grouping, a model-derived priority (label + 0–100 score +
class probabilities), and a fraud assessment (risk score + level + signals).

## Connecting the Flutter app

The admin dashboard calls the API automatically and falls back to the on-device
heuristic baseline if it's unreachable (the header shows which engine is live).

Set the API URL per platform with `--dart-define`:

| Target | Command |
|--------|---------|
| Windows / web / iOS simulator | `flutter run` (defaults to `http://127.0.0.1:8000`) |
| Android emulator | `flutter run --dart-define=ML_API_URL=http://10.0.2.2:8000` |
| Physical device | `flutter run --dart-define=ML_API_URL=http://<your-PC-LAN-IP>:8000` |

> Cleartext HTTP to localhost is fine for development. For Android release builds
> you'd need a network-security exception or HTTPS.

## Notes for the report

- **Dataset is synthetic but structured**: the generator encodes realistic
  reporting behaviour (single-report citizens, power users, duplicate clusters,
  four fraud patterns) plus label noise, so models must *learn* rather than
  memorise — the priority confusion matrix shows the expected adjacent-class
  errors, and fraud has a genuine false negative on a subtle case.
- **No train/serve skew**: `features.py` is the single source of feature logic
  used by both training and the API.
- **Baseline comparison**: contrast these model metrics against the rule-based
  engine to motivate the ML approach.
