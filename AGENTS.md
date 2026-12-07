# HOSACO HC-630 — Codex repository instructions

## Project identity and non-negotiable scope

This repository develops an independent Windows printer driver and Control Center for the HOSACO HC-630 plotter.

- Work on `hc630-standalone-driver-v1` unless the owner explicitly authorizes another branch.
- Do not commit project work to `main`, merge branches, publish a release, or change repository settings without explicit approval.
- The driver must remain independent and based on the supplied driver material and the EasySIGN reference behavior. **Do not introduce LibreCAD** as a driver foundation or dependency.
- Preserve the approved product identity: HOSACO HC-630; developer: احسان آهنگر; website: https://ashkghalam.ir.
- Control Center defaults to Latin UI and provides a Persian-language option.
- Never claim that a candidate installer or CI package is a final, physically validated release unless every required gate is evidenced.

## Mandatory preflight before every task

1. Read this file and the latest relevant checkpoint under `driver-core/`.
2. Inspect the current branch HEAD, changed files, and the latest relevant GitHub Actions runs before editing.
3. Reuse recorded discoveries. Do not repeat a test that has already passed unless the code or execution path it covers changed.
4. Write a short, bounded plan and identify exactly which source files and tests are affected before making changes.
5. Prefer the smallest reversible fix. Do not combine unrelated UI, driver-core, installer, and protocol changes.

## Preserved product and print contracts

- The start point of each print job is relative to the **actual current head position when that job starts**. Do not send an absolute reset to `PA0,0` or reinitialize the plotter to machine zero unless the owner explicitly changes this contract.
- In normal, unrotated page placement, X is media width and Y is feed/length. A declared 90-degree rotation is the explicit axis-swap case.
- Paper/media dimensions must keep the established width/length semantics; saved media presets must remain usable and responsive UI layouts must not regress.
- Preserve the XPS Path duplicate-segment regression fix. Do not reintroduce double drawing.
- Keep print preview/placement tied to the actual page size and offsets; do not silently substitute the source application's settings for a verified physical-page preview.
- Persian RTL is only supported to the extent demonstrated by the XPS Glyphs pipeline and test evidence. Do not claim general Arabic shaping support: the current renderer depends on already-shaped Glyphs with valid RTL BidiLevel and explicit Indices.
- Preserve fail-closed handling for unsupported sideways glyph data. Never turn unsupported text into silently rotated/vertical output.

## Driver, PrintTicket and installer safety

- Do not disable or bypass the PrintTicket provider merely to make a GDI test pass. Fix only a callback or namespace behavior supported by captured HRESULTs and A/B evidence.
- Do not alter the production INF/GPD/filter/queue model to satisfy a diagnostic clone. Keep diagnostic variants isolated from the production package.
- A successful OEM UI verifier is not proof that GDI, XPS, queue registration, installation, or physical plotting works.
- Treat V3 GDI/CUSTOMSIZE, V4 queue registration, RTL Glyphs, installer file-port tests and physical HC-630 acceptance as separate gates.
- Never transmit cutting/plotting commands to a physical device from a hosted CI runner or without the owner's explicit, safety-checked hardware-test instruction. CI must use Local File Port where the workflow specifies it; never guess a COM port.

## Build and verification rules

- Use GitHub Actions Windows runners as the authoritative environment for Windows WDK, spooler, Unidrv/XPSDrv, OEM UI, installer and Windows queue tests.
- Codex Cloud (when available) may inspect, edit and run portable checks. A Linux cloud VM is not a substitute for Windows print-spooler/WDK tests.
- Select tests by impact. The existing workflow split is intentional:
  - `.github/workflows/build-windows.yml`: driver-core, GDI/XPS, PrintTicket and installer/queue validation.
  - `.github/workflows/build-controlcenter-v131.yml`: V1.3.1.4 UI/media-preset/upgrade validation.
- Do not edit workflow path filters just to force a duplicate run. Use the relevant workflow's natural trigger or an approved manual dispatch.
- Do not report PASS unless the corresponding run, job/step, log or artifact proves it. Distinguish source inspection, local tests, Windows CI, and physical-device tests.

## Checkpoint and persistence rules

- After each meaningful diagnosis or implementation milestone, append a dated section to the relevant checkpoint under `driver-core/`.
- A checkpoint must record: commit SHA, changed files, exact test/run IDs, pass/fail/skip status, evidence/artifact links, root-cause confidence, unresolved risks, and the single next action.
- Preserve previous checkpoint text; append rather than rewriting historical evidence.
- Do not leave the only copy of important results in an uncommitted workspace. Commit validated milestones to this working branch, including the checkpoint, so work survives a lost chat or cloud task session.
- Use a small descriptive commit per coherent milestone. Do not push to `main` or merge automatically.
- Keep user-facing notes factual and concise. Report blockers rather than looping on unchanged failures.

## Current authoritative context

Start with:
- `driver-core/CHECKPOINT-DOUBLE-LINES-RESPONSIVE-FA-2026-12-06.md`
- `driver-core/CHECKPOINT-CLOUD-CI-2026-12-06.md`
- `docs/HOSACO-CODEX-CLOUD-GITHUB-ACTIONS-FA.md`

The V1.3.1.4 installer is a candidate, not a fully validated final release. The current Windows driver workflow has not passed its final V3/V4 print-pipeline gate. Keep this distinction visible until the evidence changes.
