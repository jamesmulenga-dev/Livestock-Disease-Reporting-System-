import json
import math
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


OFFICER_ROLES = ("Camp Animal Health Officer", "District Veterinary Officer")


@firestore_fn.on_document_created(document="health_reports/{reportId}")
def notify_officers_new_report(event: firestore_fn.Event) -> None:
    """
    Pushes a notification to the camp and district officers of a district
    whenever a farmer submits a new health report, so they do not have to
    keep the dashboard open to find out.
    """
    report = event.data.to_dict() or {}
    district = (report.get("district") or "").strip()
    if not district or district.lower() == "unknown":
        print("New report has no district; no officer notification sent.")
        return

    db = firestore.client()
    tokens = set()
    for doc in db.collection("users").where("district", "==", district).stream():
        u = doc.to_dict() or {}
        if u.get("role") in OFFICER_ROLES and u.get("fcmToken"):
            tokens.add(u["fcmToken"])

    if not tokens:
        print(f"No officer devices registered for {district}.")
        return

    species = report.get("animalSpecies", "Animal")
    severity = report.get("severity")
    affected = report.get("affectedAnimals", 1)
    source = report.get("source", "App")

    title = f"New report in {district}"
    if severity:
        title = f"{severity} report in {district}"
    body = f"{species}, {affected} affected"
    if source == "USSD":
        body += " (reported by USSD)"
    symptoms = report.get("symptoms") or []
    if symptoms:
        body += f". {symptoms[0]}"

    data = {
        "type": "new_report",
        "reportId": event.params["reportId"],
        "district": district,
    }
    high = severity == "Severe"

    sent = 0
    token_list = list(tokens)
    for i in range(0, len(token_list), 500):
        chunk = token_list[i:i + 500]
        try:
            resp = messaging.send_each([
                messaging.Message(
                    notification=messaging.Notification(title=title, body=body),
                    data=data,
                    token=t,
                    android=messaging.AndroidConfig(
                        priority="high" if high else "normal"),
                ) for t in chunk
            ])
            sent += resp.success_count
        except Exception as e:
            print(f"Officer notification failed: {e}")
    print(f"Officer notification sent to {sent}/{len(token_list)} devices in {district}")


def _district_topic(district):
    """
    Builds the FCM topic name for a district. This must match the app's
    NotificationService.subscribeToDistrict exactly:
    lowercase, spaces to underscores, strip anything else.
    """
    return re.sub(r"[^a-z0-9_]", "", district.lower().replace(" ", "_"))


def _distance_km(lat1, lon1, lat2, lon2):
    """Great-circle distance between two points, in kilometres (haversine)."""
    r = 6371.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _get_radius_km(db, district):
    """
    Reads the alert radius a District Veterinary Officer configured for this
    district (alert_settings/{district topic}). Returns 0 when none is set,
    which means: notify the whole district.
    """
    try:
        snap = db.collection("alert_settings").document(
            _district_topic(district)).get()
        if not snap.exists:
            return 0
        data = snap.to_dict() or {}
        if _district_topic(data.get("district", "")) != _district_topic(district):
            return 0
        radius = float(data.get("radiusKm", 0))
        return radius if radius > 0 else 0
    except Exception as e:
        print(f"Could not read alert radius for {district}: {e}")
        return 0


def _radius_recipients(db, district, lat, lng, radius_km):
    """
    FCM tokens of everyone who should hear about this outbreak:
      - officers registered in the outbreak district (always),
      - any user whose last saved location is within radius_km of the outbreak,
        in any district,
      - users in the district who have no saved location (fail safe: better a
        needless alert than a missed one).
    """
    wanted = _district_topic(district)
    tokens = set()
    for doc in db.collection("users").stream():
        u = doc.to_dict() or {}
        token = u.get("fcmToken")
        if not token:
            continue
        in_district = _district_topic(u.get("district", "") or "") == wanted
        is_officer = (u.get("role") or "Farmer") != "Farmer"
        if in_district and is_officer:
            tokens.add(token)
            continue
        ulat, ulng = u.get("lastLatitude"), u.get("lastLongitude")
        if isinstance(ulat, (int, float)) and isinstance(ulng, (int, float)):
            if _distance_km(lat, lng, ulat, ulng) <= radius_km:
                tokens.add(token)
        elif in_district:
            tokens.add(token)
    return list(tokens)


def _create_alert(db, district, report_data, report_id,
                  method, anomaly_score, reports_count):
    """Creates an outbreak alert in Firestore and pushes it."""

    lat = report_data.get("latitude", 0) or 0
    lng = report_data.get("longitude", 0) or 0
    radius_km = _get_radius_km(db, district)
    use_radius = radius_km > 0 and not (lat == 0 and lng == 0)

    alert_ref = db.collection("alerts").document()
    message_text = (
        f"Potential disease outbreak detected in {district}. "
        f"{reports_count} reports recorded in the last 7 days. "
        f"Immediate veterinary attention required."
    )
    if use_radius:
        message_text += f" You are within {radius_km:g} km of the affected area."
    alert_ref.set({
        "district": district,
        "triggerReportId": report_id,
        "ownerName": report_data.get("ownerName", "Unknown"),
        "animalSpecies": report_data.get("animalSpecies", "Unknown"),
        "symptoms": report_data.get("symptoms", []),
        "affectedAnimals": report_data.get("affectedAnimals", 1),
        "latitude": lat,
        "longitude": lng,
        "detectionMethod": method,
        "anomalyScore": anomaly_score,
        "reportsInDistrict": reports_count,
        "alertRadiusKm": radius_km if use_radius else 0,
        "status": "Active",
        "createdAt": firestore.SERVER_TIMESTAMP,
        "message": message_text,
    })

    print(f"Alert created for district: {district} (radius km: "
          f"{radius_km if use_radius else 'whole district'})")

    title = f"Outbreak alert: {district}"
    data = {
        "type": "outbreak_alert",
        "alertId": alert_ref.id,
        "district": district,
    }

    # A failure while pushing must never undo or block the alert itself.
    if use_radius:
        try:
            tokens = _radius_recipients(db, district, lat, lng, radius_km)
            sent = 0
            for i in range(0, len(tokens), 500):
                chunk = tokens[i:i + 500]
                resp = messaging.send_each([
                    messaging.Message(
                        notification=messaging.Notification(
                            title=title, body=message_text),
                        data=data,
                        token=t,
                    ) for t in chunk
                ])
                sent += resp.success_count
            alert_ref.update({"notifiedCount": sent})
            print(f"Radius push: {sent}/{len(tokens)} devices within "
                  f"{radius_km:g} km")
            return
        except Exception as e:
            print(f"Radius push failed, falling back to district topic: {e}")

    topic = _district_topic(district)
    if not topic:
        return
    try:
        messaging.send(messaging.Message(
            notification=messaging.Notification(title=title, body=message_text),
            data=data,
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



@firestore_fn.on_document_updated(document="health_reports/{reportId}")
def notify_farmer_report_update(event: firestore_fn.Event) -> None:
    """
    Tells the farmer when an officer verifies, escalates or resolves their
    report, or writes advice on it.
    """
    before = event.data.before.to_dict() or {}
    after = event.data.after.to_dict() or {}

    new_status = after.get("status")
    status_changed = (before.get("status") != new_status
                      and new_status in ("Verified", "Escalated", "Resolved"))
    advice = (after.get("officerAdvice") or "").strip()
    advice_changed = bool(advice) and advice != (before.get("officerAdvice") or "").strip()
    if not (status_changed or advice_changed):
        return

    owner = after.get("ownerId")
    if not owner:
        return
    db = firestore.client()
    user = db.collection("users").document(owner).get().to_dict() or {}
    token = user.get("fcmToken")
    if not token:
        print(f"Farmer {owner} has no registered device; no update sent.")
        return

    species = after.get("animalSpecies", "animal")
    if advice_changed:
        title = "Advice from your vet officer"
        body = advice if len(advice) <= 120 else advice[:117] + "..."
    elif new_status == "Verified":
        title = "Your report was verified"
        body = f"A veterinary officer has confirmed your report about your {species}."
    elif new_status == "Escalated":
        title = "Your report was escalated"
        body = f"Your report about your {species} was sent to the District Veterinary Officer."
    else:
        title = "Your report was resolved"
        body = f"Your report about your {species} has been marked resolved."

    try:
        messaging.send(messaging.Message(
            notification=messaging.Notification(title=title, body=body),
            data={"type": "report_update", "reportId": event.params["reportId"]},
            token=token,
        ))
        print(f"Farmer update sent for report {event.params['reportId']}.")
    except Exception as e:
        print(f"Farmer notification failed: {e}")


OVERDUE_HOURS = 48


@scheduler_fn.on_schedule(schedule="every 1 hours")
def flag_overdue_reports(event: scheduler_fn.ScheduledEvent) -> None:
    """
    A report still Pending after 48 hours means the camp officer has not
    acted. Mark it overdue and notify the District Veterinary Officer(s) of
    that district once, so the district officer can take the case over.
    """
    db = firestore.client()
    cutoff = datetime.now(timezone.utc) - timedelta(hours=OVERDUE_HOURS)
    flagged = {}
    for doc in db.collection("health_reports").where("status", "==", "Pending").stream():
        r = doc.to_dict() or {}
        created = r.get("createdAt")
        if r.get("overdue") or created is None or created > cutoff:
            continue
        flagged[doc.id] = r
    if not flagged:
        return

    by_district = {}
    for rid, r in flagged.items():
        by_district.setdefault((r.get("district") or "").strip(), []).append(rid)

    for district, ids in by_district.items():
        tokens = []
        if district and district.lower() != "unknown":
            for u in db.collection("users").where("district", "==", district).stream():
                ud = u.to_dict() or {}
                if ud.get("role") == "District Veterinary Officer" and ud.get("fcmToken"):
                    tokens.append(ud["fcmToken"])
        n = len(ids)
        for t in tokens:
            try:
                messaging.send(messaging.Message(
                    notification=messaging.Notification(
                        title=f"{n} overdue report{'s' if n != 1 else ''} in {district}",
                        body=f"No camp officer action for over {OVERDUE_HOURS} hours. Open the Reports tab and filter by Overdue.",
                    ),
                    data={"type": "overdue_report", "district": district},
                    token=t,
                ))
            except Exception as e:
                print(f"Overdue notification failed: {e}")
        for rid in ids:
            db.collection("health_reports").document(rid).update({
                "overdue": True,
                "overdueAt": firestore.SERVER_TIMESTAMP,
            })
    print(f"Flagged {len(flagged)} overdue report(s).")
