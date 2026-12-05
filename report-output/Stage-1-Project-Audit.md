# CleanKampala Project Understanding Report

**Stage:** 1 — Project audit  
**Project title:** Smart Urban Waste Detection and Collection Management System  
**Project name:** CleanKampala  
**Audit basis:** Read-only review of the current Flutter app, FastAPI backend, database models and migrations, AI model/data folders, test source files, report-format image, synopsis and supporting architecture documents.  
**Boundary:** No existing project files were modified. No tests or application runs were performed as part of this audit.

## 1. Project overview

CleanKampala is a citizen reporting and waste collection coordination system intended to help residents report uncollected waste heaps in Kampala and help Local Collection teams inspect and collect them. A citizen provides a photograph, location and supporting details. The backend stores the report, runs a waste-heap detector, calculates an explainable collection priority when the AI result is eligible, and exposes reports to the Collection Team app. The system is designed around a smartphone as the citizen's data-acquisition device; no custom smart-bin hardware is present in the inspected implementation.

The project synopsis supplies the title and original Kampala waste-reporting problem. It describes several technologies and capabilities as proposed plans. Current source code is the authority for describing what is implemented. In particular, the current project uses FastAPI and PostgreSQL/PostGIS in place of the synopsis's Firebase plan, and the mobile maps use Flutter Map with OpenStreetMap tiles rather than a Leaflet web dashboard.

## 2. Current system architecture

The inspected source supports this architecture:

1. **Citizen mobile app:** Flutter/Dart app. It captures or selects a photograph, obtains or lets the user adjust a location, collects optional context, stores the report locally and synchronizes it with the backend.
2. **Local storage and synchronization:** SQLite (`sqflite`) stores report records on the device. Photos remain local until synchronization. Pending reports can be retried when connectivity is available; upload uses a stable report UUID and the backend's idempotency handling.
3. **Backend API:** Python/FastAPI handles citizen sessions, report submission and retrieval, AI analysis retrieval, and Collection Team authentication and task workflows.
4. **Database and media storage:** SQLAlchemy/GeoAlchemy2 models target PostgreSQL with PostGIS. Report photographs and collection evidence are stored as files under the backend upload directory; the database stores paths and related metadata.
5. **AI inference:** The backend loads `ai_model/models/weights.pt` and runs Ultralytics inference on CPU. It stores detections, confidence, image-space coverage and an annotated image. A separate rule-based function calculates severity and priority.
6. **Local Collection Team mobile interface:** A second Flutter entry point (`main_collector.dart`) uses the same backend. It provides sign-in, available reports, team tasks, map/task views, field verification, collection progress and collection evidence.

The backend includes a health endpoint that checks a database query and PostGIS availability. Its presence does not establish that a live deployment or database was running during this audit.

## 3. End-to-end workflow supported by source

### Citizen reporting

- The citizen captures a photo with the camera or selects one from the gallery using `image_picker`.
- The location screen requests GPS through `geolocator`. It handles permission/service problems, may use a last-known fix, and lets the citizen move the map pin. The saved location source is recorded as GPS, last-known, or manual pin.
- The map uses Flutter Map and OpenStreetMap tiles. A place name can be looked up through the app's place-name service; a landmark can be entered manually. The citizen also answers whether the waste blocks access. Contact name and phone are optional.
- The report is saved on the device before the network request begins. It is then submitted as multipart form data with its photo, coordinates, timestamp, location source and report details. The citizen app provides local report history and refreshes report status/AI information through the backend.
- Pending uploads are retried through the sync service. Source code provides offline capture/queue behavior, but a pending offline report cannot enter server-side analysis or the Collection Team queue until it successfully syncs.

### Backend and AI processing

- The backend validates supported images and upload size, hashes the image, stores it in the upload directory, records a report and queued analysis, and creates a status-history entry.
- The AI task is scheduled through FastAPI `BackgroundTasks` after the report commit. This is in-process background work; the inspected source does not show a separate durable job queue.
- Inference uses the configured model path, CPU device and 640-pixel inference size. The configuration's candidate confidence threshold is 0.01; a separate manual-review threshold is 0.50.
- The AI result includes bounding boxes, class names, confidence scores, detection count, image dimensions, processing time and a union-of-boxes coverage ratio. The backend writes an annotated photo.
- A result with no detections or any retained detection below the review threshold is marked for review. The result is not treated as an automatically approved report for priority until it succeeds or a Local Collection team verifies it.

### Priority calculation

Priority is rule-based, not a second trained AI model. The current code derives an image-coverage severity label from the bounding-box union ratio: below 20% is Low, 20% to below 50% is Medium, and 50% or above is High. The score adds 1, 2 or 3 severity points respectively, 2 points when the citizen says access is blocked, and 1 point if the report is older than 72 hours at the time the priority is calculated. Scores up to 3 map to Low priority, 4–5 to Medium, and 6 or more to High. The code calculates this when AI processing succeeds or a report is human-verified; the audit found no scheduled job that continuously recalculates the age bonus.

Coverage is a proportion of the photograph covered by predicted boxes. It is not a measurement of physical area, heap volume or actual waste mass.

### Local Collection Team workflow

- Authenticated team members can view the available-report queue and claim a report. The queue orders records by priority score, then report and receipt times.
- A claimed assignment can be field-verified, rejected with a reason, started and marked collected. The collection endpoint accepts a note and collection photograph; assignment and report statuses are updated and history is retained.
- The app has map and task/history views for a team's own tasks. Its navigation screen explicitly states that it does not calculate routes or travel times; it can direct users to a maps app.
- A mock repository with demo records also exists in the source tree, but the current provider configuration selects the API-backed repository. The mock implementation must not be presented as live backend data.

## 4. Technologies identified

| Area | Evidence in the current project |
|---|---|
| Mobile | Flutter and Dart; Riverpod; `image_picker`; `geolocator`; `flutter_map`; `latlong2`; `connectivity_plus`; `sqflite`; `http`; preferences and secure-storage packages |
| Backend | Python; FastAPI; Pydantic settings/schemas; SQLAlchemy; GeoAlchemy2; Alembic; Pillow; OpenCV; PyTorch; Ultralytics |
| Database | PostgreSQL with PostGIS spatial columns and GiST indexes; migrations are present |
| Maps and place names | OpenStreetMap map tiles via Flutter Map; app place-name service uses Nominatim |
| AI runtime | CPU inference configured at 640 image size; model weights stored in the repository under `ai_model/models/weights.pt` |
| Storage | Device-side SQLite and local photo paths; backend-side file uploads plus PostgreSQL metadata |

Package versions and relevant environment-specific setup should be taken from `pubspec.yaml`, `requirements.txt`, environment configuration and migrations when the methodology chapter is drafted.

## 5. Database structure

The SQLAlchemy models and Alembic migrations define these main entities:

- `citizen_devices`: anonymous citizen device/session token hashes and revocation metadata.
- `waste_reports`: reference code, citizen device, photo path/hash, spatial point, location source/accuracy, report and receipt times, place/landmark/description, access-blocking answer, AI and collection states, category/confidence/coverage, severity/priority and optional division/team links.
- `report_contacts`: optional contact details associated with a report.
- `ai_analysis`: analysis status, model name/version, category, confidence, detections, coverage, review flag, processing time and errors.
- `kampala_divisions`, `collection_teams`, and `collection_team_members`: team structure and service-area geometry.
- `collector_sessions`: revocable collector login sessions.
- `report_assignments`: claimed work, assigned team/member, lifecycle timestamps, notes and collection evidence/idempotency data.
- `report_status_history`: status transitions, actor type, optional team member, time and note.

Spatial columns use SRID 4326 and spatial indexes are defined. The report model has a division foreign key and report queries accept division filtering. The inspected submission path does not assign a Kampala division to incoming reports, and the review did not find division-boundary seed data or an automated point-in-polygon assignment workflow. Therefore, automatic division classification should not be claimed without further evidence.

## 6. AI model and dataset findings

### Model evidence

- A 5.5 MB model weight file is present at `ai_model/models/weights.pt`.
- The checkpoint's static metadata contains `yolo11n.yaml` and the class name `waste_heap`; the runtime AI task labels the model “YOLOv11 Nano waste detector.” This supports describing the deployed inference class as waste-heap detection, not material classification.
- The inspected data/model folders contain no training script, dataset YAML, annotation files, training logs, evaluation output, confusion matrix, training graphs or metric report. The weights' provenance, exact training configuration, train/validation/test split, and measured performance therefore remain unverified.

### Dataset files

The raw dataset directory contains 144 image files, grouped by folder name:

| Raw folder | File count |
|---|---:|
| `large heaps` | 64 |
| `negative images` | 50 |
| `small heaps` | 30 |
| **Total** | **144** |

These are folder counts, not proof of unique, labelled, cleaned, Kampala-origin or model-training examples. No annotations or train/validation/test split were found in the inspected dataset folders. `custom_kampala`, `processed`, `training`, `evaluation`, and `notebooks` had no files during the audit. The origin and collection permissions for the images are unknown.

### Correct AI description for the report

The current model is a one-class waste-heap detector. It does not output categories such as plastic, organic, construction or mixed waste in the inspected implementation. Severity is calculated separately from image-space box coverage, and collection priority is calculated from severity, the reported access blockage and the report's age at evaluation. Model performance must remain unreported until validated metrics and their evaluation dataset are supplied.

## 7. Implementation status

### Present in source code

- Citizen mobile screens for home, onboarding, photo capture, location confirmation, report review/submission, report list/details, map and status.
- Local report persistence and queued synchronization with anonymous citizen sessions and idempotent report submission.
- Backend report/session APIs, photo handling, AI analysis/status retrieval, PostGIS models and migrations.
- CPU-side YOLO inference and annotated-image generation; explainable priority rules.
- Local Collection Team sign-in and API-backed available reports, claim, task, verification, rejection, start, collection evidence and history workflows.
- Test source files for Flutter and backend behaviors.

### Partly implemented or runtime status not established

- Source has both citizen and Collection Team apps, but this audit did not launch either app or verify an installed build, deployed API, live PostgreSQL/PostGIS database or actual team usage.
- Spatial division/team structures and filters exist, but automatic division assignment and populated city-boundary data were not found.
- A model and raw image folders exist, but reproducible training and evaluation evidence is missing.
- Test cases exist, but no test results were produced during this audit; tests were not run.
- No actual experiment hardware or evaluation setup is documented beyond the citizen smartphone as the photo/GPS device and CPU inference in code.

### Not found as implemented functionality

- Firebase backend/storage/authentication from the original synopsis.
- Leaflet-based web GIS dashboard or a separate Admin Dashboard.
- Integration with KCCA or another government system.
- Smart-bin/ESP32/ultrasonic/GSM/IoT monitoring.
- Automated route optimization or in-app route/time calculation.
- Multi-material waste classification or physical-area/volume estimation.

The source has a map in the mobile interfaces; this is different from the planned web administration dashboard and does not establish government-system integration.

## 8. Documentation inconsistencies and development history

1. **Synopsis versus implementation:** The August 2026 synopsis presents Firebase, YOLOv8, and a Leaflet web dashboard as the proposed stack and mentions multiple material categories. Current source instead uses a FastAPI/PostgreSQL/PostGIS backend, Flutter Map/OpenStreetMap in mobile interfaces, and a one-class waste-heap detector. The synopsis also describes smart bins and route optimization as future scope; neither was found in the current implementation.
2. **AI planning documents versus checkpoint:** Earlier AI development material specifies YOLOv8n and proposes a labelled dataset/training split. The current checkpoint metadata indicates YOLO11n, and the runtime uses a YOLO11 Nano model label. No project training/evaluation artifacts establish the exact path from raw images to the current checkpoint.
3. **October project summary versus current repository:** The “CleanKampala Project Summary and Database Architecture” is dated 21 October 2026 and says the backend, AI and collection side are not yet built and reports are stored only on the phone. The current repository contains backend APIs, database models/migrations, AI inference code, a model file and Collection Team app/API source. That PDF is a historical status snapshot, not a reliable description of the current implementation.
4. **Design plan versus current app:** The architecture material discusses a web dashboard and admin interface. The inspected app provides mobile citizen and Local Collection team entry points; no separate web dashboard or Admin Dashboard source was found.

These are document-version differences rather than evidence that the earlier materials are incorrect for their date. The final report should use the synopsis for the original problem and approved title, describe current code for implementation, and explain changed design decisions transparently.

## 9. Testing and results evidence

Flutter test files cover report models, citizen sessions, API clients, local storage/synchronization, priority/status widgets and Collection Team repositories/workflows. Backend test source covers report APIs, fingerprinting, AI inference/priority and Collection Team logic/provisioning/queues. These files show intended test coverage only. The audit did not execute tests, and no verified run output, model metric report, confusion matrix, training graph, user-study record, API run log, or implementation screenshots were identified in the reviewed project folders.

Accordingly, Chapter 4 must not claim that these tests passed or report model performance unless actual dated test outputs and evaluation evidence are provided. The raw dataset photos may be suitable as clearly labelled dataset examples after their origin, permissions, relevance and annotation status are confirmed; they should not be presented as model predictions or evaluation results.

## 10. Evidence gaps to resolve before drafting

- Dataset source, collection dates/locations, permissions, deduplication and whether any images are personally collected in Kampala.
- Dataset labeling/annotation process and class definitions; exact dataset used to train `weights.pt`.
- Training configuration, train/validation/test split, hardware used for training, and evaluation metrics/results.
- Whether the app/API/database were deployed and demonstrated; environment/version details and evidence of end-to-end operation.
- Actual test execution records, test case outcomes and devices used.
- Whether divisions and Local Collection team records were populated, and how team accounts are provisioned in the intended demonstration.
- Any implementation decisions or user feedback not recorded in source/documentation.

These gaps should be asked about before writing corresponding factual sections. No values or claims have been filled in by assumption.

## 11. Materials reviewed

- Current Flutter project under `smart_waste_app`, including citizen and collector code, app dependencies, Android configuration and test source files.
- Current backend under `smart_waste_backend`, including API modules, models, schemas, migrations, requirements, provisioning scripts and test source files. Environment secrets were not opened.
- AI model/data tree under `ai_model`, including raw image folders and the model checkpoint's static metadata.
- `Project Report Guidelines & Checklist.jpg` and `project report guidelines.jpeg` in `Project documentation`. The separate `guidelines for presentation slides.jpeg` was intentionally excluded, as requested.
- `SYNOPSIS_Cherie.PDF`, `CleanKampala Project Summary and Database Architecture.pdf`, `Smart waste best architecture.pdf`, `AI development roadmap.pdf`, and `ai_dev_phases.pdf` in `D:\AI docs for CLEANKAMPALA`.

## 12. Audit conclusion

The current CleanKampala source describes a more complete software prototype than the older synopsis and October summary: it contains a citizen reporting flow, offline-capable local storage and synchronization, a backend API with geospatial database models, one-class AI inference, explainable priority scoring, and a Local Collection Team mobile/API workflow. The main academic limitation is evidence: model training provenance and performance, dataset documentation, test outcomes, runtime deployment and end-to-end demonstration evidence are not established by the reviewed files. The report can accurately explain the architecture and source-level implementation, but it must keep these evidence gaps visible and avoid unsupported claims.
