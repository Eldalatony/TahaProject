"""
Consolidated evaluation: reproduces the test splits, prints metrics, and saves
confusion-matrix figures to ml/reports/ for inclusion in the course report.

Run (after training):  python ml/src/evaluate.py
"""

import os

import joblib
import matplotlib
matplotlib.use("Agg")
import matplotlib.pyplot as plt
import pandas as pd
from sklearn.metrics import ConfusionMatrixDisplay, classification_report
from sklearn.model_selection import train_test_split

from features import (FRAUD_FEATURES, PRIORITY_CLASSES, PRIORITY_FEATURES,
                      build_fraud_features, build_priority_features)

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data", "claims.csv")
MODELS = os.path.join(HERE, "..", "models")
REPORTS = os.path.join(HERE, "..", "reports")


def _save_cm(disp, title, fname):
    os.makedirs(REPORTS, exist_ok=True)
    disp.plot(cmap="Blues", colorbar=False)
    plt.title(title)
    plt.tight_layout()
    path = os.path.join(REPORTS, fname)
    plt.savefig(path, dpi=130)
    plt.close()
    print(f"  saved {path}")


def eval_fraud(df):
    feats = build_fraud_features(df)
    y = feats["claim_id"].map(dict(zip(df["claim_id"], df["is_fraud"]))).astype(int)
    X = feats[FRAUD_FEATURES]
    _, X_te, _, y_te = train_test_split(
        X, y, test_size=0.25, random_state=42, stratify=y)
    clf = joblib.load(os.path.join(MODELS, "fraud_model.joblib"))
    pred = clf.predict(X_te)
    print("\n[FRAUD]")
    print(classification_report(y_te, pred, target_names=["legit", "fraud"]))
    _save_cm(ConfusionMatrixDisplay.from_predictions(
        y_te, pred, display_labels=["legit", "fraud"]),
        "Fraud detection — confusion matrix", "cm_fraud.png")


def eval_priority(df):
    df = df.rename(columns={"report_count_true": "report_count"})
    X = build_priority_features(df)
    y = df["priority_label"]
    _, X_te, _, y_te = train_test_split(
        X, y, test_size=0.25, random_state=42, stratify=y)
    clf = joblib.load(os.path.join(MODELS, "priority_model.joblib"))
    pred = clf.predict(X_te)
    labels = [c for c in PRIORITY_CLASSES if c in set(y)]
    print("\n[PRIORITY]")
    print(classification_report(y_te, pred, labels=labels))
    _save_cm(ConfusionMatrixDisplay.from_predictions(
        y_te, pred, labels=labels, display_labels=labels),
        "Priority ranking — confusion matrix", "cm_priority.png")


def main():
    df = pd.read_csv(DATA)
    eval_fraud(df)
    eval_priority(df)
    print("\nFigures written to ml/reports/.")


if __name__ == "__main__":
    main()
