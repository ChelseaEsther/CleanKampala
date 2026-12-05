# CleanKampala Final-Year Project Report
## Stage 2: Report Structure and Content Plan

**Approved project title:** Smart Urban Waste Detection and Collection Management System  
**Project name:** CleanKampala  
**Planning target:** 69 pages total, counting the cover, preliminary pages, five chapters and references.  
**Maximum:** 75 pages. The six-page difference between the target and maximum is a contingency, not a page-filling allowance.  
**Formatting authority:** `Project Report Guidelines & Checklist.jpg` / `project report guidelines.jpeg` in `Project documentation`. The separate presentation-slides guideline is excluded.  
**Basis:** Stage 1 audit in `Stage-1-Project-Audit.md` and the current project source. The synopsis is used for the project title and original problem; it is not treated as proof of current implementation.

## 1. Sequence and page budget

The sequence below preserves the lecturer's nine preliminary items, the five required chapters and main sections, and References at the end. The subsections proposed below are subordinate headings within the required main sections; they do not create or rename chapters.

| Report part | Planned pages | Page-numbering plan |
|---|---:|---|
| Preliminary pages | 10 | Cover unnumbered; declaration begins Roman numeral i; Table of Contents begins viii and may continue to ix |
| Chapter 1: Introduction | 7 | Arabic numbering starts at 1 |
| Chapter 2: Literature Review | 10 | Arabic numbering continues |
| Chapter 3: Methodology | 21 | Arabic numbering continues |
| Chapter 4: Result Analysis & Discussion | 14 | Arabic numbering continues |
| Chapter 5: Conclusion & Future Enhancement | 3 | Arabic numbering continues |
| References | 4 | Arabic numbering continues |
| **Planned total** | **69** | **Six pages below the absolute 75-page maximum** |

The allocation assumes one page each for the cover, the seven listed single-page preliminary statements/lists, and a two-page Table of Contents. If actual lists, tables, figures or references need more space, shorten narrative sections while preserving all required content. Do not add filler or exceed 75 pages. The estimates are planning values; the final count must be checked after formatting.

## 2. Preliminary pages

| Required item | What it should contain | Project material / support | Missing evidence or input | Figures/tables | External academic sources | Pages |
|---|---|---|---|---|---|---:|
| **1. Cover Page** | Required project title, degree/programme, student and institutional details, supervisor, and submission date in the lecturer's cover format. | `Project documentation/Project- cover page.docx`; title in `D:\AI docs for CLEANKAMPALA\SYNOPSIS_Cherie.PDF`. | Confirm spelling and required current student, programme, department, institution, supervisor and submission details against the cover template. | None. | None. | 1 |
| **2. Declaration by Student (i)** | Student's declaration text and signature/date fields, using the institution's approved wording. | `Project documentation/Certificate.docx` may be relevant as a reference, but the checklist requires a student declaration. | Confirm required declaration wording and signature/date details; do not assume the certificate is a substitute. | None. | None. | 1 |
| **3. Declaration by Guide / Project Coordinator (ii)** | Guide/coordinator declaration and signature/date fields. | `Project documentation/Certificate.docx` may provide a layout reference if its actual content matches. | Confirm required signer title/name and approved wording. | None. | None. | 1 |
| **4. Acknowledgement (iii)** | Concise, personal acknowledgement of academic, institutional and practical support. | No source text identified in the project files. | Student to provide names/roles to acknowledge and confirm wording. | None. | None. | 1 |
| **5. Abstract (iv)** | One-page summary of the problem, objective, implemented system, method, actual evidence/results and conclusion. Draft only after results and unresolved facts are settled. | Synopsis title/problem; implementation facts from current app/backend/model files; actual result evidence still required. | Verified dataset/training details, evaluation/testing outcomes and objective-achievement evidence. Do not state metrics or testing success until evidence exists. | No figure or table. | Usually none; cite only if the institution explicitly requires citations in abstracts. | 1 |
| **6. List of Figures (v)** | Final figure numbers, captions and page numbers. | Generated from the final figure set. | Final approved figure inventory and final pagination. | The list itself is the required list. | None. | 1 |
| **7. List of Tables (vi)** | Final table numbers, titles and page numbers. | Generated from the final table set. | Final approved table inventory and pagination. | The list itself is the required list. | None. | 1 |
| **8. List of Abbreviations (vii)** | Abbreviations actually used in the report, including AI, API, CPU, GIS, GPS, HTTP, IoU, ML, OSM, PostGIS, SQL, UI and YOLO where applicable. | Current source, requirements and final report text. | Final terminology list; remove unused abbreviations. | Usually a two-column abbreviation/meaning table if the format permits. | None. | 1 |
| **9. Table of Contents (viii)** | Centered heading; all required main sections, subordinate headings, References and page numbers in the exact required order. | Generated from final heading styles and pagination. | Final outline and rendered pagination. | The contents list itself. | None. | 2 |

**Sequence safeguard:** The existing `Certificate.docx` is not an additional required preliminary item in the checklist. Use its wording/layout only if it matches one of the two required declaration pages; do not insert an extra certificate page into the required sequence without further direction from the lecturer.

## 3. Chapter 1: Introduction — 7 pages

### 1.0 Introduction — 2 pages

- **Cover:** Kampala's uncollected roadside/community waste-heap reporting and collection-coordination context; introduce CleanKampala and explain the citizen-to-Local-Collection-Team concept at a high level.
- **Project evidence:** Original project framing and title: `D:\AI docs for CLEANKAMPALA\SYNOPSIS_Cherie.PDF`, sections 1 and 2; current capabilities verified in `smart_waste_app/lib/features/citizen/pages/`, `smart_waste_backend/app/main.py`, `smart_waste_backend/app/reports.py`, `smart_waste_backend/app/ai_tasks.py`, and `smart_waste_backend/app/collector_routes.py`.
- **Missing evidence:** The synopsis includes dated claims about National Cleaning Day, Kampala waste conditions, existing reporting channels and institutional practice. Verify each with reliable current Ugandan/Kampala primary or academic sources before presenting as fact. Do not imply a KCCA partnership.
- **Visuals/tables:** Figure 1.1, high-level CleanKampala system context using the current components only; Table 1.1, concise problem-to-system-response summary.
- **External sources:** Kampala/Uganda solid-waste generation and collection studies; current KCCA/NEMA/government sources for institutional context and National Cleaning Day claims; peer-reviewed research on urban collection/reporting gaps.
- **Pages:** 2.

### 1.1 Objective — 1 page

- **Cover:** State the overall objective and a small set of specific objectives mapped to the implemented prototype: citizen capture/reporting, location-aware submission, server-side waste-heap detection and priority rules, and Local Collection Team task handling. Objectives must be phrased to match actual evidence.
- **Project evidence:** Synopsis title/proposed objective; actual functions in citizen capture/review/sync modules, backend AI and priority modules, and collector routes/repository.
- **Missing evidence:** Confirm the student's final approved objective wording and which objectives the supervisor accepted. Do not promise material-type classification, route optimization or government integration.
- **Visuals/tables:** Table 1.2, objective-to-feature-to-evidence mapping.
- **External sources:** Usually none for the objectives themselves; cite external research only for the problem rationale.
- **Pages:** 1.

### 1.2 Scope — 2 pages

- **Cover:** Users, geographic intent, data captured, system components and implemented boundaries. Distinguish the citizen app, backend, one-class detection, rule-based prioritization and Local Collection Team app. State the important exclusions: no material-category classification, no physical heap-volume measurement, no admin web dashboard, no KCCA integration, no smart-bin hardware and no automated route optimization in the inspected source.
- **Project evidence:** `smart_waste_app/lib/features/citizen/`; `smart_waste_app/lib/features/collector/`; `smart_waste_backend/app/`; `smart_waste_backend/alembic/versions/`; `ai_model/models/weights.pt`; `ai_model/datasets/raw/`.
- **Missing evidence:** Confirm intended deployment boundary, user group and geographic test coverage. Source supports Kampala project intent, but not operational rollout or actual municipal adoption.
- **Visuals/tables:** Figure 1.2, in-scope/out-of-scope context diagram; Table 1.3, implemented, partial/unverified and excluded functions.
- **External sources:** Sources for geographic/operational setting only; project scope derives from project materials and source code.
- **Pages:** 2.

### 1.3 Research Gap (Problem Statement) — 2 pages

- **Cover:** Formulate the specific gap the prototype addresses: a citizen's located waste-heap report must become a reviewable, prioritized collection task. Separate the gap established by literature from the project's response. Avoid claiming that no systems exist unless supported by the review.
- **Project evidence:** Original problem framing in the synopsis, checked against current data flow in `smart_waste_app/lib/features/citizen/services/report_sync_service.dart`, `smart_waste_backend/app/reports.py`, `smart_waste_backend/app/ai_tasks.py`, and `smart_waste_backend/app/collector_routes.py`.
- **Missing evidence:** Literature evidence comparing current Kampala reporting/collection processes with digital and AI/GIS alternatives; confirm local stakeholder or field observations, if any.
- **Visuals/tables:** Table 1.4, documented gap, evidence and CleanKampala response; no new diagram needed if Figure 1.1 already communicates the workflow.
- **External sources:** Peer-reviewed Kampala/Uganda waste-collection research, credible public-sector reports, and research on citizen reporting / geospatial decision support. Cite the evidence supporting the gap.
- **Pages:** 2.

## 4. Chapter 2: Literature Review — 10 pages

The only required main section remains **2.0 Literature Review**. The headings below are proposed subsections under it.

### 2.0.1 Kampala and urban solid-waste collection context — 2 pages

- **Cover:** Kampala/Uganda urban solid-waste handling, collection constraints and environmental/public-health relevance, using research and current official evidence. Avoid unsupported statistics from the synopsis.
- **Project evidence:** Problem framing in the synopsis; project records do not establish citywide waste statistics.
- **Missing evidence:** Verified local statistics, publication dates, geographic boundaries and directly relevant collection-process research.
- **Visuals/tables:** Table 2.1, local problem evidence and source/date; optional Figure 2.1 only if an authoritative city/district map is available and its boundaries are relevant.
- **External sources:** Peer-reviewed Kampala/Uganda waste-management studies; KCCA, NEMA, UBOS or other responsible public-agency publications for current local data.
- **Pages:** 2.

### 2.0.2 Citizen reporting and digital participation — 1 page

- **Cover:** Relevant research on citizen-generated environmental reports, mobile reporting, participation and operational follow-through; distinguish reporting apps from pickup coordination.
- **Project evidence:** Current citizen flow in `smart_waste_app/lib/features/citizen/pages/capture_photo_page.dart`, `confirm_location_page.dart`, `review_report_page.dart` and sync services.
- **Missing evidence:** No CleanKampala user study, adoption data or citizen feedback found.
- **Visuals/tables:** Table 2.2, selected reporting-system approaches and their role; use only well-sourced comparisons.
- **External sources:** Peer-reviewed mobile civic reporting / participatory sensing / environmental crowdsourcing studies; official sources for any named comparator product.
- **Pages:** 1.

### 2.0.3 Computer vision and one-class waste-heap object detection — 2 pages

- **Cover:** Detection versus classification, bounding boxes, confidence, and the role/limits of one-class waste-heap detection. Explain why classifying materials is outside the current model's evidence.
- **Project evidence:** `smart_waste_backend/app/ai_inference.py`, `smart_waste_backend/app/ai_tasks.py`, static model metadata in `ai_model/models/weights.pt` (YOLO11n / `waste_heap`).
- **Missing evidence:** Model training provenance, annotation standard, class taxonomy history, validation data and performance are absent.
- **Visuals/tables:** Figure 2.2, generic object-detection concept; Table 2.3, detection vs. material classification vs. coverage-based severity, clearly mapping project scope.
- **External sources:** Primary computer-vision/object-detection research; authoritative YOLO11/Ultralytics technical documentation. Use the source appropriate to the actual YOLO11 Nano inference implementation, not the older YOLOv8 proposal as current fact.
- **Pages:** 2.

### 2.0.4 YOLO-family detectors and constrained inference — 1 page

- **Cover:** Relevant model family concepts and considerations for CPU inference; only explain architecture details that can be substantiated for the checkpoint and runtime.
- **Project evidence:** `smart_waste_backend/app/ai_inference.py`; `smart_waste_backend/app/config.py`; `smart_waste_backend/requirements.txt`; `ai_model/models/weights.pt`.
- **Missing evidence:** Checkpoint training/export details, measured inference latency on the target device and comparison against other models.
- **Visuals/tables:** Table 2.4, model/runtime facts verified from code versus unknown training facts.
- **External sources:** Original or primary YOLO-family technical papers where available and official Ultralytics documentation for model-specific claims.
- **Pages:** 1.

### 2.0.5 Waste-image datasets, annotation and domain shift — 2 pages

- **Cover:** Waste-image dataset creation, object-box annotation, negative examples, dataset balance, split leakage, local-domain relevance and limits of training on small datasets.
- **Project evidence:** Raw folders `ai_model/datasets/raw/large heaps/` (64 files), `small heaps/` (30), and `negative images/` (50); empty `processed/`, `custom_kampala/`, `training/`, `evaluation/`, and `notebooks/` folders in the audited state; AI development PDFs describe an earlier planned workflow.
- **Missing evidence:** Origin/licensing/consent, Kampala provenance, labeling files, cleaning/deduplication, dataset used for training, train/validation/test splits and augmentation/preprocessing.
- **Visuals/tables:** Figure 2.3, selected raw image examples only after provenance/permission is confirmed and explicitly labelled as unverified raw samples; Table 2.5, dataset and annotation requirements compared with evidence available.
- **External sources:** Primary papers/documentation for public waste datasets such as TACO only if it is established that they were used or are relevant comparison data; peer-reviewed work on dataset bias/domain adaptation and object-detection annotation. Do not state TACO, TrashNet or Kaggle data trained this checkpoint without evidence.
- **Pages:** 2.

### 2.0.6 GIS, spatial reporting and collection prioritization — 1 page

- **Cover:** Mobile GIS reporting, spatial data, mapping and interpretable task prioritization; separate a map from routing/optimization.
- **Project evidence:** `smart_waste_app/lib/features/citizen/pages/map_page.dart`; `smart_waste_app/lib/features/collector/pages/collector_map_page.dart`; `smart_waste_backend/app/models.py`; `smart_waste_backend/app/priority.py`; `smart_waste_backend/app/reports.py`.
- **Missing evidence:** No spatial field validation, city division assignment proof, route-performance study or deployed operational dataset.
- **Visuals/tables:** Figure 2.4, conceptual report-to-map flow; Table 2.6, AI detections vs. rule-based priority factors.
- **External sources:** Peer-reviewed GIS/mobile decision-support and municipal collection-prioritization research; authoritative OSM/PostGIS sources for technical definitions if needed.
- **Pages:** 1.

### 2.0.7 Related systems and synthesis — 1 page

- **Cover:** Compare a small number of relevant research systems by purpose, input, analytics, geospatial output and operational workflow. Synthesize what is useful for CleanKampala without claiming novelty beyond evidence.
- **Project evidence:** Current architecture/code and the synopsis's proposed context.
- **Missing evidence:** Verified comparator capabilities and comparable evaluation conditions.
- **Visuals/tables:** Table 2.7, concise related-work comparison; final paragraph synthesizes the literature into the gap stated in 1.3.
- **External sources:** Primary research papers and authoritative system documentation for each compared system.
- **Pages:** 1.

## 5. Chapter 3: Methodology — 21 pages

The only required main section remains **3.0 Methodology**. The proposed subsections cover design, implementation, dataset, model, hardware, integration and testing without changing the chapter structure.

### 3.0.1 Development and study approach — 1 page

- **Cover:** The actual software development and evaluation approach used for the project, separating development methodology from AI model training methodology.
- **Project evidence:** Source history is not itself proof of a named method; `smart_waste_app/`, `smart_waste_backend/`, and AI folders show the work products only.
- **Missing evidence:** Student confirmation of the development lifecycle actually followed (for example, whether there were iterative requirements/design/build/review cycles), project dates and supervisor evaluation method. Do not label the project Agile/Waterfall without confirmation.
- **Visuals/tables:** Table 3.1, development stages and resulting artifacts, populated only from confirmed project history.
- **External sources:** A standard software engineering methodology reference only if a specific method was used and discussed.
- **Pages:** 1.

### 3.0.2 Requirements and system architecture — 2 pages

- **Cover:** User roles, functional/nonfunctional requirements grounded in the actual app and API, component boundaries, and current architecture.
- **Project evidence:** `smart_waste_app/lib/main.dart`, `main_collector.dart`; backend `app/main.py`, router registration, config, and API clients; `Stage-1-Project-Audit.md`.
- **Missing evidence:** Approved requirements list, deployment environment and any service-level targets.
- **Visuals/tables:** Figure 3.1, verified system architecture (Citizen App → FastAPI → PostgreSQL/PostGIS + file storage and inference → Local Collection Team App); Table 3.2, requirements-to-implementation mapping. Do not include Firebase, Leaflet web dashboard or Admin Dashboard as current components.
- **External sources:** Usually minimal; cite technical standards only where the report defines them.
- **Pages:** 2.

### 3.0.3 Citizen App — 2 pages

- **Cover:** Capture/select image, obtain or adjust location, place-name/landmark details, blocked-access response, optional contact, local saving, upload/sync, report history and status retrieval. Explain what remains available offline and what requires synchronization.
- **Project evidence:** `smart_waste_app/lib/features/citizen/pages/capture_photo_page.dart`; `confirm_location_page.dart`; `review_report_page.dart`; `my_reports_page.dart`; `map_page.dart`; `services/local_reports_db.dart`; `services/report_sync_service.dart`; `services/clean_kampala_api_client.dart`.
- **Missing evidence:** Current phone model/Android version, actual run screenshots, user acceptance and network-condition test records.
- **Visuals/tables:** Figure 3.2, citizen report workflow; Figures 3.3–3.4, real app capture and location/review screens if screenshots are supplied; Table 3.3, report fields and source.
- **External sources:** Official Flutter/plugin documentation for claims about framework APIs; no external source for project-specific behavior.
- **Pages:** 2.

### 3.0.4 Local Collection Team workflow — 2 pages

- **Cover:** Sign-in/session model; available-report queue; claim; field verification or rejection; task start; completion note/photo; history and map. Distinguish the live API-backed repository from the demo mock repository. State that route/time calculation is not implemented.
- **Project evidence:** `smart_waste_app/lib/main_collector.dart`; `features/collector/providers/collector_providers.dart`; `repositories/collector_api_task_repository.dart`; `repositories/mock_task_repository.dart`; `pages/collector_map_page.dart`; `pages/collection_confirmation_page.dart`; backend `app/collector_routes.py` and `app/collector_logic.py`.
- **Missing evidence:** Collector device screenshots, account provisioning/deployment evidence, actual team feedback and completed-task records.
- **Visuals/tables:** Figure 3.5, Local Collection Team workflow; Figure 3.6, real map/task/detail screen; Table 3.4, allowed status transitions and evidence.
- **External sources:** Official Flutter/map package docs if required; no external source for project-specific API flows.
- **Pages:** 2.

### 3.0.5 Backend and API — 2 pages

- **Cover:** FastAPI routers; anonymous citizen sessions; multipart report ingestion/validation; photo storage; report/status/analysis endpoints; collector authentication/task routes; idempotency and failure-state behavior that can be explained accurately.
- **Project evidence:** `smart_waste_backend/app/main.py`; `citizens.py`; `reports.py`; `collector_routes.py`; `collector_auth.py`; `security.py`; `schemas.py`; Flutter client files `clean_kampala_api_client.dart` and `collector_api_client.dart`.
- **Missing evidence:** A dated live API demonstration, deployed configuration and performance/load observations.
- **Visuals/tables:** Figure 3.7, API communication/data-flow diagram; Table 3.5, selected endpoint/method/purpose/authentication summary.
- **External sources:** Official FastAPI, Pydantic and HTTP documentation for framework/protocol definitions; project source for endpoints.
- **Pages:** 2.

### 3.0.6 Database design — 2 pages

- **Cover:** PostgreSQL/PostGIS storage, main entities, relationships, geospatial point, indexes, state/history, report/AI/assignment/evidence records and migration approach. Clearly distinguish schema support for division/service-area data from actual populated data or automatic assignment.
- **Project evidence:** `smart_waste_backend/app/models.py`; `app/database.py`; `alembic/versions/20261116_0001_initial_schema.py`; subsequent migration files, especially `20261126_0004_collector_sessions_and_evidence.py`.
- **Missing evidence:** Live DB schema/version and sample sanitized rows; division/team seed data; point-to-division assignment evidence.
- **Visuals/tables:** Figure 3.8, ER diagram from current models; Table 3.6, entity-purpose-key relationships; optional Table 3.7, key state fields.
- **External sources:** PostgreSQL/PostGIS official documentation for spatial types/indexes; no external source for the project's specific schema.
- **Pages:** 2.

### 3.0.7 AI model definition and inference — 2 pages

- **Cover:** One-class YOLO11 Nano waste-heap detection, image input, CPU inference, 640 image size, candidate/review thresholds, bounding boxes/confidences, annotated output, AI status/review logic. Explain that this is detection, not multiple material classification. Define the separate coverage-based severity and rule-based priority without implying learned severity.
- **Project evidence:** `smart_waste_backend/app/ai_inference.py`; `app/ai_tasks.py`; `app/config.py`; `app/priority.py`; `ai_model/models/weights.pt`; pinned libraries in `smart_waste_backend/requirements.txt`.
- **Missing evidence:** Training provenance, exact run configuration, weight origin, optimizer/epochs/augmentations, measured device latency and evaluation results. The YOLO11 Nano label is present in runtime/static checkpoint metadata; training history is not.
- **Visuals/tables:** Figure 3.9, verified inference flow; Figure 3.10, actual prediction/annotated image only after a real inference output is supplied; Table 3.8, model inputs/outputs/configuration with source or “not documented” for unknown values.
- **External sources:** Primary/official YOLO11 and Ultralytics documentation for model definition; object detection/evaluation research for concepts. Do not cite a YOLOv8 workflow as the implemented model.
- **Pages:** 2.

### 3.0.8 Dataset used and preparation — 2 pages

- **Cover:** Dataset actually used to create the checkpoint, source and permission, inclusion/exclusion, class labels, bounding-box annotation, preprocessing, split and sample counts. Use exact numbers only when traceable to the training dataset, not merely current raw folder counts.
- **Project evidence:** `ai_model/datasets/raw/large heaps/` (64 files), `small heaps/` (30), `negative images/` (50); no annotation/config/training outputs found in `ai_model/datasets/processed/`, `custom_kampala/`, `training/`, `evaluation/`, or `notebooks/`. AI plans in `D:\AI docs for CLEANKAMPALA\ai_dev_phases.pdf` are proposals, not proof of use.
- **Missing evidence:** Dataset provenance/rights; whether photos are Kampala/collected by student; whether these 144 files were used; annotation files and guidance; actual split and balancing; preprocessing/augmentation; exact data source for `weights.pt`.
- **Visuals/tables:** Figure 3.11, sample raw images only after rights/provenance confirmation and labelled as raw examples; Figure 3.12, dataset preparation flow only after actual steps are confirmed; Table 3.9, dataset source/class/split counts with evidence references.
- **External sources:** Primary papers/documentation for any public dataset actually used and peer-reviewed annotation/dataset methodology. Do not claim TACO, TrashNet or Kaggle use without confirmation.
- **Pages:** 2.

### 3.0.9 Smartphone hardware and experimental setup — 2 pages

- **Cover:** Smartphone as citizen-side camera/GPS/network device; backend CPU inference environment; database/storage/network configuration; test devices and experimental conditions. Do not describe the phone as an embedded IoT system.
- **Project evidence:** `smart_waste_app/pubspec.yaml`; `smart_waste_app/android/app/src/main/AndroidManifest.xml`; `smart_waste_backend/app/config.py`; `requirements.txt`; `app/ai_inference.py`; project report/synopsis hardware description.
- **Missing evidence:** Phone make/model, Android/Flutter versions used for demo, backend host/OS/CPU/RAM, PostgreSQL/PostGIS versions, inference machine, network conditions, camera/GPS settings and any hardware actually used. Do not expose `.env` values or secrets.
- **Visuals/tables:** Figure 3.13, hardware/software block diagram (citizen smartphone → API/inference host → database/media storage → Local Collection Team smartphone); Table 3.10, hardware/software setup and evidence status.
- **External sources:** Official platform/dependency docs for technical requirements; report only observed setup details as experiment facts.
- **Pages:** 2.

### 3.0.10 System integration and data flow — 2 pages

- **Cover:** End-to-end report lifecycle from photo/location acquisition through local queue, backend validation/storage, AI inference, priority calculation, team claim/verification/collection, and citizen status refresh. Identify online/offline boundaries and errors/retries.
- **Project evidence:** `report_sync_service.dart`; `clean_kampala_api_client.dart`; backend `reports.py`; `ai_tasks.py`; `priority.py`; `collector_routes.py`; collector API repository and report status models.
- **Missing evidence:** End-to-end runtime recording/test output. Source wiring does not prove that a configured deployment successfully completed the entire workflow.
- **Visuals/tables:** Figure 3.14, end-to-end sequence diagram; Table 3.11, component/message/data exchanged.
- **External sources:** Official API/framework documentation only for protocol descriptions; core integration facts come from project code.
- **Pages:** 2.

### 3.0.11 Testing methodology — 2 pages

- **Cover:** Test levels and planned/actual cases: citizen capture/location, local persistence/offline queue, API validation/session/idempotency, database constraints/spatial behavior, model inference/review/priority, collector access/status/evidence, and integration. Describe expected and observed results only where dated run evidence is provided.
- **Project evidence:** Flutter tests in `smart_waste_app/test/`; backend tests in `smart_waste_backend/tests/` and `smart_waste_backend/ai_tests/`; API and test-suite scripts under `smart_waste_backend/scripts/`.
- **Missing evidence:** Test execution logs, exact date/environment, device(s), dataset for AI tests, actual observed results and defects. Test source files alone are not evidence of passing tests.
- **Visuals/tables:** Table 3.12, test case, expected outcome, actual evidence and status; Figure 3.15 only if genuine test execution screenshots/logs exist.
- **External sources:** Software-testing methods/standards only for adopted terminology; cite official test-framework docs if needed. Test outcomes must come from project evidence.
- **Pages:** 2.

## 6. Chapter 4: Result Analysis & Discussion — 14 pages

The only required main section remains **4.0 Result Analysis & Discussion**. The estimates assume the student supplies genuine screenshots, test outputs and model-evaluation evidence. If evidence is unavailable, omit unsupported result claims and revise the page plan without adding filler.

### 4.0.1 Implemented application results — 3 pages

- **Cover:** Actual citizen and Collection Team screens and the user workflow demonstrably available in the final app build. Label mock/demo data accurately.
- **Project evidence:** UI code in `smart_waste_app/lib/features/citizen/pages/` and `features/collector/pages/`; Stage 1 found no current app screenshots in the reviewed folders.
- **Missing evidence:** Real, dated screenshots from the app, device/build information and confirmation whether shown data are live, mocked or seeded.
- **Visuals/tables:** Figures 4.1–4.4, selected citizen capture/location/review/status and team queue/map/task screens; Table 4.1, screen/function/evidence note. Keep screenshots legible and selective.
- **External sources:** None for screenshots/results; external sources may support a referenced usability interpretation.
- **Pages:** 3.

### 4.0.2 Backend, API and database results — 2 pages

- **Cover:** Actual report submission/status, database persistence, AI result retrieval, collector claim/transition and evidence behavior based on executed demonstrations/tests.
- **Project evidence:** Backend API/test source, migrations and Flutter API clients.
- **Missing evidence:** Run logs, sanitized database/API outputs, date/environment and verified end-to-end records. Source endpoints are not execution results.
- **Visuals/tables:** Table 4.2, API/database test outcomes; one or two genuine API or workflow screenshots if available.
- **External sources:** None for project outcomes; official framework sources only if interpreting a technical property.
- **Pages:** 2.

### 4.0.3 AI detections and annotated examples — 2 pages

- **Cover:** Genuine model outputs on identified images, including correct and incorrect/missed detections, confidence and box/coverage calculation. Explain that image-space coverage is a proxy, not physical volume.
- **Project evidence:** `ai_inference.py`, `ai_tasks.py`, checkpoint and raw images.
- **Missing evidence:** Actual model prediction outputs, image-to-label mapping and ground truth; no inference examples or evaluation report were found in the audit.
- **Visuals/tables:** Figures 4.5–4.7, actual annotated image examples with image IDs and ground truth; Table 4.3, example prediction/confidence/coverage and human assessment. Do not manufacture examples.
- **External sources:** Primary object-detection evaluation sources only to explain the result measures.
- **Pages:** 2.

### 4.0.4 Quantitative model evaluation — 3 pages

- **Cover:** Dataset and split used for evaluation; precision, recall, F1, mAP/IoU and confusion/error analysis only if actual reproducible values are available and metrics fit the one-class detector. State sample size and evaluation conditions.
- **Project evidence:** Model/runtime code and any training/evaluation artifacts later supplied. None were present in the audited model tree.
- **Missing evidence:** Ground-truth test annotations, predictions, evaluation script/output, split, metrics, confidence/IoU thresholds and checkpoint identification. Without these, report explicitly that quantitative performance could not be established; do not invent charts or numerical results.
- **Visuals/tables:** Table 4.4, actual metric results and definitions; Figures 4.8–4.9, confusion/error or precision-recall/training curves only if produced from real runs.
- **External sources:** Primary papers or authoritative technical references for metric definitions and detection-evaluation protocol.
- **Pages:** 3.

### 4.0.5 Functional, integration and user-side testing — 2 pages

- **Cover:** Test cases and observed outcomes for citizen reporting, offline synchronization, API/database, collector task lifecycle, image/location inputs and integration. Report failures and limitations too.
- **Project evidence:** Existing Flutter/backend test source lists. No verified test run output was found during Stage 1; no tests were run in this audit.
- **Missing evidence:** Test run results, device/environment, actual evidence and any user acceptance/usability feedback.
- **Visuals/tables:** Table 4.5, case/expected/observed/pass-fail/evidence; include only genuine run logs/screenshots.
- **External sources:** Testing-standard references only if an adopted standard or method is used; no external source can substantiate CleanKampala test outcomes.
- **Pages:** 2.

### 4.0.6 Discussion against objectives and limitations — 2 pages

- **Cover:** Interpret evidence against each objective; distinguish source-level capability from verified operation; discuss dataset/model limitations, offline and integration boundaries, division assignment, routing and deployment gaps.
- **Project evidence:** Chapters 3 and 4 evidence; Stage 1 audit findings and current source.
- **Missing evidence:** Final objective approval and enough actual outcome evidence to judge achievement.
- **Visuals/tables:** Table 4.6, objective/evidence/assessment/limitation mapping.
- **External sources:** Relevant literature from Chapter 2 to contextualize findings, not to substitute for missing results.
- **Pages:** 2.

## 7. Chapter 5: Conclusion & Future Enhancement — 3 pages

The only required main section remains **5.0 Conclusion & Future Enhancement**.

### 5.0.1 Conclusion — 2 pages

- **Cover:** Problem addressed, verified system components and technologies, evidence-based objective achievement and contribution. State limitations plainly and make no claim of city deployment, authority partnership, successful model performance or completed testing without proof.
- **Project evidence:** Current implementation and final results in Chapters 3–4; title/problem in synopsis.
- **Missing evidence:** Final test/model outcomes and student confirmation of which objectives were approved/achieved.
- **Visuals/tables:** No new figure; a brief objective-achievement summary may use a table only if it adds clarity and does not repeat Chapter 4.
- **External sources:** No new literature required; cite prior research only where needed for context.
- **Pages:** 2.

### 5.0.2 Future Enhancement — 1 page

- **Cover:** Realistic next steps based on documented limitations: locally collected and labelled Kampala images, reproducible model evaluation, improved one-class detector, validated GIS/division assignment, deployment/security/scalability, route optimization and smart-bin sensing. Clearly label all as future work.
- **Project evidence:** Current source boundaries and future-scope discussion in the synopsis/AI planning files.
- **Missing evidence:** Prioritization of future work by the student/supervisor; no future item should be described as completed.
- **Visuals/tables:** Table 5.1, limitation-to-future-work mapping; no speculative architecture diagram required.
- **External sources:** Chapter 2 research may support why an enhancement is useful; no new sources are necessary for the list itself.
- **Pages:** 1.

## 8. References — 4 pages

- Place references **at the end**, after Chapter 5. Do not create another chapter or place references earlier.
- Use only sources actually cited in the report. Required source groups are: peer-reviewed Kampala/Uganda waste-management research; current public-agency sources for local facts; primary computer-vision/YOLO and dataset sources; GIS/mobile decision-support research; and official framework/database documentation for software-specific details.
- The prompt proposes IEEE if the university has no style, subject to the student's confirmation. Confirm the required style before drafting the final citations.
- Expected length is a planning estimate, not a target to pad. Four pages should accommodate a focused, credible bibliography; if more space is needed, use contingency pages while keeping the final document under 75 pages.
- **Figures/tables:** None.
- **External academic sources:** All literature used in Chapter 2 plus primary methods sources actually cited in Chapters 3–4. Do not include uncited references.
- **Pages:** 4.

## 9. Figure and table planning register

All proposed figures and tables remain conditional on evidence and should be numbered by chapter. Every included figure/table must be introduced and discussed in its section.

| Chapter | Planned visual content | Source / evidence condition |
|---|---|---|
| 1 | High-level current-system context; objective/response and scope tables | Architecture must use current app/backend/AI components only; no planned web dashboard or IoT block as implemented |
| 2 | Detection concept; literature comparison; dataset/annotation evidence table; GIS/priority concepts | Academic/official sources must support the claims; raw images only with source and permission confirmed |
| 3 | Current architecture; citizen and Local Collection Team workflows; API data flow; current ER diagram; AI inference flow; dataset preparation flow; smartphone/backend block diagram; end-to-end sequence | Derive diagrams from current code/schema; mark unknown data and future functions; use real app screenshots only when supplied |
| 4 | Actual app screenshots; API/test result tables; actual predictions and metrics; objective/evidence assessment | No fabricated screenshots, training curves, confusion matrices, API outcomes or performance numbers |
| 5 | Limitation-to-future-work table | Future items must be labelled as proposed enhancements |

## 10. Unresolved information needed before Stage 3

The following items cannot be established from the current project files and should be clarified before drafting the affected factual sections:

1. **Dataset provenance:** Were the 144 raw images used to train the current checkpoint? Where did each group come from, were any personally collected in Kampala, what dates/locations apply, and are the images cleared for academic/report use?
2. **Labels and training:** Where are the bounding-box labels, dataset YAML, preprocessing/augmentation records, train/validation/test split and training run configuration? Which exact dataset produced `weights.pt`?
3. **Model results:** Do actual predictions, evaluation scripts/logs or metrics exist elsewhere (precision, recall, F1, mAP, confusion/error examples)? If not, confirm that no quantitative performance claim can be made.
4. **Experimental setup:** What smartphone make/model and Android version were used? What host/OS/CPU/RAM, database/PostGIS versions and network conditions were used for demonstrations or tests?
5. **Testing evidence:** Which Flutter/backend/API/integration tests were actually run, when, on what devices/environment, and where are the outputs and pass/fail observations? Was any usability feedback collected?
6. **Runtime and demonstration status:** Was the full workflow demonstrated against a live backend and database? Were the collector app, division/team data and accounts used with live or mock records? Are dated screenshots or a demonstration recording available?
7. **Development method and objectives:** Which development method was actually followed, and what final objective wording was approved by the supervisor?
8. **Front matter:** What declaration text/signatories, acknowledgement names, institution/department details, supervisor details and submission date should appear?
9. **Referencing style:** Has the university specified a style? If not, confirm whether to use IEEE as proposed in the master prompt.

The questions above do not authorize assumptions. If an item has no supporting evidence, the report should say so or omit the claim.

## 11. Stage 2 completion check

- Exact lecturer sequence preserved: preliminary items, Chapters 1–5 with required main headings, then References.
- Proposed total: **69 pages**; hard maximum: **75 pages**.
- Current implementation distinguished from historical proposals and future enhancements.
- Every proposed subsection has a purpose, project evidence, missing-evidence note, visual/table recommendation, external-source category and page allocation.
- No report chapter text has been drafted.
