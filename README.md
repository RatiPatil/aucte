# AUCTE · SIH 25026

AUCTE is an Android Flutter prototype for searching AYUSH terminology and exporting a double-coded clinical encounter. The bundled vocabulary, mappings, patients, and practitioner are synthetic. Use sample records for the presentation.

## Run the Android app

Use Flutter 3.41.9 (Dart 3.11.5), Android Studio with its SDK, and JDK 17 or 21. This Flutter version works with the project’s Gradle 8.14 and Android Gradle Plugin 8.11.1 toolchain. Connect an Android phone or start an emulator.

```sh
flutter pub get
flutter run
```

## Hospital and Super Admin access

AUCTE uses email/password sign-in. A hospital or clinic submits an application with organization details and authorized-person credentials. The Firebase Authentication identity can submit the application, and the server requires approved status before opening the clinical workspace. Registration requests live in Firestore. The existing patient and encounter data remains on-device.

### Present the sign-in and administration workflow

- The clinic and Super Admin accounts use separate sign-in pages. Remember my email saves only the address on the device. Firebase Authentication handles credentials and password reset. In emulator mode, reset links appear in the Firebase CLI output.
- Super Admin uses the navigation rail or mobile drawer to open the dashboard, registration queue, approved and rejected accounts, user directory, reports, review activity and settings. Counts are queried from Firestore, and decisions are recorded with reviewer ID and time. Super Admin can suspend or restore a clinic. Only the privileged provisioning script grants Super Admin access.
- Applicants may attach up to three PDFs of 600 KB each. Files are optional so the previous document-free flow remains available. File bytes are stored in private Firestore child documents. Administrators can download them from the request details. Direct client reads are denied by Firestore rules. The collection-group audit index is required for the hosted activity view.
- For a presentation, use the seeded local accounts and synthetic terminology and patients. Register a second clinic, show Pending, approve it, then create an encounter using `Jvara` and generate the consented FHIR R4 Bundle. For a second example, reject a different clinic and show its decision reason at login.

### Connect a fresh Firebase project

The Android build reads the project ID from `android/app/google-services.json`. Replace any old local copy with the file from your new Firebase project. The file is ignored by Git. Use the new project's **Project ID** from Firebase Project settings in place of `NEW_PROJECT_ID` below.

1. Enable Email/Password in Authentication and disable Google. Create the default Cloud Firestore database in production mode. Cloud Functions deployment requires the Blaze plan. Use the dedicated AUCTE project because the supplied deny-by-default rules close direct client access to Firestore.
2. The Cloud Functions runtime service account needs appropriate Firebase Authentication and Firestore IAM access. Restrict administrator permissions and keep service-account credentials outside this repository.
3. Install Node.js 22 and the Firebase CLI. Run `npm --prefix functions install`, then `firebase deploy --project NEW_PROJECT_ID --only functions,firestore:rules,firestore:indexes`.
4. Place the matching Firebase Android configuration for `in.gov.ayush.aucte` in `android/app/google-services.json`. Rebuild Android after running `flutter pub get`.
5. Create a dedicated email/password user in Firebase Authentication for the first super admin. From a privileged workstation, run `gcloud auth application-default login` using an account authorized to manage Firebase Authentication in the new project. Then run `node functions/provision-admin.js NEW_PROJECT_ID ADMIN_EMAIL`. Sign in from the Super Admin login screen. There is no public super-admin registration.

### Test the approval flow locally without billing

Use Node.js 22, Java 21, Firebase CLI, and an Android phone or emulator. Use sample data. This debug mode uses the isolated demo project `demo-aucte` and the local Auth, Firestore, and Functions emulators. It does not need a Firebase Android configuration file.

In PowerShell from the repository root:

```powershell
npm --prefix .\functions install
firebase emulators:start --project demo-aucte --only "auth,firestore,functions"
```

Keep that window running. In a second PowerShell window in the repository root, create the two test accounts and connect the phone:

```powershell
node .\functions\seed-demo.js
adb reverse tcp:9099 tcp:9099
adb reverse tcp:5001 tcp:5001
flutter pub get
flutter run --dart-define=AUCTE_FIREBASE_EMULATOR=true
```

Use **Use approved test clinic account** on the hospital login screen or **Use test Super Admin account** on the admin login screen. Both buttons use the regular Firebase email/password and approval flow. Use a different email and registration number to test a new pending registration. Run the seed command after a fresh emulator start to recreate the test accounts.

If PowerShell cannot locate `adb`, use `& "$env:LOCALAPPDATA\Android\Sdk\platform-tools\adb.exe"` in place of `adb`. If multiple devices are connected, select the same device for `adb -s DEVICE_ID reverse` and `flutter run -d DEVICE_ID`. The hosted build continues to use the configured Firebase project.

### Exercise the approval workflow

1. Register a hospital or clinic using sample registration and contact details.
2. Sign in as the applicant and confirm that the pending message appears. A registration number and both email addresses are checked atomically against other submissions. An interrupted submission can be retried with the same email and password.
3. Sign in as Super Admin. Open the request and review the submitted organization and authorized-person details. Approve or reject the request. Rejections and suspensions require a reason.
4. Sign in again as the applicant and confirm the clinical dashboard opens. Suspend the account and confirm that the next login is refused. Restore it to reenable new sessions.
5. For the SIH terminology demonstration, use an approved account and a sample patient. Search `Jvara`, select a sample diagnosis, grant consent, generate the FHIR Bundle, and upload it to the configured demo API.

## Run the terminology service

Run from the repository root with Python 3.10 or newer.

```sh
export AUCTE_DEMO_TOKEN="$(python3 -c 'import secrets; print(secrets.token_urlsafe(32))')"
python3 service/server.py
```

In a second terminal set the same value for `AUCTE_DEMO_TOKEN`, then run:

```sh
adb reverse tcp:8080 tcp:8080
flutter run --dart-define=AUCTE_API_URL=http://127.0.0.1:8080 \
  --dart-define=AUCTE_DEMO_TOKEN="$AUCTE_DEMO_TOKEN"
```

The debug build permits local HTTP. Use this configuration with synthetic data only. Dart defines are embedded in the build, so use a disposable demo token.

## Five-minute presentation

1. **CSV import.** Start the service. The normalized `service/namaste_demo.csv` contains Ayurveda, Siddha, and Unani sample records. Show its generated NAMASTE CodeSystem and the TM2, Biomedicine, and WHO Ayurveda ConceptMaps.
2. **Search and mapping.** Open terminology search and enter `Jvara` or `DEMO-TM2-AYU-101`. Open the result and show the NAMASTE, TM2, and Biomedicine labels. The WHO Ayurveda label is a sample search term. Use the API to demonstrate the reverse TM2-to-NAMASTE translation.
3. **Encounter and Problem List.** Start an encounter for a preloaded patient. Select the sample diagnosis, grant consent, and save. Open **FHIR JSON** and show the `problem-list-item` Condition, its synthetic traditional and biomedical codings, the linked Encounter, and the versioned Consent, categorized as a [LOINC Consent Document](https://loinc.org/59284-0).
4. **Upload and audit.** Tap the cloud upload icon in FHIR preview. The service checks the sample mappings, references and active consent before saving the Bundle and an audit receipt. Reuploading the same Bundle returns the existing receipt. Fetch the receipt using the Bundle ID in the preview.
5. **WHO updates.** Show the release-pinned sync command below. It uses real WHO endpoints when credentials and curated entity IDs are available. The installed demo runs with the synthetic CSV without those prerequisites.

## API reference

All routes except `/health` require `Authorization: Bearer <token>`. Base FHIR canonical prefix is `https://aucte.example/fhir`.

| Route | Purpose |
| --- | --- |
| `GET /fhir/CodeSystem/demo-namaste` | NAMASTE sample vocabulary, versioned |
| `GET /fhir/CodeSystem/demo-who-ayurveda` | Sample Ayurveda vocabulary |
| `GET /fhir/ConceptMap/namaste-to-{tm2,biomedicine,who-ayurveda}` | Inspect sample mappings |
| `GET /fhir/ValueSet/$expand?filter=Jvara&count=10` | Autocomplete across demo systems, optional `kind`, `offset` |
| `GET /fhir/CodeSystem/$lookup?system=…&code=…` | Look up a code, including Biomedicine |
| `GET /fhir/ConceptMap/$translate?system=…&targetsystem=…&code=…` | NAMASTE to TM2, Biomedicine, or Ayurveda, and TM2 to NAMASTE |
| `POST /api/encounters` | Upload a FHIR collection Bundle with sample patient, encounter, conditions and consent |
| `GET /api/encounters/{id}` | Read the uploader's receipt with time and terminology/consent versions |
| `GET /api/who?kind=tm2&q=…` | Search the cached WHO release snapshot |
| `GET /api/codings?q=Jvara` | Read joined sample terminology records for the mobile app |

Reverse translation example:

```sh
curl --get 'http://localhost:8080/fhir/ConceptMap/$translate' \
  -H "Authorization: Bearer $AUCTE_DEMO_TOKEN" \
  --data-urlencode 'system=https://aucte.example/fhir/CodeSystem/demo-tm2' \
  --data-urlencode 'targetsystem=https://aucte.example/fhir/CodeSystem/demo-namaste' \
  --data-urlencode 'code=DEMO-TM2-AYU-101'
```

## Authorized integration

For WHO ICD API sync, set `WHO_CLIENT_ID` and `WHO_CLIENT_SECRET`. Prepare a JSON array of objects with `kind` (`tm2` or `biomedicine`) and the corresponding numeric WHO linearization entity `id` from a reviewed release. Run `python3 service/who_sync.py YYYY-MM references.json` to refresh the cached snapshot. The snapshot endpoint keeps the official entities separate from synthetic translations. An official NAMASTE export needs field normalization, reviewed ConceptMaps, and ICD-11 coding-rule validation before clinical integration.

The optional introspection adapter expects an HTTPS OAuth 2.0 gateway that attests ABHA linkage. Set `AUCTE_INTROSPECTION_URL`, `AUCTE_OAUTH_CLIENT_ID`, `AUCTE_OAUTH_CLIENT_SECRET`, and `AUCTE_OAUTH_AUDIENCE`. The gateway must return active, audience-matched, ABHA-linked claims with a subject and the relevant `terminology.read`, `encounters.write`, or `encounters.read` scope. Live ABDM registration, ABHA identity and consent exchange, ISO 22600 policy enforcement, SNOMED CT/LOINC validation, and profile-level India EHR conformance require an authorized integration and separate verification.
