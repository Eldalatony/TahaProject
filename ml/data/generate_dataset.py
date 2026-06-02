"""
Synthetic dataset generator for the Safer City ML models.

Produces a labeled CSV of civic-issue "claims" with three ground-truth labels:
  - is_fraud        (0/1)            -> fraud detection (binary classification)
  - priority_label  (low..critical)  -> priority ranking (multi-class)
  - dup_group       (int id)         -> duplicate detection (clustering ground truth)

The generative process deliberately mirrors real reporting behaviour so the
models have learnable structure, then noise is added so the task is non-trivial
(otherwise a model would score a meaningless 100%).

Run:  python ml/data/generate_dataset.py
Output: ml/data/claims.csv
"""

import csv
import os
import random
from datetime import datetime, timedelta

random.seed(42)

# ── Domain vocabulary ────────────────────────────────────────────────────────

ISSUE_TYPES = [
    "Pothole",
    "Street Lighting",
    "Damaged Signage",
    "Road Obstruction",
    "Drainage Issue",
    "Other",
]

# Base severity per type drives the *true* priority (with noise added later).
TYPE_SEVERITY = {
    "Road Obstruction": 0.85,
    "Drainage Issue": 0.75,
    "Pothole": 0.60,
    "Damaged Signage": 0.45,
    "Street Lighting": 0.35,
    "Other": 0.30,
}

DANGER_WORDS = [
    "accident", "child", "injury", "danger", "flood", "blocked",
    "fire", "collapse", "emergency", "school",
]

TITLE_TEMPLATES = {
    "Pothole": ["Large pothole", "Deep pothole on road", "Pothole damaging cars"],
    "Street Lighting": ["Street light out", "Broken lamp post", "Dark street at night"],
    "Damaged Signage": ["Bent stop sign", "Missing road sign", "Faded signage"],
    "Road Obstruction": ["Fallen tree blocking road", "Debris on highway", "Road blocked"],
    "Drainage Issue": ["Blocked drain", "Flooded street", "Overflowing sewer"],
    "Other": ["General issue", "Maintenance needed", "Public hazard"],
}

DESC_PHRASES = {
    "Pothole": "There is a pothole on the road surface causing problems for vehicles",
    "Street Lighting": "The street light has stopped working and the area is very dark",
    "Damaged Signage": "A road sign is damaged and hard to read for drivers",
    "Road Obstruction": "Something is blocking the road and traffic cannot pass",
    "Drainage Issue": "Water is not draining and the street is flooding badly",
    "Other": "There is a public issue that needs the attention of the council",
}

# City centre; reports scatter around it.
CITY_LAT, CITY_LNG = 30.0444, 31.2357  # (Cairo, arbitrary)

# Most real citizens report only once; a long tail report a few times. Using a
# large user pool against ~900 events makes single-report users the common case,
# which matches what the model sees at serving time (avoids train/serve skew).
NUM_LEGIT_USERS = 700
NUM_FRAUD_USERS = 12
START = datetime(2026, 1, 1, 8, 0, 0)


def rand_coord():
    return (
        round(CITY_LAT + random.uniform(-0.15, 0.15), 5),
        round(CITY_LNG + random.uniform(-0.15, 0.15), 5),
    )


def maybe_danger(text, p):
    if random.random() < p:
        return text + " " + random.choice(DANGER_WORDS)
    return text


def make_description(issue_type, danger_p):
    base = DESC_PHRASES[issue_type]
    # light paraphrase: drop/duplicate a couple words so duplicates aren't identical
    words = base.split()
    if random.random() < 0.4 and len(words) > 6:
        i = random.randrange(len(words))
        words.pop(i)
    text = " ".join(words)
    return maybe_danger(text, danger_p)


def true_priority(issue_type, report_count, has_danger, age_days):
    """Continuous 'true' importance -> bucketed label (with noise)."""
    score = TYPE_SEVERITY[issue_type]
    score += min(report_count - 1, 6) * 0.06      # more reports -> more urgent
    score += 0.18 if has_danger else 0.0
    score += min(age_days, 6) * 0.02
    score += random.gauss(0, 0.07)                # label noise
    if score >= 0.95:
        return "critical"
    if score >= 0.70:
        return "high"
    if score >= 0.45:
        return "medium"
    return "low"


def main():
    rows = []
    dup_group = 0
    claim_id = 0
    t = START

    legit_users = [f"user_{i}" for i in range(NUM_LEGIT_USERS)]
    fraud_users = [f"fraud_{i}" for i in range(NUM_FRAUD_USERS)]

    # ── Legitimate reports, some of which form duplicate clusters ────────────
    for _ in range(900):
        t += timedelta(minutes=random.randint(2, 90))
        issue_type = random.choices(
            ISSUE_TYPES, weights=[25, 20, 12, 14, 16, 13]
        )[0]
        lat, lng = rand_coord()
        cluster_size = 1
        if random.random() < 0.18:           # 18% spawn a duplicate cluster
            cluster_size = random.randint(2, 6)

        dup_group += 1
        base_title = random.choice(TITLE_TEMPLATES[issue_type])
        for k in range(cluster_size):
            user = random.choice(legit_users)
            # duplicates: same type, nearby coords, similar text, different users
            jlat = round(lat + random.uniform(-0.0008, 0.0008), 5)
            jlng = round(lng + random.uniform(-0.0008, 0.0008), 5)
            desc = make_description(issue_type, danger_p=0.22)
            ct = t + timedelta(minutes=random.randint(0, 240) if k else 0)
            rows.append({
                "claim_id": f"c{claim_id}",
                "citizen_id": user,
                "title": base_title,
                "description": desc,
                "issue_type": issue_type,
                "lat": jlat,
                "lng": jlng,
                "created_at": ct.isoformat(),
                "is_fraud": 0,
                "dup_group": dup_group if cluster_size > 1 else -1,
            })
            claim_id += 1

    # ── Legit "power users" + rapid multi-reports (realistic overlap) ────────
    # Active citizens who file many reports, sometimes several within minutes
    # (e.g. spotting several potholes on one commute). This deliberately
    # overlaps with fraud signals so the classifier can't separate on volume
    # or burst alone.
    power_users = random.sample(legit_users, 18)
    for pu in power_users:
        sessions = random.randint(2, 5)
        for _ in range(sessions):
            st = START + timedelta(days=random.randint(0, 40),
                                   hours=random.randint(0, 20),
                                   minutes=random.randint(0, 59))
            in_burst = random.random() < 0.5
            m = random.randint(3, 5) if in_burst else random.randint(1, 2)
            for _ in range(m):
                it = random.choice(ISSUE_TYPES)
                lat, lng = rand_coord()
                ct = st + timedelta(minutes=random.randint(0, 9)
                                    if in_burst else random.randint(0, 300))
                rows.append({
                    "claim_id": f"c{claim_id}",
                    "citizen_id": pu,
                    "title": random.choice(TITLE_TEMPLATES[it]),
                    "description": make_description(it, danger_p=0.2),
                    "issue_type": it,
                    "lat": round(lat, 5),
                    "lng": round(lng, 5),
                    "created_at": ct.isoformat(),
                    "is_fraud": 0,
                    "dup_group": -1,
                })
                claim_id += 1

    # ── Fraudulent reports: bursts, self-duplication, gibberish, teleport ────
    # Some fraudsters are "obvious", others are deliberately subtle (small bursts,
    # paraphrased self-dupes) so they blend into the legit power users above.
    for fu in fraud_users:
        burst_start = START + timedelta(days=random.randint(0, 40),
                                        hours=random.randint(0, 20))
        pattern = random.choice(["burst", "selfdup", "gibberish", "teleport"])
        subtle = random.random() < 0.45
        n = random.randint(3, 4) if subtle else random.randint(5, 9)
        base_type = random.choice(ISSUE_TYPES)
        base_desc = make_description(base_type, danger_p=0.1)
        base_lat, base_lng = rand_coord()
        for k in range(n):
            if pattern == "burst":
                span = 9 if subtle else 5
                ct = burst_start + timedelta(minutes=random.randint(0, span))
                desc = make_description(base_type, danger_p=0.1)
                lat, lng = rand_coord()
            elif pattern == "selfdup":
                ct = burst_start + timedelta(minutes=random.randint(0, 600))
                # subtle fraud paraphrases instead of copying verbatim
                desc = (make_description(base_type, danger_p=0.1)
                        if subtle else base_desc)
                lat, lng = base_lat, base_lng
            elif pattern == "gibberish":
                ct = burst_start + timedelta(minutes=random.randint(0, 600))
                desc = random.choice(["aaaa", "....", "asdf asdf", "x", "!!!!"]
                                     if not subtle
                                     else ["broken", "issue here", "fix it"])
                lat, lng = rand_coord()
            else:  # teleport: impossible travel
                ct = burst_start + timedelta(minutes=k * 3)
                desc = make_description(base_type, danger_p=0.1)
                # subtle teleport is "only" ~120km (still fast but less extreme)
                jump = 1.0 if subtle else 4.0
                lat, lng = (rand_coord() if k % 2 == 0
                            else (CITY_LAT + jump, CITY_LNG + jump))
            rows.append({
                "claim_id": f"c{claim_id}",
                "citizen_id": fu,
                "title": random.choice(TITLE_TEMPLATES[base_type]),
                "description": desc,
                "issue_type": base_type,
                "lat": round(lat, 5),
                "lng": round(lng, 5),
                "created_at": ct.isoformat(),
                "is_fraud": 1,
                "dup_group": -1,
            })
            claim_id += 1

    # ── Derive priority label using cluster sizes ────────────────────────────
    # report_count = how many rows share the same dup_group (>=1).
    from collections import Counter
    group_counts = Counter(r["dup_group"] for r in rows if r["dup_group"] != -1)
    for r in rows:
        rc = group_counts.get(r["dup_group"], 1) if r["dup_group"] != -1 else 1
        has_danger = any(w in r["description"].lower() for w in DANGER_WORDS)
        age_days = random.uniform(0, 8)
        r["report_count_true"] = rc
        r["age_days"] = round(age_days, 2)
        r["priority_label"] = true_priority(
            r["issue_type"], rc, has_danger, age_days)

    random.shuffle(rows)

    out_dir = os.path.dirname(os.path.abspath(__file__))
    out_path = os.path.join(out_dir, "claims.csv")
    fields = [
        "claim_id", "citizen_id", "title", "description", "issue_type",
        "lat", "lng", "created_at", "report_count_true", "age_days",
        "is_fraud", "priority_label", "dup_group",
    ]
    with open(out_path, "w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=fields)
        w.writeheader()
        w.writerows(rows)

    frauds = sum(r["is_fraud"] for r in rows)
    print(f"Wrote {len(rows)} claims -> {out_path}")
    print(f"  fraud: {frauds} ({frauds/len(rows):.1%}), "
          f"duplicate-group rows: {sum(1 for r in rows if r['dup_group'] != -1)}")
    from collections import Counter as C
    print("  priority distribution:",
          dict(C(r["priority_label"] for r in rows)))


if __name__ == "__main__":
    main()
