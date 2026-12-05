# CHAPTER 1: INTRODUCTION

## 1.0 Introduction

Solid-waste management in a growing city depends on more than removing waste from households and public spaces. It also depends on whether waste that has accumulated in an accessible location can be noticed, described, located, prioritized and passed to an organization or team able to respond. When information about a waste heap is incomplete or difficult to act on, collection effort may not be directed to the reported location in a timely or consistent way. This project addresses that information and coordination problem through CleanKampala, a smartphone-based prototype for reporting waste heaps and supporting their handling by a Local Collection Team.

Kampala’s waste-management context makes this problem relevant. Uganda’s National Environment Management Authority (NEMA), reporting figures attributed to the Kampala Capital City Authority (KCCA), states that the city generates an estimated 2,000–2,500 tonnes of waste per day and that approximately 1,300–1,500 tonnes are collected and disposed of daily. NEMA describes the remainder as uncollected or improperly disposed. The report also cautions that there are no weighbridges at the landfill and that collected tonnage is estimated from incoming vehicles, so these figures should be understood as estimates rather than direct weighing of all waste flows [1]. In July 2026, the Government of Uganda announced monthly National Cleaning Days, with activities on the last Saturday of each month. The initiative highlights public participation in sanitation; it does not by itself establish that CleanKampala is affiliated with, adopted by or connected to KCCA or the national programme [2].

Citizen reporting is not a new idea in Kampala. Buntaine, Hunnicutt and Komakech studied an SMS-based citizen-reporting programme in 100 Kampala neighbourhoods. The experiment collected more than 23,000 reports over nine months, but did not reduce informal waste accumulation. The authors discuss the difficulty of turning citizen-generated information into data that is consistent with the information needs and decision processes of service managers [3]. This evidence cautions against treating the availability of a reporting channel as sufficient to improve collection. A reporting system must also make reports usable for subsequent review and operational action.

CleanKampala is a prototype intended to support that handoff. A citizen can prepare a report containing a photograph, location and supporting details in the mobile application. The application can retain a report locally while it awaits synchronization. The backend receives and stores report data, invokes a one-class YOLO11n detector configured for the `waste_heap` class, and records analysis information. A separate rule-based process derives a severity or priority using image-space detection coverage, reported access blockage and report age. The Local Collection Team application provides a mobile workflow for viewing and handling available reports, including task-state actions. These statements describe the reviewed source implementation; the Stage 3 evidence report separately records that the student confirmed an end-to-end demonstration, while noting that demonstration logs and output records were not available for independent review. The prototype therefore demonstrates a technical design and workflow, not a measured improvement in Kampala’s collection service.

The system’s intended contribution is to connect a citizen’s located visual report with a structured team task. It does not determine the physical volume of a heap from an image, identify different waste materials, dispatch a government crew or calculate an optimized collection route. The distinction matters because the original synopsis discussed technologies and features that are not the current implementation. The present report describes the system evidenced in the Stage 1 audit and Stage 3 technical verification.

**Table 1.1. Problem context and CleanKampala’s prototype response**

| Problem or context | CleanKampala response | Evidence boundary |
|---|---|---|
| City-level waste generation and collection are substantial operational concerns. | Provides a channel for recording a specific waste-heap report with location and image. | NEMA figures are estimates reported from KCCA information; the prototype has not been shown to change city-wide collection outcomes [1]. |
| A citizen report must contain information that can be reviewed and acted upon. | Stores report details through the backend and exposes eligible reports to a Local Collection Team workflow. | Source code supports this flow; the student-reported demonstration has no attached independent run record. |
| Teams may need a way to distinguish reports for review. | Uses one-class waste-heap detection and explicit rule-based priority inputs. | This is a prototype heuristic, not a validated measure of physical heap size or service urgency. |

*[Figure 1.1 about here: high-level context diagram of the current Citizen App, FastAPI backend, YOLO11n inference, PostgreSQL/PostGIS data store and Local Collection Team app. Show only source-verified components; do not imply KCCA integration.]*

## 1.1 Objective

The synopsis and the reviewed project documents do not contain a formal, numbered list of supervisor-approved objectives. The statements below are therefore proposed wording reconstructed from the implemented prototype and require confirmation before they are treated as the approved objectives of the project.

**Proposed overall objective [TO CONFIRM]:** To design and implement a smartphone-based prototype that enables citizens to submit photograph- and location-supported reports of waste heaps, applies one-class YOLO11n detection and rule-based prioritization to submitted reports, and supports Local Collection Teams in reviewing and updating collection tasks.

**Proposed specific objectives [TO CONFIRM]:**

1. To develop a Citizen App workflow for preparing waste-heap reports with photographs, location and supporting information, including local saving and later synchronization.
2. To integrate a YOLO11n object-detection model configured to identify the `waste_heap` class in submitted images.
3. To implement an explainable, rule-based report severity or priority process using the available image-coverage, access-blockage and report-age inputs.
4. To develop the backend and Local Collection Team workflow for storing, retrieving and updating report or task records.
5. To integrate the components into a working prototype and document functional verification, while distinguishing source-level evidence, the student-reported demonstration and any independently available test results.

These proposed statements do not claim material classification, route optimization, smart-bin monitoring or government-system integration. The exact wording, number and approval status of objectives must be confirmed with the supervisor. Table 1.2 maps the proposed objectives to source-level evidence; it is not an approved assessment of objective achievement.

**Table 1.2. Proposed objective-to-implementation mapping (approval required)**

| Proposed objective | Current implementation evidence | Qualification |
|---|---|---|
| Citizen reporting workflow | Citizen capture, review and synchronization code; backend report submission endpoint. | Source-level behavior is verified; the full demonstration is student-confirmed. |
| Waste-heap detection | Configured YOLO11n checkpoint with one `waste_heap` class and backend inference code. | Dataset linkage and independent test performance remain unresolved. |
| Rule-based prioritization | Backend code uses image-space coverage, access blockage and report age. | Threshold calibration and operational validity have not been established. |
| Team task workflow | Local Collection Team application and backend routes for report retrieval and task-state actions. | No KCCA integration or operational deployment is evidenced. |
| Integrated prototype verification | Test source exists; the student confirmed tests and an end-to-end demonstration were run. | Test output, exact counts and demonstration records were not available in the Stage 3 evidence review. |

## 1.2 Scope

The project scope is the design and implementation of a mobile and backend prototype for citizen-submitted waste-heap reports and Local Collection Team task handling. The project is framed around Kampala in its title and synopsis. However, the reviewed evidence does not establish a completed deployment across Kampala, a defined field-trial area, adoption by a public authority or coverage representative of the city. Geographic deployment and evaluation boundaries therefore remain [TO CONFIRM].

The Citizen App supports preparing a report using a photograph, location information and supporting details. The application includes local storage and a synchronization flow, allowing a report to be retained on the device before upload. Location capture can use the app’s available location and map interactions; the report should not assume that every submission has a verified GPS fix. The backend is implemented with FastAPI and PostgreSQL/PostGIS. It receives report information, stores associated records and image data, and schedules AI analysis. The AI component uses a YOLO11n model with a single `waste_heap` class. The priority process is rule-based and uses the detected image-space coverage together with access-blockage and report-age inputs. It does not infer physical heap dimensions, mass or volume.

The Local Collection Team side is a mobile application connected in source to backend task and report routes. Its workflow supports viewing available reports and actions such as claiming, verifying or rejecting, starting and completing collection work, with collection evidence and history represented in the application/backend design. The reviewed source establishes implemented code paths. The Stage 3 report records the student’s confirmation that an end-to-end workflow was demonstrated, but the exact runtime environment, data path and supporting records were not independently available. Accordingly, this chapter describes the prototype capability without presenting it as a live municipal service.

The scope excludes a separate web administration or GIS dashboard, integration with KCCA or another government platform, smart-bin or IoT sensing, automated route or travel-time optimization, and classification of waste into material categories such as plastic, organic, mixed or construction waste. Those items appear in earlier planning material or possible future work, but they are not verified as current implemented features. The prototype’s priority score is also not a substitute for a human collection decision or a validated operational policy. Model training provenance, the exact dataset split and independent test-set performance remain limitations to be addressed in later chapters where relevant.

**Table 1.3. Scope boundaries**

| Area | Included in the reviewed prototype | Boundary or exclusion |
|---|---|---|
| Citizen reporting | Mobile report preparation with image, location/supporting information, local save and synchronization. | City-wide coverage, sustained service operation and verified GPS accuracy are not established. |
| Backend and data | FastAPI services with PostgreSQL/PostGIS and report/task data flows. | No verified government platform or KCCA integration. |
| AI | YOLO11n one-class detection of `waste_heap`. | No multi-material classification, physical-volume measurement or independently established test performance. |
| Prioritization | Rule-based score informed by image-space coverage, access blockage and report age. | No validated policy calibration or automated dispatch decision. |
| Collection workflow | Mobile Local Collection Team report/task viewing and task-state actions. | No separate web admin dashboard or route optimization. |
| Hardware | Smartphone as the citizen/team interface. | No custom smart bins, ESP32, ultrasonic sensors or other IoT monitoring. |

*[Figure 1.2 about here: scope-boundary diagram showing the two mobile user roles, backend, database and one-class inference inside the prototype boundary, with excluded external integrations and hardware outside it.]*

## 1.3 Research Gap (Problem Statement)

NEMA’s account of Kampala’s waste flows indicates that the estimated quantity collected and disposed of is lower than the estimated quantity generated, while also noting limitations in how landfill tonnage is measured [1]. This establishes a broad collection and disposal challenge, but does not by itself explain the status of an individual waste heap, how quickly a particular report is addressed or what operational information a collection team needs. These local service-level questions require evidence beyond aggregate city estimates.

Prior research also shows that citizen reporting has been tested in Kampala. Buntaine, Hunnicutt and Komakech’s field experiment gathered a large volume of SMS reports, but did not reduce informal waste accumulation; their analysis highlights the importance of aligning citizen-generated information with management needs and decision processes [3]. Therefore, the research gap should not be stated as the complete absence of citizen reporting. A more precise problem for this project is the design challenge of connecting a specific, image- and location-supported report to a reviewable collection-team workflow, while making the system’s automated screening and priority inputs explicit.

CleanKampala addresses that design challenge in a limited prototype by combining citizen image/location reporting, one-class waste-heap detection, a rule-based priority process and Local Collection Team task handling. This is the project’s technical response to the identified problem. The project has not established through a controlled field evaluation that the prototype reduces accumulated waste, shortens collection times, improves data quality or increases service efficiency. Those outcomes must not be inferred from the existence of software features or from the student-reported demonstration. The detailed comparison with related work and the theoretical basis for the design belong in Chapter 2; this section states the bounded problem that motivates the present implementation.

**Table 1.4. Evidence-backed problem and bounded project response**

| Evidence or established context | Remaining problem/design need | CleanKampala response | What remains unproven |
|---|---|---|---|
| NEMA reports estimated daily waste generation and collection figures for Kampala, with a stated measurement limitation [1]. | Aggregate estimates do not provide a structured record for each reported heap and its handling state. | Citizen reports include image/location information and are represented in backend records. | Whether reports improve coverage, response time or collection outcomes. |
| A Kampala citizen-reporting experiment collected over 23,000 SMS reports but did not reduce informal waste accumulation; the authors discuss information alignment and decision processes [3]. | A reporting channel alone does not ensure reports become operationally useful tasks. | Adds image-based screening, explicit priority inputs and a Local Collection Team workflow. | Whether this workflow produces more consistent information or better decisions in actual service operations. |
| Government announced monthly National Cleaning Days in 2026 [2]. | Community clean-up activity and ongoing waste collection require distinct coordination; this project has no measured post-event service study. | Provides a prototype for reporting and task handling in the project’s intended setting. | Any institutional role, programme adoption or causal relationship with cleaning outcomes. |

**Problem statement:** Kampala faces a substantial solid-waste collection challenge, and prior evidence from the city shows that citizen reporting by itself did not necessarily translate into reduced informal waste accumulation. There is a need to examine how a located visual report can be converted into structured information that a collection team can review and manage. CleanKampala implements a prototype response to this problem by linking citizen reports to one-class waste-heap detection, transparent rule-based prioritization and a Local Collection Team workflow. The effectiveness of this response in operational conditions remains to be evaluated.

---

### Drafting source register (editorial aid; not a report section)

1. National Environment Management Authority (NEMA). *National Status of the Environment Report 2024*, section “State of waste,” Kampala figures attributed in the report to KCCA, FY 2022/23 data and measurement note. https://www.nema.go.ug/en/wp-content/uploads/2025/08/National-Status-of-the-Environment-Report-NSOER-2024.pdf
2. Ministry of Health, Uganda. “Government Launches Monthly National Cleaning Days to Boost Public Health.” 23 July 2026. https://health.go.ug/government-launches-monthly-national-cleaning-days-to-boost-public-health/
3. Buntaine, Mark T., Patrick Hunnicutt, and Polycarp Komakech. “The Challenges of Using Citizen Reporting to Improve Public Services: A Field Experiment on Solid Waste Services in Uganda.” *Journal of Public Administration Research and Theory* 31, no. 1 (2021): 108–127. https://doi.org/10.1093/jopart/muaa026

The provisional numeric citations should be conformed to the department’s required referencing style before final submission. The consolidated References section belongs at the end of the full report, as required by the lecturer.
