"""
Feature engineering shared by training scripts and the FastAPI service.

Keeping this in one place guarantees the API computes features exactly the way
the models were trained — the single most common source of train/serve skew.
"""

from datetime import datetime
from math import radians, sin, cos, atan2, sqrt

import numpy as np
import pandas as pd

DANGER_WORDS = {
    "accident", "child", "children", "injury", "injured", "danger",
    "dangerous", "flood", "flooding", "blocked", "fire", "collapse",
    "collapsed", "emergency", "urgent", "school", "gas", "leak",
}

ISSUE_TYPES = [
    "Pothole", "Street Lighting", "Damaged Signage",
    "Road Obstruction", "Drainage Issue", "Other",
]

PRIORITY_CLASSES = ["low", "medium", "high", "critical"]

# Columns the fraud model consumes, in fixed order.
FRAUD_FEATURES = [
    "desc_length",
    "unique_char_ratio",
    "token_count",
    "has_coordinates",
    "user_reports_total",
    "user_reports_in_10min",
    "max_self_similarity",
    "max_speed_kmh",
]

# Columns the priority model consumes, in fixed order.
PRIORITY_FEATURES = [
    "report_count",
    "has_danger",
    "age_days",
    "desc_length",
] + [f"type_{t}" for t in ISSUE_TYPES]


# ── helpers ──────────────────────────────────────────────────────────────────

def haversine_km(lat1, lng1, lat2, lng2):
    if any(pd.isna(v) for v in (lat1, lng1, lat2, lng2)):
        return np.nan
    r = 6371.0
    dlat = radians(lat2 - lat1)
    dlng = radians(lng2 - lng1)
    a = sin(dlat / 2) ** 2 + cos(radians(lat1)) * cos(radians(lat2)) * sin(dlng / 2) ** 2
    return r * 2 * atan2(sqrt(a), sqrt(1 - a))


def _tokens(text):
    return [w for w in "".join(
        c.lower() if c.isalnum() else " " for c in str(text)
    ).split() if len(w) > 1]


def jaccard(a, b):
    sa, sb = set(_tokens(a)), set(_tokens(b))
    if not sa and not sb:
        return 1.0
    if not sa or not sb:
        return 0.0
    return len(sa & sb) / len(sa | sb)


def _has_danger(text):
    return int(any(w in set(_tokens(text)) for w in DANGER_WORDS))


def _unique_char_ratio(text):
    s = str(text).replace(" ", "")
    if not s:
        return 0.0
    return len(set(s)) / len(s)


# ── fraud features (need per-user context) ───────────────────────────────────

def build_fraud_features(df: pd.DataFrame) -> pd.DataFrame:
    """df must have: citizen_id, description, lat, lng, created_at."""
    df = df.copy()
    df["created_at"] = pd.to_datetime(df["created_at"])
    rows = []
    for uid, g in df.groupby("citizen_id"):
        g = g.sort_values("created_at")
        recs = g.to_dict("records")
        for i, r in enumerate(recs):
            t = r["created_at"]
            within10 = sum(
                1 for o in recs
                if abs((o["created_at"] - t).total_seconds()) <= 600
            )
            # max text similarity to this user's OTHER reports
            sims = [jaccard(r["description"], o["description"])
                    for j, o in enumerate(recs) if j != i]
            max_sim = max(sims) if sims else 0.0
            # max implied travel speed to a near-in-time report
            max_speed = 0.0
            for j, o in enumerate(recs):
                if j == i:
                    continue
                dt_h = abs((o["created_at"] - t).total_seconds()) / 3600.0
                if dt_h == 0:
                    continue
                km = haversine_km(r["lat"], r["lng"], o["lat"], o["lng"])
                if not np.isnan(km):
                    max_speed = max(max_speed, km / dt_h)
            rows.append({
                "claim_id": r.get("claim_id"),
                "desc_length": len(str(r["description"])),
                "unique_char_ratio": _unique_char_ratio(r["description"]),
                "token_count": len(_tokens(r["description"])),
                "has_coordinates": int(not (pd.isna(r["lat"]) or pd.isna(r["lng"]))),
                "user_reports_total": len(recs),
                "user_reports_in_10min": within10,
                "max_self_similarity": max_sim,
                "max_speed_kmh": min(max_speed, 5000.0),  # clip extreme values
            })
    out = pd.DataFrame(rows)
    return out


# ── priority features ────────────────────────────────────────────────────────

def build_priority_features(df: pd.DataFrame) -> pd.DataFrame:
    """df must have: description, issue_type, report_count, age_days."""
    df = df.copy()
    feat = pd.DataFrame()
    feat["report_count"] = df["report_count"].astype(float)
    feat["has_danger"] = df["description"].apply(_has_danger)
    feat["age_days"] = df["age_days"].astype(float)
    feat["desc_length"] = df["description"].apply(lambda s: len(str(s)))
    for t in ISSUE_TYPES:
        feat[f"type_{t}"] = (df["issue_type"] == t).astype(int)
    return feat[PRIORITY_FEATURES]
