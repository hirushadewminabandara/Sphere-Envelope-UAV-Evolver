# KDU IRC Guideline Compliance Checklist (Phase 0)

Every requirement from `research/guideline_summary.md` mapped to the artefact that will satisfy it. Status values: PLANNED (artefact scheduled in Phase 1-3), LIVE (exists now), HUMAN (requires a human action at submission time). This file is the source for the `guideline_compliance_status` field of the Phase 2 gate report and for the Phase 3.10 final row-by-row check.

| # | Requirement | Source | Satisfying artefact | Phase | Status |
|---|:---|:---|:---|:---|:---|
| 1 | A4 page, 20 mm margins, two-column, 4 mm gap | S1 II.A | `research/paper_artefact_plan.md` (layout spec per figure/table); final PDF is human-authored in Word from the template | 3.11 | PLANNED |
| 2 | 13 pt line spacing, justified, no indent | S1 III | Same as #1 | 3.11 | PLANNED |
| 3 | Cambria throughout (full paper) | S1 III.A | Same as #1; discrepancy recorded in guideline_summary section 8 | 3.11 | PLANNED |
| 4 | Title 16 pt / authors 11 pt / affiliation 10 pt italic / email 9 pt | S1 III.B | Paper template use; HUMAN at authoring | 3.11 | HUMAN |
| 5 | Level-1/2/3 heading styles | S1 III.C | Paper template use; HUMAN at authoring | 3.11 | HUMAN |
| 6 | Figure/table captions 9 pt, numbered, placement rules | S1 III.E | Every figure/table in `research/paper_artefact_plan.md` carries a caption draft + placement column | 3.11 | PLANNED |
| 7 | Figures centered, solid fills, adequate resolution, span rules | S1 III.C | `results/stats/figures/` produced at >=300 dpi equivalent, solid-fill palettes only; plan lists column width per figure | 3.4, 3.11 | PLANNED |
| 8 | 6-page limit excluding abstract | S1 II | `research/paper_artefact_plan.md` total estimated page consumption + overrun flags; prioritisation: RQ1 comparison, RQ2 stealth validation, seeding ablation | 3.11 | PLANNED |
| 9 | Abstract <= 250 words, no headings/citations inside | S1, S2 | Abstract drafting is excluded from deliverable scope (no paper prose); the LIMIT is recorded here so the human author can comply | - | HUMAN |
| 10 | Keywords 3-5 | S1, S2 | Same as #9 | - | HUMAN |
| 11 | References: unnumbered, alphabetical, Harvard, 9 pt | S1 REFERENCES | Citation list generated in `archive/CITATION.cff` + the reference list the human composes; format rule recorded in the artefact plan | 3.7 | PLANNED |
| 12 | SI units, value-unit spacing | S1 III.H | All tables/figures in `results/` use SI (dBsm, m, GHz, s) | 3.4 | PLANNED |
| 13 | No page numbers/headers/footers | S1 III.F | HUMAN at authoring | 3.11 | HUMAN |
| 14 | URLs in angle brackets | S1 III.G | Artefact plan notes it for any repo/tool URL cited | 3.11 | PLANNED |
| 15 | Paper structure: Intro / Methodology / Results / Discussion+Conclusion / Acknowledgement / References | S1 II | `research/report.md` mirrors this order so prose can be lifted section-by-section (research artefacts, not paper prose) | 3.9 | PLANNED |
| 16 | Author consent form | S4 | HUMAN: download, sign, submit with camera-ready | - | HUMAN |
| 17 | Correction report at camera-ready | S5 | HUMAN | - | HUMAN |
| 18 | Extended abstract: 4 pages, TNR 11 pt single-spaced (2026 abstract stage) | S2 | Recorded only; abstract stage is a human submission step | - | HUMAN |
| 19 | CMT submission route | S6 timeline, Annexure 10 | HUMAN: account + submission on the 20th IRC CMT when the call opens (not yet published) | - | HUMAN |
| 20 | Track choice (FOE Engineering / FOT Technology) | S6 Annexure 15 | HUMAN at submission; artefacts are track-agnostic | - | HUMAN |
| 21 | Presentation judging: content accuracy and originality, source range and citation | S6 Annex. 14(A).1 | `research/report.md` (exact p-values, effect sizes, n per arm, citations to result files) + `results/stats/summary.csv` | 3.4, 3.9 | PLANNED |
| 22 | Presentation judging: structure and flow | S6 Annex. 14(A).2 | `research/report.md` mirrors the required paper section order | 3.9 | PLANNED |
| 23 | Presentation judging: separation of facts from opinions; critical evaluation | S6 Annex. 14(A).3 | Honesty check + limitations statement in `research/report.md`; every table labelled converged/not-converged | 3.6, 3.9 | PLANNED |
| 24 | Author biography (photo + 50-75 words) | S1 | HUMAN at authoring | - | HUMAN |
| 25 | Review criteria originality / significance / technical soundness / presentation / references (task-named rubric; not found in local sources - see summary section 5) | Task spec | Mapped in Phase 3.10 `research/compliance_final.md` row-by-row: originality = seeding-based EA methodology; significance = disaster-response UAV design speed; technical soundness = statistics + converged validation; presentation = artefact plan; references = CITATION.cff + Harvard list | 3.10 | PLANNED |
| 26 | Double-blind hygiene (task decision; NOT a KDU IRC rule per local sources - see summary section 6) | Task spec | `research/review_copy/` anonymised set + check recorded in `research/compliance_final.md` | 3.12 | PLANNED |
| 27 | Registration and presenting-author rules | S6 Annexure 04(F), 10 | HUMAN at submission | - | HUMAN |
| 28 | Re-verify 2027 rules when the call publishes | summary sections 1, 8, 10 | This file + gate report GUIDELINE-MISSING caveat (not triggered, three caveats carried) | 2 | LIVE (flagged) |

Compliance verdict at Phase 0: **no blocked requirements**; 16 PLANNED, 8 HUMAN, 1 LIVE flag, 3 PARTIAL caveats (review rubric provenance, double-blind provenance, 2027 dates unknown).

## Reconciliation (2026-12-10, C-31)

Local guideline folder verified as `E:\project 1\Research Pepar Guied line` (5 PDFs listed and re-read; the Phase 0 record cited a wrong path but the same files). All binding rules re-confirmed unchanged (see guideline_summary.md section 11). Compliance deltas: none - the draft already complies (Cambria figures, 243-word abstract, 5 keywords, 9 verified Harvard references alphabetical, ~4.5 pp estimate vs the 6-page limit). The KDU full-paper format is signed (not double-blind): the final PDF pass must include author/affiliation placeholders and the author-biography section rather than anonymising. Submission artefact: MS Word .docx from the irc.kdu.ac.lk/2026 template.
