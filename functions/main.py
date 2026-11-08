import json
import re
from datetime import datetime, timedelta, timezone
from firebase_functions import https_fn, firestore_fn, scheduler_fn, options
from firebase_admin import initialize_app, firestore, messaging

initialize_app()

@firestore_fn.on_document_created(
    document="health_reports/{reportId}",
    memory=options.MemoryOption.MB_512,
)
def analyse_report(event: firestore_fn.Event) -> None:
    """
    Triggered when a new health report is submitted.
    Analyses recent reports from the same district using
    Isolation Forest to detect anomalies (outbreaks).
    """
    # Heavy libraries are imported here, not at the top of the file, so that
    # Firebase can load this file quickly during deployment.
    import numpy as np
    from sklearn.ensemble import IsolationForest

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


def _district_topic(district):
    """
    Builds the FCM topic name for a district. This must match the app's
    NotificationService.subscribeToDistrict exactly:
    lowercase, spaces to underscores, strip anything else.
    """
    return re.sub(r"[^a-z0-9_]", "", district.lower().replace(" ", "_"))


def _create_alert(db, district, report_data, report_id,
                  method, anomaly_score, reports_count):
    """Creates an outbreak alert in Firestore and pushes it to the district."""

    alert_ref = db.collection("alerts").document()
    message_text = (
        f"Potential disease outbreak detected in {district}. "
        f"{reports_count} reports recorded in the last 7 days. "
        f"Immediate veterinary attention required."
    )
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
        "message": message_text,
    })

    print(f"Alert created for district: {district}")

    # Push to every device subscribed to this district's topic.
    # A failure here must never undo or block the alert itself.
    topic = _district_topic(district)
    if not topic:
        return
    try:
        messaging.send(messaging.Message(
            notification=messaging.Notification(
                title=f"Outbreak alert: {district}",
                body=message_text,
            ),
            data={
                "type": "outbreak_alert",
                "alertId": alert_ref.id,
                "district": district,
            },
            topic=topic,
        ))
        print(f"Outbreak push sent to topic: {topic}")
    except Exception as e:
        print(f"Outbreak push failed for topic {topic}: {e}")


# ══════════════════════════════════════════════════════════════════════════
# Vaccination reminders
# ══════════════════════════════════════════════════════════════════════════

# Days before the due date at which a reminder goes out (0 = due today).
REMINDER_STAGES = [7, 3, 1, 0]

# Zambia is UTC+2 all year (no daylight saving), so a fixed offset is safe.
LUSAKA_TZ = timezone(timedelta(hours=2))


def _stage_for(days_left):
    """Returns the reminder stage a record currently falls into, or None."""
    for stage in sorted(REMINDER_STAGES):   # 0, 1, 3, 7
        if days_left <= stage:
            return stage
    return None


def _friendly_week(week_key):
    """'2026-10-26' -> '26 Oct 2026'. Falls back to the raw value."""
    try:
        d = datetime.strptime(week_key, "%Y-%m-%d")
        return f"{d.day} {d.strftime('%b %Y')}"
    except (TypeError, ValueError):
        return str(week_key)


def _reminder_text(vaccine_name, label, days_left):
    if days_left > 1:
        return ("Vaccination reminder",
                f"{vaccine_name} for {label} is due in {days_left} days.")
    if days_left == 1:
        return ("Vaccination reminder",
                f"{vaccine_name} for {label} is due tomorrow.")
    if days_left == 0:
        return ("Vaccination due today",
                f"{vaccine_name} for {label} is due today.")
    return ("Vaccination overdue",
            f"{vaccine_name} for {label} is overdue by {abs(days_left)} day(s).")


@scheduler_fn.on_schedule(
    schedule="every day 07:00",
    timezone=scheduler_fn.Timezone("Africa/Lusaka"),
)
def send_vaccination_reminders(event: scheduler_fn.ScheduledEvent) -> None:
    """
    Runs daily. Finds vaccination records due within the next 7 days (or
    overdue by up to 14 days), and sends one push notification to the owner
    for each reminder stage not yet sent. Records can belong to a single
    animal or to a weekly batch of animals.
    """
    db = firestore.client()
    now = datetime.now(timezone.utc)
    today_local = datetime.now(LUSAKA_TZ).date()

    window_start = now - timedelta(days=14)
    window_end = now + timedelta(days=7)

    docs = db.collection("vaccinations") \
        .where("nextDueDate", ">=", window_start) \
        .where("nextDueDate", "<=", window_end) \
        .stream()

    owner_cache = {}
    animal_cache = {}
    batch_cache = {}
    sent_count = 0

    for doc in docs:
        data = doc.to_dict()

        # Skip records that were closed out by a later dose being recorded.
        if data.get("superseded") is True:
            continue

        # Doses given to each animal through a batch session keep their own
        # due dates for the animal's history, but the reminder goes out once,
        # from the batch-level record. Skip the per-animal copies.
        if data.get("viaBatchId"):
            continue

        batch_id = data.get("batchId")
        animal_id = data.get("animalId")

        # Legacy placeholders: before batches existed, a birth created one
        # placeholder per newborn animal (no vaccine chosen, no batch). They
        # would each send their own push, so they are ignored.
        if not batch_id and data.get("vaccineId") is None:
            continue

        if not batch_id and not animal_id:
            continue

        due = data.get("nextDueDate")
        if due is None:
            continue

        days_left = (due.astimezone(LUSAKA_TZ).date() - today_local).days
        stage = _stage_for(days_left)
        if stage is None:
            continue

        already_sent = data.get("remindersSent", [])
        if stage in already_sent:
            continue

        owner_id = data.get("ownerId")
        if not owner_id:
            continue

        # Owner's FCM token (saved by the app's NotificationService)
        if owner_id not in owner_cache:
            owner_doc = db.collection("users").document(owner_id).get()
            owner_cache[owner_id] = (
                owner_doc.to_dict().get("fcmToken") if owner_doc.exists else None
            )
        token = owner_cache[owner_id]

        # A readable description of what the reminder is about
        if batch_id:
            if batch_id not in batch_cache:
                batch_doc = db.collection("batches").document(batch_id).get()
                batch_cache[batch_id] = batch_doc.to_dict() if batch_doc.exists else {}
            batch = batch_cache[batch_id]
            label = (
                f"{batch.get('species', 'Animal')} batch, week of "
                f"{_friendly_week(batch.get('weekKey'))} "
                f"({batch.get('animalCount', '?')} animals)"
            )
        else:
            if animal_id not in animal_cache:
                animal_doc = db.collection("animals").document(animal_id).get()
                animal_cache[animal_id] = animal_doc.to_dict() if animal_doc.exists else {}
            animal = animal_cache[animal_id]
            label = (
                f"{animal.get('species', 'Animal')} "
                f"(Tag {animal.get('tagNumber', 'N/A')})"
            )

        title, body = _reminder_text(
            data.get("vaccineName", "Vaccination"), label, days_left
        )

        payload = {"type": "vaccination_reminder", "vaccinationId": doc.id}
        if batch_id:
            payload["batchId"] = str(batch_id)
        if animal_id:
            payload["animalId"] = str(animal_id)

        status = "sent"
        if not token:
            status = "no_token"
        else:
            try:
                messaging.send(messaging.Message(
                    notification=messaging.Notification(title=title, body=body),
                    data=payload,
                    token=token,
                ))
                sent_count += 1
            except messaging.UnregisteredError:
                status = "stale_token"
            except Exception as e:
                # Leave the stage unmarked so tomorrow's run retries it.
                print(f"Failed to send reminder for {doc.id}: {e}")
                continue

        doc.reference.update({
            "remindersSent": firestore.ArrayUnion([stage]),
            "lastReminderStatus": status,
            "lastReminderAt": firestore.SERVER_TIMESTAMP,
        })

    print(f"Vaccination reminders: {sent_count} notification(s) sent")


# ══════════════════════════════════════════════════════════════════════════
# Vaccination record details (for officer views)
# ══════════════════════════════════════════════════════════════════════════

def _batch_label(batch):
    """Display name for a batch, matching the app's batchTitle()."""
    species = batch.get("species", "Animals")
    if batch.get("batchType") == "flock":
        label = (batch.get("label") or "").strip()
        return f"{label} ({species} flock)" if label else f"{species} flock"
    return f"{species} batch, week of {_friendly_week(batch.get('weekKey'))}"


@firestore_fn.on_document_created(document="vaccinations/{vaccinationId}")
def enrich_vaccination(event: firestore_fn.Event) -> None:
    """
    Copies display details (owner name, who gave the dose, species, animal tag, batch label)
    onto each new vaccination record. Camp and district officers can read
    vaccination records but not other people's profiles or animals, so the
    few details they need are stored on the record itself.
    """
    snapshot = event.data
    if snapshot is None:
        return

    data = snapshot.to_dict() or {}
    db = firestore.client()
    updates = {}

    owner_id = data.get("ownerId")
    if owner_id:
        owner = db.collection("users").document(owner_id).get()
        if owner.exists:
            updates["ownerName"] = owner.to_dict().get("name", "Unknown")

    admin_id = data.get("administeredBy")
    if admin_id:
        admin = db.collection("users").document(admin_id).get()
        if admin.exists:
            updates["administeredByName"] = admin.to_dict().get("name", "Unknown")

    batch_id = data.get("batchId")
    animal_id = data.get("animalId")

    if batch_id:
        batch_doc = db.collection("batches").document(batch_id).get()
        if batch_doc.exists:
            b = batch_doc.to_dict()
            updates["species"] = b.get("species")
            updates["batchLabel"] = _batch_label(b)
    elif animal_id:
        animal_doc = db.collection("animals").document(animal_id).get()
        if animal_doc.exists:
            a = animal_doc.to_dict()
            updates["species"] = a.get("species")
            updates["animalTag"] = a.get("tagNumber")

    if updates:
        snapshot.reference.update(updates)
        print(f"Enriched vaccination {event.params['vaccinationId']}")


# ══════════════════════════════════════════════════════════════════════════
# Statistics report (per district, rolled up by province in the app)
# ══════════════════════════════════════════════════════════════════════════
#
# Officers cannot read other people's profiles or animals, so the counts are
# computed here with admin access and written to district_stats/{district}.
# The app only reads those summary documents.

NOT_NAMED = "Not yet determined"


def _to_dt(value):
    """Firestore timestamps arrive as aware datetimes; anything else is ignored."""
    return value if isinstance(value, datetime) else None


def build_statistics(users, animals, batches, vaccinations, reports, alerts, now):
    """
    Pure function: takes lists of (id, dict) pairs and returns
    {district: summary}. Kept free of Firestore calls so it is easy to test.
    """
    cutoff = now - timedelta(days=30)

    owner_district = {}
    district_province = {}
    farmers = {}
    for _id, u in users:
        d = (u.get("district") or "").strip()
        p = (u.get("province") or "").strip()
        if d:
            if p:
                district_province[d] = p
            if u.get("role") == "Farmer":
                farmers[d] = farmers.get(d, 0) + 1
                owner_district[_id] = d

    stats = {}

    def bucket(district):
        if district not in stats:
            stats[district] = {
                "district": district,
                "province": district_province.get(district, ""),
                "farmers": farmers.get(district, 0),
                "animalsRegistered": 0,
                "animalsVaccinated": 0,
                "reports30d": 0,
                "pending": 0,
                "verified": 0,
                "escalated": 0,
                "activeAlerts": 0,
                "diseases": {},
            }
        return stats[district]

    for d in set(district_province) | set(farmers):
        bucket(d)

    # Animals registered (individual animals)
    animal_district = {}
    for _id, a in animals:
        d = (a.get("district") or owner_district.get(a.get("ownerId")) or "").strip()
        if not d:
            continue
        animal_district[_id] = d
        bucket(d)["animalsRegistered"] += 1

    # Flock batches are counted by number, not as individual animals
    batch_district = {}
    flock_ids = set()
    for _id, b in batches:
        d = (b.get("district") or owner_district.get(b.get("ownerId")) or "").strip()
        if not d:
            continue
        batch_district[_id] = d
        if b.get("batchType") == "flock":
            flock_ids.add(_id)
            bucket(d)["animalsRegistered"] += int(b.get("animalCount") or 0)

    # Animals vaccinated: distinct animals with at least one administered dose,
    # plus flock sizes covered (largest count recorded for each flock).
    vaccinated_animals = set()
    flock_covered = {}
    for _id, v in vaccinations:
        if not v.get("dateAdministered") or v.get("vaccineId") is None:
            continue  # placeholder, nothing was actually given
        animal_id = v.get("animalId")
        batch_id = v.get("batchId")
        if animal_id and animal_id in animal_district:
            vaccinated_animals.add(animal_id)
        elif batch_id in flock_ids:
            n = int(v.get("animalsVaccinated") or 0)
            flock_covered[batch_id] = max(flock_covered.get(batch_id, 0), n)

    for animal_id in vaccinated_animals:
        bucket(animal_district[animal_id])["animalsVaccinated"] += 1
    for batch_id, n in flock_covered.items():
        b = bucket(batch_district[batch_id])
        b["animalsVaccinated"] += n

    # Health reports in the last 30 days
    for _id, r in reports:
        d = (r.get("district") or "").strip()
        created = _to_dt(r.get("createdAt"))
        if not d or created is None or created < cutoff:
            continue
        b = bucket(d)
        b["reports30d"] += 1
        status = r.get("status", "Pending")
        if status == "Pending":
            b["pending"] += 1
        elif status == "Verified":
            b["verified"] += 1
        elif status == "Escalated":
            b["escalated"] += 1
        disease = r.get("suspectedDisease")
        if disease and disease != NOT_NAMED:
            b["diseases"][disease] = b["diseases"].get(disease, 0) + 1

    # Active outbreak alerts
    for _id, al in alerts:
        d = (al.get("district") or "").strip()
        if d and al.get("status") == "Active":
            bucket(d)["activeAlerts"] += 1

    # Coverage and status
    for b in stats.values():
        registered = b["animalsRegistered"]
        vaccinated = min(b["animalsVaccinated"], registered) if registered else 0
        b["animalsVaccinated"] = vaccinated
        b["coveragePercent"] = round(100 * vaccinated / registered) if registered else 0

        if b["activeAlerts"] > 0 or b["escalated"] > 0:
            b["status"] = "Affected"
        elif b["reports30d"] > 0:
            b["status"] = "Watch"
        else:
            b["status"] = "Safe"

    return stats


def _refresh_statistics():
    """Reads the source collections once and rewrites every district summary."""
    db = firestore.client()
    now = datetime.now(timezone.utc)

    def pairs(name):
        return [(d.id, d.to_dict() or {}) for d in db.collection(name).stream()]

    stats = build_statistics(
        users=pairs("users"),
        animals=pairs("animals"),
        batches=pairs("batches"),
        vaccinations=pairs("vaccinations"),
        reports=pairs("health_reports"),
        alerts=pairs("alerts"),
        now=now,
    )

    batch = db.batch()
    for district, summary in stats.items():
        summary["updatedAt"] = firestore.SERVER_TIMESTAMP
        batch.set(db.collection("district_stats").document(district), summary)
    batch.commit()
    print(f"Statistics refreshed for {len(stats)} district(s)")


@scheduler_fn.on_schedule(schedule="every 15 minutes")
def refresh_statistics(event: scheduler_fn.ScheduledEvent) -> None:
    """Keeps the statistics report up to date."""
    _refresh_statistics()


@firestore_fn.on_document_written(document="health_reports/{reportId}")
def refresh_statistics_on_report(event: firestore_fn.Event) -> None:
    """A new or reviewed report changes the picture straight away."""
    _refresh_statistics()