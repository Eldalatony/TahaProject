"""
Priority ranking model — multi-class classification (RandomForest).

Predicts one of {low, medium, high, critical} from issue type, duplicate
report count, danger keywords, age, and description length.

Run:  python ml/src/train_priority.py
"""

import json
import os

import joblib
import pandas as pd
from sklearn.ensemble import RandomForestClassifier
from sklearn.metrics import classification_report, confusion_matrix
from sklearn.model_selection import train_test_split

from features import (PRIORITY_CLASSES, PRIORITY_FEATURES,
                      build_priority_features)

HERE = os.path.dirname(os.path.abspath(__file__))
DATA = os.path.join(HERE, "..", "data", "claims.csv")
MODELS = os.path.join(HERE, "..", "models")


def main():
    df = pd.read_csv(DATA)
    # The model uses the *observed* duplicate count as a feature.
    df = df.rename(columns={"report_count_true": "report_count"})

    X = build_priority_features(df)
    y = df["priority_label"]

    X_train, X_test, y_train, y_test = train_test_split(
        X, y, test_size=0.25, random_state=42, stratify=y)

    clf = RandomForestClassifier(
        n_estimators=300, max_depth=12, class_weight="balanced",
        random_state=42)
    clf.fit(X_train, y_train)
    pred = clf.predict(X_test)

    labels = [c for c in PRIORITY_CLASSES if c in set(y)]
    print("=" * 60)
    print("PRIORITY RANKING  (RandomForestClassifier, 4-class)")
    print("=" * 60)
    print(classification_report(y_test, pred, labels=labels))
    print("Confusion matrix [rows=true, cols=pred], order =", labels)
    print(confusion_matrix(y_test, pred, labels=labels))
    print("\nFeature importances:")
    for name, imp in sorted(zip(PRIORITY_FEATURES, clf.feature_importances_),
                            key=lambda x: -x[1]):
        print(f"  {name:22s} {imp:.3f}")

    os.makedirs(MODELS, exist_ok=True)
    joblib.dump(clf, os.path.join(MODELS, "priority_model.joblib"))
    with open(os.path.join(MODELS, "priority_metrics.json"), "w") as f:
        json.dump(classification_report(
            y_test, pred, labels=labels, output_dict=True), f, indent=2)
    print(f"\nSaved -> {os.path.join(MODELS, 'priority_model.joblib')}")


if __name__ == "__main__":
    main()
