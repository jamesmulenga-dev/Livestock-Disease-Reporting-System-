# SmartLivestock: Livestock Farmers Digital Platform for Disease Reporting

A full-stack platform that lets Zambian livestock farmers report animal disease from an Android/web app or a basic phone (USSD), and gives veterinary officers real-time reports and automatic outbreak alerts.

Final-year project, Bachelor of Information Systems and Technology, University of Lusaka (2026). Author: James Mulenga.

**Live demo:** https://livestock-disease-report-3ea11.web.app

![SmartLivestock screens](docs/screenshots/overview.png)

*Left to right: farmer reports, symptom report form, district officer outbreak alert, national statistics. Screenshots use test data.*

## What it does

- **Farmers** register animals, report sick animals (symptoms, severity, number affected, photo, voice note, GPS) and receive officer advice and alerts.
- **Officers** (camp, district, provincial, national) see reports in real time, verify or escalate them, add advice, and view maps, trends and statistics.
- **Outbreak alerts:** when unusual reports appear in a district, the system raises an alert for officers and farmers. A rule alert fires at 3 reports in 7 days. From 5 reports an Isolation Forest model runs.
- **USSD and SMS:** farmers with basic phones can report, check their reports and alerts, and register by dialling a USSD menu. Outbreak alerts are sent by SMS to registered farmers.
- **Role-based access** for five levels: Farmer, Camp Officer, District Officer, Provincial Officer, National Administrator, enforced by Firestore security rules.
- **Vaccination and pregnancy records**, a Disease Guide, and CSV/PDF export for reporting.

The requirements were based on FAO's Expression of Interest for a livestock farmers digital platform (ref. 2026/FRZAM/FRZAM/135793), plus a farmer questionnaire (14 farmers), a District Veterinary Officer's written reply and a review of five existing systems.

## Architecture

The Flutter app (web and Android) talks directly to Firebase. Firebase Authentication identifies users, Cloud Firestore stores 13 collections of records, Cloud Storage keeps photos and voice notes, and Firestore security rules enforce role-based access on the server. Python Cloud Functions run when data changes: they notify officers and farmers (Firebase Cloud Messaging), run anomaly detection with an Isolation Forest on each district's last 7 days of reports, flag overdue reports, send vaccination reminders and refresh statistics. A separate Node.js and Express server receives USSD requests from Africa's Talking, reads and writes the same Firestore database, and sends outbreak SMS alerts when a new alert is created.

## Tech stack

| Area | Technology |
|---|---|
| App | Flutter (Dart), web and Android, Material 3 |
| Backend | Firebase: Authentication, Cloud Firestore, Cloud Storage, Cloud Messaging, Hosting |
| Cloud Functions | Python, scikit-learn (Isolation Forest) |
| USSD and SMS | Node.js, Express, Africa's Talking, hosted on Render |
| Maps and export | flutter_map (OpenStreetMap), pdf and printing packages |

## Project structure

```
lib/                 Flutter app source
functions/           Python Cloud Functions
ussd_server/         Node.js USSD and SMS server
firestore.rules      Firestore security rules
firebase.json        Firebase configuration
docs/screenshots/    Screenshots used in this README
```

## How to run it

You need your own Firebase project and, for USSD, your own Africa's Talking account. No credentials are included in this repository.

### 1. Flutter app

```bash
# Requirements: Flutter SDK (Dart 3.9 or later), Firebase CLI
flutter pub get
dart pub global activate flutterfire_cli
flutterfire configure        # connect the app to your Firebase project
flutter run                  # Android device or emulator
flutter run -d chrome        # web
```

### 2. Firebase setup

1. Create a Firebase project and enable **Authentication** (email and password), **Cloud Firestore**, **Cloud Storage** and **Cloud Messaging**.
2. Deploy the security rules:
   ```bash
   firebase login
   firebase use <your-project-id>
   firebase deploy --only firestore:rules
   ```
3. Create a first National Administrator in Firebase Authentication and set that user's role in the `users` collection. Public registration creates Farmer accounts only. Officer accounts are added by the administrator inside the app.
4. Optional: deploy to Firebase Hosting with `flutter build web` then `firebase deploy --only hosting`.

### 3. Cloud Functions (Python)

```bash
cd functions
python -m venv venv
# Windows: venv\Scripts\activate    macOS/Linux: source venv/bin/activate
pip install -r requirements.txt
cd ..
firebase deploy --only functions
```

Cloud Functions require the Firebase Blaze (pay as you go) plan. Light use stays within the free quota.

### 4. USSD server (Node.js)

```bash
cd ussd_server
npm install
node server.js
```

Set these environment variables (use your host's settings page, never commit them):

| Variable | Purpose |
|---|---|
| `AT_USERNAME` | Africa's Talking username (`sandbox` for testing) |
| `AT_API_KEY` | Africa's Talking API key |
| `AT_SENDER_ID` | SMS sender ID (optional) |
| `FIREBASE_SERVICE_ACCOUNT` | Firebase service account JSON for server access to Firestore |
| `ALERT_SMS_COOLDOWN_MIN` | Minutes between outbreak SMS per district (default 30) |
| `PORT` | Port to listen on (set by most hosts) |

In Africa's Talking, set the USSD callback URL to `https://<your-server>/ussd`. For testing, use the Africa's Talking simulator.

## Testing and evidence

- Functional tests: 18 of 19 passed in the submitted report. The 19th (SMS) has since been received in the Africa's Talking simulator.
- Usability: small System Usability Scale sample (a few farmers), indicative only.
- The anomaly detection model was tested on test data only. **No accuracy claim is made.**

## Limitations and future work

- **Offline reporting is designed but not built.** Firestore offers offline caching on mobile, but a full offline workflow (pending indicator, queued photos and voice notes) is not implemented.
- **USSD and SMS were tested in the Africa's Talking simulator only,** not on a live network.
- **No ZIFLIS integration.** Data can be exported as CSV and PDF. A REST API link to the national system is future work.
- **Machine learning is unvalidated.** There is no historical dataset or ground truth, so there is no accuracy or false-alarm rate. The model fits only each district's last 7 days of reports, and with very few reports the contamination setting makes it tend to flag the most unusual report. Alerts are a prompt for officer review, not a diagnosis.
- **Alerts are district-wide** and are labelled with the species of the triggering report. Outbreaks across district borders are not modelled.
- **Farmer alerts are automatic.** An officer approval step before broadcasting to farmers would reduce false alarms.
- **Access control is not fully tight.** Read access to health reports is not yet restricted at camp level, so officers can see more than their own camp.
- **Disease Guide content is not vet-reviewed,** and the symptom list is not clinically validated.
- **Push notifications** are implemented and tested on Android. iOS web push is not configured.
- **Small research sample:** 14 farmers and 1 District Veterinary Officer, so findings are indicative.
- Not built: multi-factor authentication, local-language support (Bemba, Nyanja), rate limiting, load testing, scheduled backups.
- Next steps: offline mode, live USSD and SMS, ZIFLIS integration, veterinary review of the guide and symptoms, officer approval for farmer alerts, and a field pilot.

## License

MIT License. See [LICENSE](LICENSE).
