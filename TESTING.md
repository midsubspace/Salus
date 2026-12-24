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

## v0.3 Build 3
- Scan the user's compressed UPC-E 01274600. The expanded UPC-A must be 012000007460, identified by PepsiCo as Diet Mountain Dew 2 L. Never query that raw UPC-E as EAN-8.
- Scan true EAN-8 and UPC-A/EAN-13, and try manually entering ambiguous 8-digit codes; select the correct format.
- Enable/disable the three databases in Settings; test automatic, preferred-first and per-search source selection.
- USDA uses its limited demo key unless a personal key is entered; verify the optional Keychain save and removal. Test offline and rate-limit handling.
- Compare multiple source results and verify source labels, product image display, and UPCitemdb's unknown nutrition.
- Reject a wrong match locally; restart and scan again. Create a manual correction with label serving and nutrition or select a recognized product as the permanent match. Restart and test offline. Remove correction and check online lookup again.
- Existing Build 2 records retain their logged values and older cached UPC-E records are not automatically treated as equivalent to expanded UPC-A.


## Build 4 fasting journal
- Update over Build 3 and verify existing food, weight, medication and barcode data.
- Enable Fasting journal in Settings. Start a record, relaunch the app and check the elapsed time; end at any time.
- Add/edit a historical record, reject overlapping or future dates, cancel an open record and delete after confirmation.
- Filter history by date/calendar and export JSON/CSV to a private destination.
- Log food during an open record (food saves first). Check ask, close and independent settings. Water does not change records.
- Schedule/cancel an optional check-in; test denied permission and silent behavior on device. Disable module, confirm history is preserved.
