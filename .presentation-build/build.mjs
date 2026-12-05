import fs from 'node:fs/promises';
import path from 'node:path';
import { pathToFileURL } from 'node:url';
import { Presentation, PresentationFile } from '@oai/artifact-tool';
const W='D:/CleanKampala';
const B=W+'/.presentation-build';
const OUT=W+'/report-output/CleanKampala_Final_Project_Presentation.pptx';
const A='C:/Users/user/AppData/Local/Temp/CleanKampala_presentation_assets/';
const skill='C:/Users/user/.codex/plugins/cache/openai-primary-runtime/presentations/26.1204.10027/skills/presentations';
const {finalizePresentation, makeSpeakerNotesParagraphs, resolvePresentationFont}=await import(pathToFileURL(skill+'/container_tools/artifact_tool_utils.mjs').href);
const font=resolvePresentationFont();
const C={bg:'#F4F6F1',ink:'#19352A',green:'#24724E',mint:'#DCEFE2',leaf:'#A7D9B2',white:'#FFFFFF',muted:'#5F6F65',line:'#CED9D0',red:'#C00000',amber:'#C98B18',dark:'#10291F',soft:'#E9EEE9'};
const p=Presentation.create({slideSize:{width:1280,height:720}});
function box(s,x,y,w,h,fill,stroke='none',radius='roundRect',name='Card'){
 return s.shapes.add({name,geometry:radius,position:{left:x,top:y,width:w,height:h},fill,line:{style:'solid',fill:stroke,width:stroke==='none'?0:1}})
}
function tx(s,text,x,y,w,h,{size=18,color=C.ink,bold=false,align='left',valign='middle',name='Text',fontFace=font,italic=false}={}){
 const z=s.shapes.add({name,geometry:'textbox',position:{left:x,top:y,width:w,height:h},fill:'none',line:{style:'solid',fill:'none',width:0}}); z.text=text; z.text.style={fontSize:`${size}pt`,typeface:fontFace,color,bold,italic,alignment:align,verticalAlignment:valign,wrap:true,insets:{left:2,right:2,top:2,bottom:2}}; return z;
}
function line(s,x,y,w,h,color=C.line){return box(s,x,y,w,h,color,'none','rect','Rule')}
function base(title,sub,source,n){
 const s=p.slides.add(); s.background.fill=C.bg;
 box(s,0,0,14,720,C.green,'none','rect','Brand strip');
 tx(s,title,54,30,1168,46,{size:27,bold:true,name:'Title'});
 if(sub) tx(s,sub,56,78,1160,30,{size:13,color:C.muted,name:'Subtitle'});
 line(s,56,654,1168,1,C.line);
 if(source) tx(s,source,58,656,990,31,{size:9,color:C.muted,valign:'top',name:'Source footnote'});
 tx(s,String(n).padStart(2,'0'),1160,657,60,28,{size:11,color:C.green,bold:true,align:'right',name:'Slide number'});
 return s;
}
function notes(s,cues,sources){s.speakerNotes.text=makeSpeakerNotesParagraphs({cues,sources});}
function issue(s,text){tx(s,text,58,630,1100,20,{size:9,color:C.red,name:'Unresolved data issue bracket'});}
function pill(s,label,x,y,w,color=C.mint){box(s,x,y,w,27,color);tx(s,label,x+8,y+1,w-16,24,{size:10,color:C.green,bold:true,align:'center'});}
function addImg(s,file,x,y,w,h,alt){s.images.add({path:A+file,alt,fit:'contain',position:{left:x,top:y,width:w,height:h},geometry:'roundRect',borderRadius:12});}
function card(s,x,y,w,h,title,body,{accent=C.green,bg=C.white,titleSize=17,bodySize=13}={}){box(s,x,y,w,h,bg,C.line);box(s,x,y,7,h,accent,'none','rect');tx(s,title,x+20,y+14,w-40,30,{size:titleSize,bold:true});tx(s,body,x+20,y+49,w-38,h-58,{size:bodySize,color:C.muted,valign:'top'});}
// 1 cover
{
 const s=p.slides.add(); s.background.fill=C.dark;
 addImg(s,'page46_2_Image376.jpg',690,0,590,720,'Waste heap example image from the CleanKampala project report');
 box(s,0,0,760,720,C.dark,'none','rect');
 // dark overlay panel over image edge for cohesive text region
 box(s,628,0,110,720,C.dark,'none','rect');
 pill(s,'FINAL YEAR PROJECT DEFENCE',64,50,220,C.mint);
 tx(s,'SMART URBAN WASTE\nDETECTION AND COLLECTION\nMANAGEMENT SYSTEM',64,120,650,178,{size:31,color:C.white,bold:true,valign:'top',name:'Presentation title'});
 tx(s,'CleanKampala',64,316,560,52,{size:28,color:C.leaf,bold:true});
 line(s,64,390,520,2,C.leaf);
 tx(s,'Presented by  Luwedde Esther Chelsea  |  011240319',64,414,610,32,{size:15,color:C.white,bold:true});
 tx(s,'Supervisor  Umesh Kumar',64,455,610,30,{size:15,color:C.white});
 tx(s,'Faculty of Information & Communication Technology\nBSc Artificial Intelligence and Machine Learning\nISBAT University · Kampala, Uganda',64,516,560,90,{size:13,color:'#D2E2D6',valign:'top'});
 tx(s,'Project image from report · sample visual',810,665,420,22,{size:9,color:C.white,align:'right'});
 notes(s,['Open by introducing CleanKampala as a prototype that links citizen waste reporting with AI-assisted screening and collection-team handling.','The photograph is illustrative project material; it does not establish a specific location or city-wide condition.'],['CleanKampala_Project_Report.pdf, title page and dataset image section.']);
}
// 2 Contents
{
 const s=base('Presentation roadmap','Fourteen slides · five methodology slides · within the 15-slide lecturer limit','Structure follows the lecturer presentation guideline and the project report.',2);
 const rows=[['01–03','Introduction and abstract'],['04–05','Problem statement and objectives'],['06–10','Methodology: workflow, architecture, dataset/model, apps, backend'],['11–12','Result analysis and discussion'],['13–14','Conclusion, future enhancement and questions']];
 rows.forEach((r,i)=>{let y=145+i*88;box(s,80,y,1115,68,i===2?C.mint:C.white,C.line);tx(s,r[0],103,y+15,150,36,{size:22,bold:true,color:C.green});tx(s,r[1],270,y+17,870,32,{size:18,bold:i===2});});
 notes(s,['Briefly preview the sequence. The five consecutive methodology slides meet the lecturer’s request for four to five slides on methodology.','Move from the project context to implementation evidence, then close with bounded conclusions and future work.'],['Lecturer presentation guideline image; CleanKampala_Project_Report.pdf.']);
}
//3 Intro
{
 const s=base('Introduction and project abstract','An integrated prototype for reporting, screening and managing reported waste heaps','Source: CleanKampala_Project_Report.pdf, Abstract and system overview.',3);
 tx(s,'CleanKampala combines two mobile workflows with a shared backend.',78,136,1080,44,{size:21,bold:true});
 card(s,78,206,330,230,'Citizen reporting','Capture a waste-heap photo and location; save reports locally when connectivity is unavailable.',{accent:C.green});
 card(s,475,206,330,230,'AI-assisted screening','A YOLO11 Nano model identifies one class: waste_heap. Backend processing estimates image coverage.',{accent:C.amber});
 card(s,872,206,330,230,'Collection handling','A separate team app supports report review, task handling and status updates.',{accent:'#5689B0'});
 tx(s,'Mobile apps  →  API backend  →  AI + geospatial records  →  team workflow',108,492,1055,56,{size:19,bold:true,color:C.green,align:'center'});
 notes(s,['Use the abstract summary: CleanKampala is a prototype, not a city-wide deployed service.','The AI detects one waste-heap class. Coverage is image area, not estimated volume or mass.','Transition to the specific service problem this integration is intended to address.'],['CleanKampala_Project_Report.pdf, Abstract; Chapter 1; Chapter 3.','Stage-3-Final-Evidence-Report.md, implementation scope.']);
}
//4 Problem
{
 const s=base('Problem statement','A citizen report becomes useful only when it can move through an actionable service workflow.','Source: CleanKampala_Project_Report.pdf, Chapter 1 problem statement and literature discussion.',4);
 addImg(s,'page46_2_Image376.jpg',75,150,400,370,'Example waste-heap image included in the project dataset discussion');
 tx(s,'Illustrative image from the project report; not a verified city-wide survey.',80,526,390,25,{size:9,color:C.muted});
 card(s,525,150,665,112,'Scattered visual reports','Photo and location details may arrive without consistent screening or triage.',{accent:C.amber,titleSize:16,bodySize:12});
 card(s,525,286,665,112,'Operational handoff','A report needs validation, prioritisation and a clear collection-team status workflow.',{accent:C.green,titleSize:16,bodySize:12});
 card(s,525,422,665,112,'Evidence gap','The prototype demonstrates a linked workflow; large-scale field impact remains unevaluated.',{accent:'#5689B0',titleSize:16,bodySize:12});
 notes(s,['Frame the research problem as a workflow gap: reporting alone does not ensure that a report is screened, prioritised and acted on.','Keep the claim bounded to the reviewed literature and the project scope; no Kampala-wide service baseline or impact measurement is presented here.'],['CleanKampala_Project_Report.pdf, Chapter 1 and Chapter 2.','Buntaine et al. study discussed in CleanKampala_Project_Report.pdf, Chapter 2.']);
}
//5 Objectives
{
 const s=base('Project objectives','The report defines six implementation and evaluation objectives.','Summarised from CleanKampala_Project_Report.pdf, Chapter 1, Objectives.',5);
 const items=[['01','Citizen reporting','Photo, location, report context and offline save/sync.'],['02','Backend & records','FastAPI services with report, photo and spatial data handling.'],['03','Waste detection','Integrate YOLO11n for the single waste_heap class.'],['04','Priority scoring','Apply rule-based severity using image coverage, access blockage and age.'],['05','Team workflow','Provide collection teams a report queue, review and status updates.'],['06','Evaluation','Assess model test results and exercise app/backend workflows; state limitations.']];
 items.forEach((a,i)=>{const col=i%2,row=Math.floor(i/2),x=78+col*570,y=145+row*150;box(s,x,y,535,126,C.white,C.line);tx(s,a[0],x+18,y+17,56,38,{size:24,color:C.green,bold:true});tx(s,a[1],x+83,y+16,415,30,{size:17,bold:true});tx(s,a[2],x+83,y+53,416,57,{size:12,color:C.muted,valign:'top'});});
 notes(s,['These are concise paraphrases of the six objectives stated in the final project report.','Do not imply that this presentation adds supervisor-approved wording beyond the report.'],['CleanKampala_Project_Report.pdf, Chapter 1, Objectives (printed pp. 4–5).']);
}
//6 Workflow
{
 const s=base('Methodology 1 · End-to-end workflow','From citizen capture to collection-team handling, through the API backend.','Source: CleanKampala_Project_Report.pdf, system workflow and implementation chapters.',6);
 const steps=[['1','Capture','Photo + location'],['2','Submit','Citizen app → API'],['3','Analyse','YOLO11n + priority'],['4','Review','Team queue + verify'],['5','Update','Collection status']];
 steps.forEach((a,i)=>{let x=70+i*238;box(s,x,210,205,130,i===2?C.mint:C.white,C.line);pill(s,a[0],x+18,226,35);tx(s,a[1],x+18,267,170,31,{size:18,bold:true});tx(s,a[2],x+18,303,175,27,{size:11,color:C.muted});if(i<4)tx(s,'→',x+207,252,31,40,{size:25,color:C.green,bold:true,align:'center'});});
 card(s,150,410,430,118,'Offline path','Citizen report is saved locally and synchronised when connectivity returns.',{accent:'#5689B0',titleSize:16,bodySize:12});
 card(s,700,410,430,118,'Human review','Team users can review and update report handling states.',{accent:C.green,titleSize:16,bodySize:12});
 notes(s,['Walk through the sequence. The Citizen App captures the report; API services coordinate processing and persistence; the Local Collection Team works from its own app.','Offline local storage is in the citizen workflow. Do not imply both apps operate fully offline.'],['CleanKampala_Project_Report.pdf, Chapter 3 workflow and implementation.','Stage-3-Final-Evidence-Report.md, verified app/backend behavior.']);
}
//7 Architecture
{
 const s=base('Methodology 2 · System architecture','Two Flutter applications communicate with a shared FastAPI backend.','Source: CleanKampala_Project_Report.pdf, architecture section; Stage-3 evidence audit.',7);
 card(s,70,160,255,155,'Citizen App · Flutter','Report capture\nLocal SQLite queue\nMap and location context',{accent:C.green,titleSize:15,bodySize:12});
 card(s,70,390,255,155,'Collection Team · Flutter','Report queue\nReview and task status\nMap view',{accent:'#5689B0',titleSize:15,bodySize:12});
 card(s,475,252,300,190,'FastAPI backend','REST endpoints\nValidation and processing\nPriority calculation\nImage storage',{accent:C.amber,titleSize:18,bodySize:13});
 card(s,920,142,280,130,'YOLO11n inference','One class: waste_heap\nCPU backend inference',{accent:C.green,titleSize:16,bodySize:12});
 card(s,920,315,280,120,'PostgreSQL + PostGIS','Reports and spatial records\nSRID 4326 coordinates',{accent:'#5689B0',titleSize:15,bodySize:12});
 card(s,920,480,280,95,'Image files','Uploaded report photos',{accent:C.amber,titleSize:15,bodySize:12});
 tx(s,'API',345,280,104,32,{size:16,color:C.green,bold:true,align:'center'});tx(s,'API',345,454,104,32,{size:16,color:C.green,bold:true,align:'center'});
 tx(s,'→',412,282,48,36,{size:23,color:C.green,bold:true,align:'center'});tx(s,'→',412,455,48,36,{size:23,color:C.green,bold:true,align:'center'});
 tx(s,'→',790,192,110,36,{size:23,color:C.green,bold:true,align:'center'});tx(s,'↔',790,348,110,36,{size:23,color:C.green,bold:true,align:'center'});tx(s,'↔',790,505,110,36,{size:23,color:C.green,bold:true,align:'center'});
 notes(s,['Explain that the apps do not communicate directly; both use the API backend.','Backend persistence uses PostgreSQL/PostGIS and image files; AI inference runs on the backend using CPU.','This is a simplified editable architecture diagram based on the documented implementation.'],['CleanKampala_Project_Report.pdf, Chapter 3 architecture and database sections.','Stage-3-Final-Evidence-Report.md, code and configuration audit.']);
}
//8 Dataset/model
{
 const s=base('Methodology 3 · Dataset and model','One-class YOLO11n detector; reported prepared split shown with an unresolved count discrepancy.','Source: CleanKampala_Project_Report.pdf, dataset and model sections; Stage-3 evidence audit.',8);
 card(s,75,145,345,210,'Raw image inventory','144 files reviewed in the project source inventory:\n64 large heaps · 30 small heaps · 50 negatives.',{accent:C.green,titleSize:16,bodySize:13});
 card(s,466,145,345,210,'Prepared Roboflow split','Final report states 144 total:\n99 train · 30 validation · 15 test.\nVersion: CleanKampala_V1_Baseline.',{accent:'#5689B0',titleSize:16,bodySize:13});
 card(s,858,145,345,210,'Model configuration','YOLO11n · class: waste_heap\nInput: 640 × 640\nCPU backend inference.',{accent:C.amber,titleSize:16,bodySize:13});
 issue(s,'DATASET SPLIT TO CONFIRM: prompt states 142 (99/28/15); final report states 144 (99/30/15).');
 tx(s,'Training configuration is reported; dataset YAML, labels and run artifacts were not independently present in the audited source tree.',83,426,1118,58,{size:13,color:C.muted,valign:'top'});
 notes(s,['Distinguish the raw folder inventory from the final report’s prepared Roboflow split.','The user supplied an additional prompt claim of 142 images with 99/28/15; the final report states 144 with 99/30/15. Do not silently reconcile these values. Ask the presenter to confirm the exact Roboflow export before the defence.','The earlier evidence audit did not locate the dataset YAML, annotations or training-run artifacts in the source tree, so the report’s split/configuration remains report-reported.'],['CleanKampala_Project_Report.pdf, Chapter 3 dataset and model sections.','Stage-3-Final-Evidence-Report.md, dataset/model evidence audit.','User-provided presentation brief, dataset metric statement.']);
}
//9 Apps
{
 const s=base('Methodology 4 · Mobile applications','Citizen reporting and local collection-team handling use separate app experiences.','Screens reproduced from CleanKampala_Project_Report.pdf, printed pp. 26 and 32.',9);
 tx(s,'CITIZEN APP',88,130,500,30,{size:15,bold:true,color:C.green});tx(s,'LOCAL COLLECTION TEAM',670,130,500,30,{size:15,bold:true,color:C.green});
 addImg(s,'page38_1_Image359.jpg',85,175,210,330,'Citizen app home screen reproduced from project report');addImg(s,'page38_4_Image362.jpg',325,175,210,330,'Citizen app report submitted confirmation screen');
 addImg(s,'page44_2_Image370.jpg',668,175,210,330,'Collection team app map screen reproduced from project report');addImg(s,'page44_3_Image371.jpg',908,175,210,330,'Collection team task list screen reproduced from project report');
 tx(s,'Capture photo · location · context · offline sync',90,531,450,40,{size:12,color:C.muted,align:'center'});tx(s,'Review reports · map · task/status handling',675,531,445,40,{size:12,color:C.muted,align:'center'});
 notes(s,['These are genuine UI screenshots embedded in the final project report, not newly fabricated screens.','Point out the citizen capture/confirmation flow and separate team map/task interface.','Do not treat visible sample counts or records as live deployment statistics.'],['CleanKampala_Project_Report.pdf, printed p. 26 (Citizen app), p. 32 (team app).']);
}
//10 backend/data/priority
{
 const s=base('Methodology 5 · Backend, database and priority','The backend validates reports, runs analysis and stores records for the team workflow.','Source: CleanKampala_Project_Report.pdf, backend/database sections; Stage-3 code audit.',10);
 card(s,75,145,340,175,'API & image handling','FastAPI endpoints receive reports, validate inputs and handle uploaded images.',{accent:C.green,titleSize:16,bodySize:12});
 card(s,470,145,340,175,'Geospatial database','PostgreSQL/PostGIS stores reports and coordinates; map services support app views.',{accent:'#5689B0',titleSize:16,bodySize:12});
 card(s,865,145,340,175,'Rule-based priority','Coverage, access blockage and report age contribute to priority; this is not an ML classifier.',{accent:C.amber,titleSize:16,bodySize:12});
 tx(s,'Documented score components',90,360,500,30,{size:16,bold:true});
 pill(s,'IMAGE COVERAGE',90,405,180);tx(s,'+',285,403,30,30,{size:19,bold:true,color:C.green,align:'center'});pill(s,'ACCESS BLOCKAGE',325,405,190);tx(s,'+',530,403,30,30,{size:19,bold:true,color:C.green,align:'center'});pill(s,'AGE BONUS',565,405,140);
 issue(s,'PRIORITY REFRESH TO CONFIRM: report describes recalculation at verification; audited verifier route did not call recalculation.');
 notes(s,['Image coverage is the area of predicted boxes relative to the image, not physical waste volume or mass.','The final report describes an age bonus on successful AI processing or human verification. The Stage-3 code audit found the verifier route did not invoke recalculation. This discrepancy is explicitly bracketed; confirm expected behavior against the active implementation.','Avoid presenting a detailed score formula unless the exact thresholds are rechecked in code.'],['CleanKampala_Project_Report.pdf, backend and priority sections.','Stage-3-Final-Evidence-Report.md, route-level implementation audit.']);
}
//11 AI results
{
 const s=base('Result analysis · YOLO11n test-set results','Final report’s reported Roboflow test-set scores · 15 test images.','Source: CleanKampala_Project_Report.pdf, Abstract and model evaluation section.',11);
 const metrics=[['100%','Precision'],['90.0%','Recall'],['90.1%','mAP@50'],['94.7%','F1 score']];
 metrics.forEach((m,i)=>{let x=70+i*300;box(s,x,190,260,170,C.white,C.line);box(s,x,190,260,9,i===0?C.green:(i===1?C.amber:C.green),'none','rect');tx(s,m[0],x+15,230,230,64,{size:32,bold:true,color:C.green,align:'center'});tx(s,m[1],x+15,300,230,35,{size:17,bold:true,align:'center'});});
 box(s,130,425,1020,95,C.mint,'none');tx(s,'Small held-out test set (n = 15) · report-reported metric values',160,445,960,48,{size:18,color:C.ink,bold:true,align:'center'});
 tx(s,'These are test-set results in the final report; they are distinct from checkpoint validation metrics in the Stage 3 audit.',120,551,1040,36,{size:12,color:C.muted,align:'center'});
 notes(s,['Report exactly the test-set values: precision 100%, recall 90.0%, mAP@50 90.1%, F1 94.7%, evaluated on 15 test images.','Do not blend these with different checkpoint validation values noted in the Stage 3 audit; they refer to a separate evaluation context.','Emphasise the small sample size and the absence of large-scale field evaluation.'],['CleanKampala_Project_Report.pdf, Abstract and model evaluation section.','Stage-3-Final-Evidence-Report.md, checkpoint validation evidence (context only; not shown as test results).']);
}
//12 system results
{
 const s=base('Result analysis · Integrated system demonstration','The report documents an example detection screen and a connected report-handling workflow.','Source: CleanKampala_Project_Report.pdf, printed pp. 54 and 57–60; Stage-3 audit.',12);
 addImg(s,'page66_1_Image411.jpg',78,145,550,390,'Example app detection output screenshot reproduced from project report');
 tx(s,'Example detection screen: 1 waste heap detected · 91.7% confidence · 41.5% image coverage.',86,545,535,35,{size:11,color:C.muted,align:'center'});
 card(s,690,155,500,120,'Integrated components','Citizen app, API/backend, AI analysis, database and team app.',{accent:C.green,titleSize:16,bodySize:13});
 card(s,690,305,500,120,'Workflow outcome','Final report states that integrated workflow and application tests were exercised.',{accent:'#5689B0',titleSize:16,bodySize:13});
 tx(s,'Execution logs and aggregate pass/fail totals were not retained in the reviewed evidence.',705,470,470,68,{size:12,color:C.red,bold:true,valign:'top'});
 notes(s,['Treat 91.7% and 41.5% as values visible in this single example screen, not model-level summary metrics.','The final report states that application and integrated workflow tests were exercised; the reviewed artifacts did not contain execution logs or aggregate pass/fail totals. Present this as report-reported demonstration evidence with that limitation.'],['CleanKampala_Project_Report.pdf, printed p. 54 (example output), pp. 57–60 (testing).','Stage-3-Final-Evidence-Report.md, evidence limitations.']);
}
//13 conclusion/future
{
 const s=base('Conclusion and future enhancement','The prototype links report capture, AI-assisted screening and team handling in one workflow.','Source: CleanKampala_Project_Report.pdf, Conclusion and Future Work.',13);
 card(s,76,145,505,185,'Conclusion','Implemented as a two-app, API-backed prototype. The model handles one waste_heap class; priority remains rule-based. Field impact and broader operating performance are not established.',{accent:C.green,titleSize:18,bodySize:13});
 tx(s,'FUTURE ENHANCEMENTS',655,145,520,32,{size:16,bold:true,color:C.green});
 const fut=['ESP32 smart-bin integration','Route optimisation','Additional waste classes','Automated division assignment','GIS/admin dashboard','Field evaluation'];
 fut.forEach((t,i)=>{const x=650+(i%2)*270,y=198+Math.floor(i/2)*100;box(s,x,y,245,68,C.white,C.line);tx(s,t,x+14,y+13,215,42,{size:13,bold:true,align:'center'});});
 tx(s,'These are proposed extensions, not features of the current implementation.',655,520,520,36,{size:11,color:C.muted,italic:true,align:'center'});
 notes(s,['Summarise only the prototype’s documented scope. No evidence supports a city-wide impact claim.','The six items are future work stated in the final report; none should be described as currently implemented.'],['CleanKampala_Project_Report.pdf, Conclusion and Future Work.']);
}
//14 Q&A
{
 const s=p.slides.add();s.background.fill=C.dark;box(s,0,0,14,720,C.green,'none','rect');
 pill(s,'CLEAN KAMPALA',70,62,160,C.mint);
 tx(s,'Thank you',74,210,720,92,{size:52,color:C.white,bold:true});
 tx(s,'Questions & discussion',78,315,700,58,{size:27,color:C.leaf,bold:true});
 line(s,78,410,505,2,C.leaf);
 tx(s,'Luwedde Esther Chelsea  ·  011240319',78,445,700,36,{size:17,color:C.white});
 tx(s,'Supervisor: Umesh Kumar',78,490,700,34,{size:15,color:'#D2E2D6'});
 tx(s,'ISBAT University · Kampala, Uganda',78,555,700,31,{size:14,color:'#D2E2D6'});
 notes(s,['Invite questions. If asked about the dataset split, explain that the report and presentation prompt give different counts and ask the team to confirm the Roboflow export.','If asked about priority refresh at verification, state that the report and audited route behavior differ and that this remains to be confirmed.'],['CleanKampala_Project_Report.pdf, title page and project evidence.']);
}
if(p.slides.items.length!==14) throw new Error(`Expected 14 slides, got ${p.slides.items.length}`);
await fs.mkdir(B,{recursive:true});
for(let i=0;i<p.slides.items.length;i++){
 const blob=await p.export({slide:p.slides.items[i],format:'png',scale:1});
 await fs.writeFile(`${B}/slide-${String(i+1).padStart(2,'0')}.png`,new Uint8Array(await blob.arrayBuffer()));
}
const candidate=B+'/candidate.pptx'; await (await PresentationFile.exportPptx(p)).save(candidate);
const requirements={requestedSlideCount:14,maxTotalSlideCount:15,requiredNativeTableOwnerSlides:[],requiredNativeChartOwnerSlides:[],layoutArgs:['--cover-role','cover','--expected-slide-count','14','--expected-aspect','16:9','--require-data-issue-slide','8','--require-data-issue-slide','10']};
const final=await finalizePresentation({ ...requirements, workspaceDir:W,candidatePath:candidate,finalPath:OUT,pythonExecutable:'C:/Users/user/.cache/codex-runtimes/codex-primary-runtime/dependencies/python/python.exe',integrityValidatorPath:skill+'/container_tools/inspect_presentation_package_integrity.py',layoutValidatorPath:skill+'/container_tools/inspect_presentation_layout_geometry.py',layoutArgs:['--expected-slide-size-emu','12192000,6858000','--validate-bullet-geometry',...requirements.layoutArgs],requiredNativeTableOwnerSlides:[],fontPolicy:{basis:'design',families:[font]},verifyArtifactToolImport:true,receiptPath:B+'/validation.json'});
console.log(JSON.stringify({slides:p.slides.items.length,font,final,output:OUT,renderDir:B},null,2));
