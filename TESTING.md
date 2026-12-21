# v0.1 smoke test

Run the Build iOS IPA workflow. Successful compilation only confirms that the
source builds; it does not replace on-device testing.

1. Download the Salus-unsigned-IPA artifact, unzip it, and sign/install
   Salus-unsigned.ipa using Sideloadly. Use custom bundle ID com.midsubspace.salus.
2. Launch: ensure no sample health records or default nutrition goals exist.
3. Add a breakfast entry with known calories and macros; verify totals; edit,
   delete, and browse to a different diary date.
4. Add and edit water entries; compare diary and dashboard totals.
5. Create a general medication and a GLP-1 profile. Set a manual planned
   date; check the dashboard. Record taken, skipped, and missed entries.
6. Log two injections at different sites; verify previous recorded site and
   retained history when removing a medication profile.
7. Add/edit/delete a weight measurement. Hide and restore modules in Settings:
   the records should remain.
8. Force quit and relaunch; check all saved records. Update the same signed
   installation without deleting it; check persistence.
9. Check VoiceOver, larger text, dark mode, keyboard entry, and invalid values.
10. Test local save error behavior without using real health information.

Known limits: unknown nutrient values are represented as zero; no online food
database, barcode scanner, recurring schedules, notifications, widgets,
HealthKit, exports, or explicit in-app backup yet. Planned injection dates
are manual and not automatically advanced. Data may be lost if the app is
uninstalled. No App Store icon is included yet.

## v0.2 Build 2

- Install over Build 1 without uninstalling. Confirm existing entries, meds and settings.
- Search by food name and brand with an explicit Search tap. Verify results against a label.
- Scan a packaged product and try a typed barcode; test camera denied and unknown barcode.
- Select a product, adjust quantity and unit, and verify nutrients scale relative to its reference.
- Ensure a missing nutrient is marked Unknown, zero remains zero, and totals with missing values indicate partial information.
- Favorite/unfavorite a food, log it, force quit, reopen and enable airplane mode. Find it in Favorites, Recently logged or saved/cached matches.
- Save a previously unknown food manually, then reuse it under Custom foods.
- Confirm the app icon appears on the Home Screen after installation.
- Automated macOS tests cover v0.1 JSON decoding, catalog decode, known-vs-unknown nutrient values, portion scaling and barcode input validation. Camera and live API behavior require physical-device testing.
