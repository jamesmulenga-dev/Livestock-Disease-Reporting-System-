import json
import numpy as np
from datetime import datetime, timedelta
from firebase_functions import https_fn, firestore_fn
from firebase_admin import initialize_app, firestore
from sklearn.ensemble import IsolationForest

initialize_app()

@firestore_fn.on_document_created(document="health_reports/{reportId}")
def analyse_report(event: firestore_fn.Event) -> None:
    """
    Triggered when a new health report is submitted.
    Analyses recent reports from the same district using
    Isolation Forest to detect anomalies (outbreaks).
    """
    db = firestore.client()

    # Get the new report data
    report_data = event.data.to_dict()
    district = report_data.get("district", "")
    new_symptoms = report_data.get("symptoms", [])
    report_id = event.params["reportId"]

    if not district:
        return

    # Get all reports from the same district in the last 7 days
    seven_days_ago = datetime.utcnow() - timedelta(days=7)

    reports_ref = db.collection("health_reports") \
        .where("district", "==", district) \
        .where("createdAt", ">=", seven_days_ago) \
        .stream()

    reports = []
    for doc in reports_ref:
        data = doc.to_dict()
        reports.append(data)

    # Need at least 5 reports to run anomaly detection
    if len(reports) < 5:
        # Simple rule-based fallback — 3+ reports in 7 days = flag
        if len(reports) >= 3:
            _create_alert(
                db=db,
                district=district,
                report_data=report_data,
                report_id=report_id,
                method="Rule-based (insufficient data for ML)",
                anomaly_score=None,
                reports_count=len(reports),
            )
        return

    # ── Build feature matrix for Isolation Forest ─────────────────────────
    # Features: number of symptoms, number of affected animals, hour of day
    all_symptoms = [
        "Fever / High Temperature",
        "Loss of Appetite",
        "Diarrhoea",
        "Nasal Discharge",
        "Coughing / Difficulty Breathing",
        "Lameness / Unable to Walk",
        "Skin Lesions / Blisters",
        "Sudden Death",
        "Swollen Lymph Nodes",
        "Unusual Behaviour",
    ]

    def report_to_features(r):
        symptoms = r.get("symptoms", [])
        symptom_vector = [1 if s in symptoms else 0 for s in all_symptoms]
        affected = r.get("affectedAnimals", 1)
        created_at = r.get("createdAt")
        hour = created_at.hour if created_at else 12
        return symptom_vector + [affected, hour]

    # Build feature matrix from historical reports
    X = np.array([report_to_features(r) for r in reports])

    # Train Isolation Forest
    model = IsolationForest(
        n_estimators=100,
        contamination=0.1,   # expect ~10% anomalies
        random_state=42,
    )
    model.fit(X)

    # Score the new report
    new_features = np.array([report_to_features(report_data)])
    prediction = model.predict(new_features)[0]   # -1 = anomaly, 1 = normal
    anomaly_score = model.score_samples(new_features)[0]

    print(f"District: {district}")
    print(f"Reports in last 7 days: {len(reports)}")
    print(f"Prediction: {'ANOMALY' if prediction == -1 else 'Normal'}")
    print(f"Anomaly score: {anomaly_score}")

    # If anomaly detected — create alert
    if prediction == -1:
        _create_alert(
            db=db,
            district=district,
            report_data=report_data,
            report_id=report_id,
            method="Isolation Forest (ML)",
            anomaly_score=float(anomaly_score),
            reports_count=len(reports),
        )


def _create_alert(db, district, report_data, report_id,
                  method, anomaly_score, reports_count):
    """Creates an outbreak alert in Firestore."""

    alert_ref = db.collection("alerts").document()
    alert_ref.set({
        "district": district,
        "triggerReportId": report_id,
        "ownerName": report_data.get("ownerName", "Unknown"),
        "animalSpecies": report_data.get("animalSpecies", "Unknown"),
        "symptoms": report_data.get("symptoms", []),
        "affectedAnimals": report_data.get("affectedAnimals", 1),
        "latitude": report_data.get("latitude", 0),
        "longitude": report_data.get("longitude", 0),
        "detectionMethod": method,
        "anomalyScore": anomaly_score,
        "reportsInDistrict": reports_count,
        "status": "Active",
        "createdAt": firestore.SERVER_TIMESTAMP,
        "message": (
            f"Potential disease outbreak detected in {district}. "
            f"{reports_count} reports recorded in the last 7 days. "
            f"Immediate veterinary attention required."
        ),
    })

    print(f"Alert created for district: {district}")