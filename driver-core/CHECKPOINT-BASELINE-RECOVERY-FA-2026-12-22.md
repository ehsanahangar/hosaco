# بازیابی و تثبیت مبنای پذیرفته‌شدهٔ FreeHand — 2026-12-22

## نتیجه

مبنای رفتاری قبلی برای چاپ برداری FreeHand از تاریخچهٔ تحویل ۳ دسامبر ۲۰۲۶ بازیابی شد. نسخهٔ مورد استناد، بستهٔ مستقل **HOSACO HC-630 Independent V1** است؛ این انتخاب مبتنی بر ثبت پذیرش کاربر پس از نصب بسته است، نه شماره‌گذاری نسخه‌های بعدی.

## منبع دقیق سورس و بسته

- Repository: `ehsanahangar/hosaco`
- Development branch at build time: `hc630-standalone-driver-v1`
- Immutable source commit: `d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd`
- GitHub Actions Run: [#294](https://github.com/ehsanahangar/hosaco/actions/runs/47052371093)
- Run ID: `47052371093`
- Installer artifact: [HOSACO-HC630-Setup-Windows-x64.zip — artifact 15694250238](https://github.com/ehsanahangar/hosaco/actions/runs/47052371093/artifacts/15694250238)
- Artifact SHA-256: `66893510d6dbc6987ba8ba98f0c231d2cabaf6594e20571190edada0ec5577c6`
- ZIP size: `67,775,210` bytes
- ZIP content: `HOSACO-HC630-Setup.exe` and `INSTALL-INFO.txt`
- Extracted Setup EXE: `162,518,810` bytes
- Setup EXE SHA-256: `3e306f267326a2e7020ef84f46e41832dbbdbbe3bb4c927e299febb9767a6369`

The artifact was downloaded again from GitHub in this task. Its SHA-256 matched the recorded digest exactly; `unzip -t` passed with no archive errors; the extracted Setup EXE hash matched the recorded value. This verifies artifact identity/integrity, not a new installation on the user's PC.

## Evidence for the accepted behavior

The checkpoint history following Run #294 records that the user installed the delivered Independent V1 package and tested normal printing from FreeHand, HYCAD and similar design applications, reporting that ordinary use was successful and print accuracy was accepted.

The corresponding CI Run #294 driver job ultimately failed only at the separate embedded-font XPS Glyphs test:
- Win32 GDI vector: PASS; generated 76-byte HC-630 PDL.
- WPF/XPS vector: PASS; generated 1,310-byte HC-630 PDL.
- Direct Path.Data/PathGeometry: PASS; generated 1,283-byte PDL.
- PathFigure/segment collection: PASS; generated 706-byte PDL.
- Embedded-font XPS Glyphs: FAIL; empty capture and PrintService Event 824 / `0x8007000D`.
- The installer artifact was nevertheless uploaded and the checkpoint records it as the Independent V1 package delivered to the user.

Accordingly, the recovered baseline is accepted only for the user's reported ordinary vector-print workflow and the associated print accuracy. It is not evidence of XPS embedded-font Glyphs, raster, brush/resource rendering, universal XPS support, current Windows 11 installation, or physical HC-630 acceptance.

## Later records are not substitutes for this approved baseline

- The 2026-12-13 FreeHand capture session names the source queue `HOSACO HC-630 (Independent V1.6.2)`. Its 959-byte PRN is a pre-fix diagnostic capture and was used to build geometry regression fixtures; it is not a post-fix acceptance result.
- V1.6.5 was built at commit `7daadfc37566fd2d7de34df4eefb5449da45ef79`, Run #773 (`49465771401`). Its release hash note explicitly says FreeHand/Illustrator CI captures were synthetic GDI diagnostics, not real application runs on the user's PC. No later user approval was found in the evidence reviewed.
- V1.6.6 Run #802 on commit `b5ced764cd9f077c03cae7e6d1a05c9ecb1e1471` was green in CI, but the user subsequently reported that the package made no visible change to the problems. It is therefore not a recovered known-good baseline.

## Distance from current development

At recovery time, the current development HEAD was `3491ff0241358e8f585cf3dfd821d449d974eedf`. GitHub compare reports the current HEAD is 904 commits ahead of the accepted source commit, with no commits behind. The accepted source commit remains in the branch's Git history and the installer artifact remains available as a separate immutable Actions artifact.

No source history was reset, no force-push was performed, no branch was merged, and no hardware/COM test was performed.

## Use of this baseline

1. Treat commit `d39c2db3f9fdcefecb1c2cceb0c86e3c26bd4dbd` and the verified artifact above as the behavioral rollback/reference point for accepted ordinary vector printing.
2. Compare later regressions against this source and package, not against a guessed version number.
3. Do not copy the old installer into a new release or represent it as fixing the current dimensions, offsets, Clip, preview, or installation issues.
4. Any new code changes must preserve the accepted FreeHand vector-print behavior unless a deliberate change is explicitly approved.
5. The old baseline is for comparison and rollback only; it does not authorize COM9, serial transmission, or physical movement.

**Stage 0 status:** COMPLETE for historical source/package recovery, artifact integrity, and checkpointing. Future print behavior still requires isolated regression validation in later stages.
