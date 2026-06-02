"""
FastAPI inference service for the Safer City ML models.

Loads the three trained artifacts and exposes a single /analyze endpoint that
the Flutter admin app calls with all current claims. It returns, per detected
issue cluster: the duplicate grouping, a model-derived priority, and a fraud
assessment — mirroring the app's existing AnalyzedClaim structure so the UI is
unchanged.

Run:  uvicorn main:app --reload --port 8000      (from ml/api/)
Docs: http://127.0.0.1:8000/docs
"""

import os
import sys
from datetime import datetime, timezone

import joblib
import numpy as np
import pandas as pd
from fastapi import FastAPI
from fastapi.middleware.cors import CORSMiddleware
from pydantic import BaseModel
from sklearn.cluster import DBSCAN
from sklearn.metrics.pairwise import cosine_distances

# make ml/src importable
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, "..", "src"))
from features import (  # noqa: E402
    FRAUD_FEATURES, PRIORITY_FEATURES, build_fraud_features,
    build_priority_features, haversine_km)

MODELS = os.path.join(HERE, "..", "models")
fraud_model = joblib.load(os.path.join(MODELS, "fraud_model.joblib"))
priority_model = joblib.load(os.path.join(MODELS, "priority_model.joblib"))
dup_vectorizer = joblib.load(os.path.join(MODELS, "dup_vectorizer.joblib"))

# Map class -> representative numeric value so we can turn the 4-class
# prediction into a smooth, sortable 0..100 priority score.
CLASS_VALUE = {"low": 20.0, "medium": 45.0, "high": 70.0, "critical": 92.0}

COSINE_EPS = 0.45
MAX_METERS = 200.0

app = FastAPI(title="Safer City ML API", version="1.0.0")
app.add_middleware(
    CORSMiddleware, allow_origins=["*"], allow_methods=["*"],
    allow_headers=["*"])


# ── request / response schemas ───────────────────────────────────────────────

class Claim(BaseModel):
    id: str
    citizenId: str = ""
    title: str = ""
    description: str = ""
    issueType: str = ""
    status: str = "reported"
    location: str = ""          # "lat, lng" or free text
    createdAt: str | None = None  # ISO 8601


class AnalyzeRequest(BaseModel):
    claims: list[Claim]


# ── helpers ──────────────────────────────────────────────────────────────────

def _parse_latlng(loc: str):
    try:
        parts = [p.strip() for p in loc.split(",")]
        if len(parts) != 2:
            return (np.nan, np.nan)
        lat, lng = float(parts[0]), float(parts[1])
        if -90 <= lat <= 90 and -180 <= lng <= 180:
            return (lat, lng)
    except Exception:
        pass
    return (np.nan, np.nan)


def _to_df(claims: list[Claim]) -> pd.DataFrame:
    recs = []
    for c in claims:
        lat, lng = _parse_latlng(c.location)
        recs.append({
            "claim_id": c.id,
            "citizen_id": c.citizenId,
            "title": c.title,
            "description": c.description,
            "issue_type": c.issueType,
            "status": c.status,
            "lat": lat,
            "lng": lng,
            "created_at": c.createdAt or datetime.now(timezone.utc).isoformat(),
        })
    return pd.DataFrame(recs)


def _cluster(df: pd.DataFrame) -> np.ndarray:
    """Return a cluster label per row (-1 = singleton)."""
    n = len(df)
    if n < 2:
        return np.array([-1] * n)
    text = (df["title"].fillna("") + " " + df["description"].fillna("")).tolist()
    tfidf = dup_vectorizer.transform(text).toarray()
    D = cosine_distances(tfidf)
    lat = df["lat"].to_numpy()
    lng = df["lng"].to_numpy()
    types = df["issue_type"].to_numpy()
    for i in range(n):
        for j in range(i + 1, n):
            far = types[i] != types[j]
            if not far:
                km = haversine_km(lat[i], lng[i], lat[j], lng[j])
                if np.isnan(km) or km * 1000 > MAX_METERS:
                    far = True
            if far:
                D[i, j] = D[j, i] = 1.0
    return DBSCAN(eps=COSINE_EPS, min_samples=2,
                  metric="precomputed").fit_predict(D)


def _fraud_signals(frow: pd.Series) -> list[str]:
    """Human-readable signals behind the model's fraud score (transparency)."""
    s = []
    if frow["user_reports_in_10min"] > 3:
        s.append(f"{int(frow['user_reports_in_10min'])} reports within 10 minutes")
    if frow["max_self_similarity"] >= 0.7:
        s.append("near-identical repeat report from same user")
    if frow["unique_char_ratio"] < 0.25 or frow["token_count"] <= 1:
        s.append("low-quality / spammy description")
    if frow["max_speed_kmh"] > 300:
        s.append(f"implied travel {int(frow['max_speed_kmh'])} km/h between reports")
    if frow["has_coordinates"] == 0:
        s.append("no verifiable GPS coordinates")
    return s


# ── endpoints ────────────────────────────────────────────────────────────────

@app.get("/health")
def health():
    return {"status": "ok", "models": ["fraud", "priority", "duplicates"]}


@app.post("/analyze")
def analyze(req: AnalyzeRequest):
    if not req.claims:
        return {"clusters": []}

    df = _to_df(req.claims).reset_index(drop=True)

    # 1) duplicate clustering
    labels = _cluster(df)
    df["cluster"] = labels

    # 2) fraud per claim (uses per-user context)
    ffeat = build_fraud_features(df).set_index("claim_id")
    fproba = fraud_model.predict_proba(ffeat[FRAUD_FEATURES])[:, 1]
    ffeat["fraud_proba"] = fproba

    # group rows into clusters (singletons each become their own group)
    groups: dict = {}
    for idx, row in df.iterrows():
        key = f"c{int(row['cluster'])}" if row["cluster"] != -1 else f"s{idx}"
        groups.setdefault(key, []).append(idx)

    now = datetime.now(timezone.utc)
    out = []
    for _, idxs in groups.items():
        members = df.loc[idxs]
        # representative = earliest report
        members = members.assign(
            _t=pd.to_datetime(members["created_at"], utc=True, errors="coerce"))
        members = members.sort_values("_t")
        rep = members.iloc[0]
        report_count = len(members)

        if rep["status"] == "resolved":
            score, label = 0.0, "low"
            proba = {}
        else:
            age_days = max(
                (now - members["_t"].min().to_pydatetime()).total_seconds()
                / 86400.0, 0.0)
            prow = pd.DataFrame([{
                "description": rep["description"],
                "issue_type": rep["issue_type"],
                "report_count": report_count,
                "age_days": age_days,
            }])
            pf = build_priority_features(prow)[PRIORITY_FEATURES]
            classes = list(priority_model.classes_)
            p = priority_model.predict_proba(pf)[0]
            proba = {cls: round(float(pp), 3) for cls, pp in zip(classes, p)}
            label = priority_model.predict(pf)[0]
            # smooth sortable score = expected class value
            score = float(sum(CLASS_VALUE[c] * proba.get(c, 0) for c in CLASS_VALUE))

        # fraud = worst member
        member_ids = members["claim_id"].tolist()
        member_fproba = [float(ffeat.loc[mid, "fraud_proba"])
                         for mid in member_ids if mid in ffeat.index]
        risk = max(member_fproba) * 100 if member_fproba else 0.0
        worst_id = member_ids[int(np.argmax(member_fproba))] if member_fproba else None
        reasons = _fraud_signals(ffeat.loc[worst_id]) if worst_id else []
        flevel = ("high" if risk >= 60 else "medium" if risk >= 30
                  else "low" if risk > 5 else "none")

        out.append({
            "representativeId": rep["claim_id"],
            "memberIds": member_ids,
            "reportCount": report_count,
            "priority": {
                "label": label,
                "score": round(score, 1),
                "proba": proba,
            },
            "fraud": {
                "riskScore": round(risk, 1),
                "level": flevel,
                "flagged": flevel in ("medium", "high"),
                "reasons": reasons,
            },
        })

    out.sort(key=lambda x: x["priority"]["score"], reverse=True)
    return {"clusters": out}
