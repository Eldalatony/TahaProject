"""
Duplicate detection — TF-IDF text vectorization + DBSCAN clustering.

Approach: vectorize claim text with TF-IDF, then cluster reports that are both
textually similar (cosine distance) AND of the same issue type / nearby. Here we
fit and persist the TF-IDF vectorizer (the learned artifact) and evaluate the
clustering against the synthetic `dup_group` ground truth using pairwise
precision / recall / F1 and the Adjusted Rand Index.

Run:  python ml/src/train_duplicates.py
"""

import os

import joblib
import numpy as np
import pandas as pd
from sklearn.cluster import DBSCAN
from sklearn.feature_extraction.text import TfidfVectorizer
from sklearn.metrics import adjusted_rand_score
from sklearn.metrics.pairwise import cosine_distances

from features import haversine_km

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data", "claims.csv")
MODELS = os.path.join(HERE, "..", "models")

# A pair is "duplicate" when textually close AND physically close AND same type.
COSINE_EPS = 0.45      # DBSCAN distance threshold on combined metric
MAX_METERS = 200.0


def combined_distance(tfidf, df):
    """Distance matrix mixing text + geography + type into one metric."""
    text_d = cosine_distances(tfidf)            # 0..1
    n = len(df)
    lat = df["lat"].to_numpy()
    lng = df["lng"].to_numpy()
    types = df["issue_type"].to_numpy()
    D = text_d.copy()
    for i in range(n):
        for j in range(i + 1, n):
            # different type or far away -> force "not a duplicate"
            far = False
            if types[i] != types[j]:
                far = True
            else:
                km = haversine_km(lat[i], lng[i], lat[j], lng[j])
                if np.isnan(km) or km * 1000 > MAX_METERS:
                    far = True
            if far:
                D[i, j] = D[j, i] = 1.0
    return D


def pairwise_prf(true_groups, pred_labels):
    """Pair-counting precision/recall/F1 over same-cluster decisions."""
    n = len(true_groups)
    tp = fp = fn = 0
    for i in range(n):
        for j in range(i + 1, n):
            same_true = (true_groups[i] != -1 and true_groups[i] == true_groups[j])
            same_pred = (pred_labels[i] != -1 and pred_labels[i] == pred_labels[j])
            if same_true and same_pred:
                tp += 1
            elif same_pred and not same_true:
                fp += 1
            elif same_true and not same_pred:
                fn += 1
    prec = tp / (tp + fp) if tp + fp else 0.0
    rec = tp / (tp + fn) if tp + fn else 0.0
    f1 = 2 * prec * rec / (prec + rec) if prec + rec else 0.0
    return prec, rec, f1


def main():
    df = pd.read_csv(DATA).reset_index(drop=True)
    # Evaluate on a manageable subset (pairwise metrics are O(n^2)).
    df = df.sample(n=min(700, len(df)), random_state=42).reset_index(drop=True)

    text = (df["title"].fillna("") + " " + df["description"].fillna("")).tolist()
    vectorizer = TfidfVectorizer(stop_words="english", min_df=2)
    tfidf = vectorizer.fit_transform(text)

    D = combined_distance(tfidf.toarray(), df)
    labels = DBSCAN(eps=COSINE_EPS, min_samples=2,
                    metric="precomputed").fit_predict(D)

    true_groups = df["dup_group"].to_numpy()
    prec, rec, f1 = pairwise_prf(true_groups, labels)
    ari = adjusted_rand_score(
        [g if g != -1 else -(i + 1) for i, g in enumerate(true_groups)],
        [l if l != -1 else -(i + 1000) for i, l in enumerate(labels)],
    )
    n_clusters = len(set(labels)) - (1 if -1 in labels else 0)

    print("=" * 60)
    print("DUPLICATE DETECTION  (TF-IDF + DBSCAN)")
    print("=" * 60)
    print(f"Evaluated on {len(df)} claims, found {n_clusters} duplicate clusters")
    print(f"Pairwise precision: {prec:.3f}")
    print(f"Pairwise recall:    {rec:.3f}")
    print(f"Pairwise F1:        {f1:.3f}")
    print(f"Adjusted Rand Index:{ari:.3f}")

    os.makedirs(MODELS, exist_ok=True)
    joblib.dump(vectorizer, os.path.join(MODELS, "dup_vectorizer.joblib"))
    print(f"\nSaved -> {os.path.join(MODELS, 'dup_vectorizer.joblib')}")


if __name__ == "__main__":
    main()
