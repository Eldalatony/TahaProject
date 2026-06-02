# Safer City — How the AI Works (Explained)

> A plain-language walkthrough of the AI/ML side of Safer City, written to help
> you **understand the system and present it to the course professor**. For the
> short "how to run it" version, see `README.md` in this same folder.

---

## 1. What problem is the AI solving?

Safer City lets citizens report civic problems (potholes, broken street lights,
flooding, damaged signs…). An **admin** has to process hundreds of these reports.
Doing that by hand is slow and error-prone. The AI automates the three hardest
parts of that job:

1. **"These ten reports are all about the same pothole."** → Duplicate detection
2. **"This flooded street with 6 reports is more urgent than a faded sign."** → Priority ranking
3. **"This user just posted 8 fake reports in 2 minutes."** → Fraud detection

Each of these is a **real, trained machine-learning model** (scikit-learn), not a
hand-written `if` statement. That was a hard requirement of the project.

---

## 2. The three models at a glance

| # | Model | Type of ML | Algorithm | Output |
|---|-------|-----------|-----------|--------|
| 1 | Duplicate detection | **Unsupervised clustering** | TF-IDF + DBSCAN | groups of reports about the same issue |
| 2 | Priority ranking | **Multi-class classification** | Random Forest | low / medium / high / critical |
| 3 | Fraud detection | **Binary classification** | Random Forest | fraud risk 0–100% + reasons |

Using three *different* ML paradigms in one project is a nice talking point: it
shows you understand when to use clustering vs. classification, and how to handle
class imbalance.

---

## 3. How it all fits together

```
  CITIZEN APP                ADMIN DASHBOARD (Flutter)            PYTHON ML SERVICE (FastAPI)
 ┌────────────┐  reports   ┌───────────────────────┐  POST     ┌─────────────────────────────┐
 │  reports   │ ─────────▶ │  loads all claims      │ /analyze  │ 1) cluster duplicates       │
 │  an issue  │            │  MlApiService.analyze()│ ────────▶ │ 2) predict priority         │
 └────────────┘            │                        │ ◀──────── │ 3) assess fraud + reasons   │
                           │  shows ranked list     │   JSON    └─────────────────────────────┘
                           └───────────────────────┘                 │ loads 3 trained files
                                                                      ▼
                                                  fraud_model.joblib · priority_model.joblib · dup_vectorizer.joblib
```

**Important reliability feature:** if the Python service is offline, the Flutter
app automatically falls back to a simpler on-device rule-based engine so the
dashboard never crashes. When the service *is* running, the real trained models
are used. The dashboard header even tells you which engine is live.

```dart
// lib/screens/admin/admin_dashboard_screen.dart
try {
  result = await MlApiService.analyze(claims);  // ← real ML models
  usedModel = true;
} catch (_) {
  result = ClaimIntelligence.analyze(claims);   // ← heuristic fallback
  usedModel = false;
}
```

---

## 4. The data: where does training data come from?

The app is new, so we don't have thousands of *real* labeled reports yet. We
therefore **generate a realistic synthetic dataset** with
`ml/data/generate_dataset.py`. This is a standard, accepted practice for
prototyping ML — and it's actually a strength here, because we control the
ground truth.

The generator creates **~1,612 labeled claims** with three answer keys:

| Label column | Feeds which model | Meaning |
|--------------|-------------------|---------|
| `dup_group` | duplicate detection | which reports are the same issue (−1 = unique) |
| `priority_label` | priority ranking | true urgency: low/medium/high/critical |
| `is_fraud` | fraud detection | 1 = fake, 0 = legitimate |

It deliberately simulates **realistic behaviour** so the models have something to
learn:

- Most citizens report **once** (single reports).
- Some issues get **multiple reports** from different people → duplicate clusters
  (same type, nearby GPS, similar wording).
- **Power users** file lots of reports, sometimes several in minutes.
- **Fraudsters** use four patterns: bursts, copy/paste self-duplication,
  gibberish text, and "teleporting" (impossible travel speed between reports).

**The clever bit:** power users look superficially like fraudsters (lots of
reports, fast). This *overlap* forces the fraud model to learn the genuine
difference rather than just "flag anyone active." We also add **random noise** to
the priority labels — otherwise a model could score a fake, meaningless 100%.

---

## 5. Feature engineering — turning reports into numbers

Models can't read raw text and GPS directly. `ml/src/features.py` converts each
claim into **numeric features**. This file is used by **both** the training
scripts **and** the live API — so the model always sees features computed the
exact same way it was trained. (Mismatched features between training and serving,
called *train/serve skew*, is the #1 cause of ML bugs in real systems; we avoid
it by sharing one file.)

**Fraud features** (behavioural — computed per user):
- `desc_length`, `token_count`, `unique_char_ratio` → text quality (catches gibberish)
- `has_coordinates` → is there real GPS?
- `user_reports_total`, `user_reports_in_10min` → volume & burst behaviour
- `max_self_similarity` → did the user copy/paste their own reports? (Jaccard similarity)
- `max_speed_kmh` → implied travel speed between two reports (catches "teleporting")

**Priority features**:
- `report_count` → how many people reported it (more = more urgent)
- `has_danger` → contains danger words ("accident", "child", "fire", "flood"…)
- `age_days` → how long it's been open
- `desc_length` → description length
- `type_*` → the issue type, one-hot encoded (Pothole, Drainage, etc.)

---

## 6. Each model explained

### 6.1 Duplicate detection — TF-IDF + DBSCAN

**Idea:** two reports are the "same issue" only if they are **textually similar**
AND **physically close** (≤200 m, via the Haversine GPS distance) AND the **same
issue type**.

**How:**
1. **TF-IDF** converts each report's text into a vector weighting distinctive
   words. (This vectorizer is the saved artifact: `dup_vectorizer.joblib`.)
2. We measure **cosine distance** between every pair of reports.
3. Pairs that are a different type or far apart are forced to "not duplicate."
4. **DBSCAN** clusters the rest. DBSCAN is perfect here because it finds the
   number of clusters automatically and leaves one-off reports alone.

**Why it's good for the presentation:** unsupervised learning, a custom combined
distance metric (text + geography + category), evaluated with **pairwise
precision/recall/F1** and the **Adjusted Rand Index** (≈0.98).

### 6.2 Priority ranking — Random Forest (4-class)

**Idea:** predict one of `low / medium / high / critical` for each issue.

**Algorithm:** `RandomForestClassifier`, 300 trees, max depth 12,
`class_weight="balanced"`. Random Forests handle tabular data well and give us
**feature importances** for explainability.

**Honest results** (25% held-out test set, from `models/priority_metrics.json`):

| Class | Precision | Recall | F1 |
|-------|-----------|--------|-----|
| low | 0.73 | 0.80 | 0.77 |
| medium | 0.72 | 0.67 | 0.69 |
| high | 0.65 | 0.71 | 0.68 |
| critical | **0.87** | **0.83** | **0.85** |
| **Accuracy** | | | **0.74** |

~74% on a noisy 4-class problem is a **believable, honest** number. The most
important class — **critical** — is detected best. Confusing medium↔high is
expected because the labels themselves contain noise by design. Confusion matrix:
`reports/cm_priority.png`.

### 6.3 Fraud detection — Random Forest (binary)

**Idea:** flag fake/spam/abusive reports.

**Algorithm:** `RandomForestClassifier`, 200 trees, max depth 10,
`class_weight="balanced"` — important because fraud is **rare** (~3%), a
class-imbalance problem.

**Results** (from `models/fraud_metrics.json`):

| Class | Precision | Recall | F1 | Support |
|-------|-----------|--------|-----|---------|
| legit | 1.00 | 1.00 | 1.00 | 389 |
| fraud | 1.00 | 0.93 | 0.96 | 14 |
| **ROC-AUC** | | | **1.00** | |

Because fraud is rare, we report **precision/recall and ROC-AUC**, not just
accuracy (accuracy is misleading on imbalanced data — a model that says "never
fraud" would still score 97%). Our model catches **93% of fraud with zero false
positives** on the test set. Recall is 0.93 (not 1.0) on purpose: some fraudsters
were made *subtle* so the task stays honest. Confusion matrix: `reports/cm_fraud.png`.

> **If the professor asks "why are the scores so high?"** — Answer: we engineered
> strong behavioural features (burst rate, copy/paste similarity, travel speed)
> that genuinely separate fraud, and we kept it honest by adding subtle fraud
> cases (recall < 1.0) and label noise on priority. On messy real-world data we'd
> expect lower numbers; what transfers is the **methodology** — features, model
> choice, imbalance handling, and proper evaluation.

---

## 7. Serving the models — the FastAPI service

`ml/api/main.py` loads the three saved models **once** and exposes:

- `GET /health` → confirms the service and models are loaded.
- `POST /analyze` → the real work. It receives all claims and runs the full
  pipeline:
  1. **Cluster** duplicates (same TF-IDF + DBSCAN as training).
  2. For each cluster, run the **priority model** and blend its class
     probabilities into a smooth **0–100 score** so issues can be ranked.
  3. Run the **fraud model** on each report; a cluster's risk = its worst member.
     It returns **plain-English reasons** like *"4 reports within 10 minutes"* or
     *"implied travel 1200 km/h between reports."*
  4. Sort most-urgent first; resolved issues drop to low.

This is **Explainable AI**: the admin sees the model's confidence per priority
class and the exact signals behind a fraud flag — not just a mysterious number.

---

## 8. How to run it (quick reference)

```bash
pip install -r ml/requirements.txt           # install dependencies

python ml/data/generate_dataset.py           # (optional) regenerate data
python ml/src/train_duplicates.py            # train each model
python ml/src/train_priority.py
python ml/src/train_fraud.py
python ml/src/evaluate.py                     # (optional) save figures

cd ml/api && uvicorn main:app --reload --port 8000   # start the API
# interactive API docs: http://127.0.0.1:8000/docs
```

Connect the Flutter app:
```bash
flutter run                                                   # desktop/web/iOS sim (localhost)
flutter run --dart-define=ML_API_URL=http://10.0.2.2:8000     # Android emulator
```

---

## 9. Tech stack

| Layer | Tools |
|-------|-------|
| ML | scikit-learn 1.5 (Random Forest, TF-IDF, DBSCAN), pandas, numpy |
| Model files | joblib (`.joblib`) |
| Serving | FastAPI + Uvicorn |
| Figures | matplotlib |
| App client | Flutter (`http` → `MlApiService`) |

---

## 10. One-paragraph summary (for the slide / intro)

> Safer City's admin console is powered by three trained scikit-learn models
> served through a FastAPI microservice. An **unsupervised TF-IDF + DBSCAN**
> pipeline groups duplicate reports of the same issue; a **Random Forest
> multi-class classifier** ranks each issue's priority (≈74% accuracy, best on
> the critical class); and a **Random Forest binary classifier** detects fraud
> on imbalanced data (ROC-AUC ≈ 1.0, 93% recall with zero false positives, using
> behavioural signals like report bursts, copy/paste similarity, and impossible
> travel speed). Feature engineering is shared between training and serving to
> eliminate train/serve skew, every prediction is explainable, and the Flutter
> app gracefully falls back to an on-device baseline if the service is offline.
```
