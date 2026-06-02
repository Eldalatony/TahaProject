"""
Fraud detection model — binary classification (RandomForest).

Trains on behavioural features (report velocity, self-similarity, text quality,
implied travel speed, GPS presence) to predict the `is_fraud` label.

Run:  python ml/src/train_fraud.py
"""

import json
import os

import joblib
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import (classification_report, confusion_matrix,
                             roc_auc_score)
from sklearn.model_selection import train_test_split

from features import FRAUD_FEATURES, build_fraud_features

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data", "claims.csv")
MODELS = os.path.join(HERE, "..", "models")


def main():
    df = pd.read_csv(DATA)

    feats = build_fraud_features(df)
    # align labels to the feature rows by claim_id
    label_map = dict(zip(df["claim_id"], df["is_fraud"]))
    y = feats["claim_id"].map(label_map).astype(int)
    X = feats[FRAUD_FEATURES]

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.25, random_state=42, stratify=y)

    clf = RandomForestClassifier(
        n_estimators=200, max_depth=10, class_weight="balanced",
        random_state=42)
    clf.fit(X_train, y_train)

    pred = clf.predict(X_test)
    proba = clf.predict_proba(X_test)[:, 1]

    print("=" * 60)
    print("FRAUD DETECTION  (RandomForestClassifier)")
    print("=" * 60)
    print(classification_report(y_test, pred, target_names=["legit", "fraud"]))
    print("Confusion matrix [rows=true, cols=pred]:")
    print(confusion_matrix(y_test, pred))
    auc = roc_auc_score(y_test, proba)
    print(f"ROC-AUC: {auc:.3f}")
    print("\nFeature importances:")
    for name, imp in sorted(zip(FRAUD_FEATURES, clf.feature_importances_),
                            key=lambda x: -x[1]):
        print(f"  {name:24s} {imp:.3f}")

    os.makedirs(MODELS, exist_ok=True)
    joblib.dump(clf, os.path.join(MODELS, "fraud_model.joblib"))
    with open(os.path.join(MODELS, "fraud_metrics.json"), "w") as f:
        json.dump({
            "roc_auc": round(auc, 4),
            "report": classification_report(
                y_test, pred, target_names=["legit", "fraud"],
                output_dict=True),
        }, f, indent=2)
    print(f"\nSaved -> {os.path.join(MODELS, 'fraud_model.joblib')}")


if __name__ == "__main__":
    main()
