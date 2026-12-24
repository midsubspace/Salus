# Salus

A free, privacy-first native iOS health journal combining a food and nutrition diary, GLP-1 injection tracker, and general medication manager.

- **Custom bundle ID:** `com.midsubspace.salus`
- **Platform:** iOS / SwiftUI
- **Status:** v0.4.0 Build 4 fasting journal source; compilation and device testing pending.
- **Business model:** No ads, subscriptions, mandatory accounts, or premium feature restrictions.

## Product design

A unified Today dashboard displays nutrition totals, water intake, medications due, and the next scheduled GLP-1 injection. Tracking modules are independently configurable. The app will use an original interface, offline-first storage, accessible controls, and clear historical records.

### Food and nutrition

- Daily meal diary: breakfast, lunch, dinner, snacks.
- Calories, protein, carbohydrates, fats, fiber, sugar, sodium, and other available nutrients.
- Optional user-configured nutrition goals with no automatically prescribed calorie deficit.
- Custom foods, serving quantities, saved meals, recipes, favorites, recent foods, and copy previous meals.
- Barcode scanning and packaged food lookup through Open Food Facts.
- Generic food search through USDA FoodData Central, subject to API key, license, and usage requirements.
- Water logging, daily totals, weekly/monthly trends.

### GLP-1 tracker

- Custom medication profiles and prescribed dosage records.
- Injection date/time, dose, unit, injection site, and notes.
- User-configured schedule, countdown and local reminders.
- Site history and rotation journal.
- Side effects, appetite, weight trends alongside dose history.
- Supply tracking, refill reminders, and optional cost log.
- No automated dose calculations, prescription changes, or treatment advice.

### General medication tracker

- Scheduled and as-needed medication profiles, including OTC medicines and supplements.
- User-entered strength, units, instructions, start/end dates, and schedule.
- Taken, skipped, and explicitly marked missed doses; no assumed missed dose from an unanswered notification.
- Dose history, reminders, inventory, refill reminders, and adherence trends.

### Additional health tracking

- Weight, body measurements, symptoms, blood pressure, blood glucose, bowel movements.
- Private progress photos.
- Optional home screen widgets and Apple Health integration.
- CSV/PDF export and optional encrypted backups.
- Face ID app lock, accessibility, light/dark appearance, configurable units.

## Roadmap

| Phase | Planned scope | Status |
| --- | --- | --- |
| v0.1 Foundations | App shell, Today dashboard, local storage, manual food diary, water, medication profiles, dose and injection logs | Build 1 confirmed working |
| v0.2 Nutrition | Food lookup, barcode scanning, serving calculations, favorites, recents, cache, custom foods and icon | Build 2 compiled and tested on device; Build 3 addresses reported barcode mismatch |
| v0.3 Medications | Scheduling, local reminders, inventory, refill tracking | Planned |
| v0.4 Trends | Weight, symptoms, appetite, measurements, charts | Planned |
| v0.5 Integrations | Widgets, HealthKit when provisioned, exports, backups | Planned |
| v1.0 Release | Migration tests, accessibility, privacy review, App Store preparation | Planned |

### Future possibilities

- Recipe import, meal planning and advanced nutrient views.
- Apple Watch companion.
- Shortcuts / App Intents.
- Optional iCloud sync.
- Additional medication-specific interfaces.

## Technical plan

- Swift / SwiftUI; local Codable JSON persistence using atomic writes and iOS data protection.
- VisionKit DataScannerViewController with AVFoundation camera permission for barcode scanning.
- UserNotifications for local reminders.
- WidgetKit and HealthKit only when signing supports the required capabilities.
- GitHub Actions for reproducible Xcode builds and downloadable sideload-compatible IPA artifacts.
- Initial testing using Sideloadly; paid-team signing and TestFlight can be added when available.
- Review food-data attribution and licensing before distribution. Online nutritional records may be incomplete or inaccurate.
- Minimum deployment target: iOS 17.0. The generated Xcode project is built unsigned for personal signing; no paid-only entitlements.

## Privacy and safety

Salus is a journal, not a medical device or substitute for medical care. It does not recommend doses, automatically alter prescriptions, suggest taking extra doses, or prescribe diets. Personal records remain local by default. No real health records, signing secrets, or API keys belong in this public repository. Food search services receive only the necessary lookup information, never personal health history. Optional integrations and exports must be explicit and documented.

## v0.1.0 foundation

Implemented in source: Today dashboard, manual food and nutrition entries, water diary, editable GLP-1 and general medication profiles, manual planned injection dates, dose status/site/notes history, weight history, local persistence, configurable modules and system appearance.

### Build and install

- GitHub Actions: [Build iOS IPA](https://github.com/midsubspace/Salus/actions) runs when app files change or via manual dispatch.
- The macOS runner generates the Xcode project from project.yml using XcodeGen, compiles the iPhone app, and packages an unsigned IPA artifact.
- Download the artifact, extract Salus-unsigned.ipa and sign it locally with Sideloadly using the bundle ID above.
- See [TESTING.md](TESTING.md) for the device smoke test and known limitations.
- Unsigned IPA is not an App Store or TestFlight build. [Build 1](https://github.com/midsubspace/Salus/actions/runs/50698533992) completed successfully and uploaded the Salus-unsigned-IPA artifact. Build 1 was confirmed working by the user.

### Current limitations

- v0.2 includes Open Food Facts food/brand search (explicit submit, locally rate-limited), barcode camera scanning, manual barcode entry, portion scaling, custom foods, favorites, recent foods, persistent cache and a new emerald heart-and-leaf icon.
- Food data: [Open Food Facts](https://world.openfoodfacts.org/data), Open Database License (ODbL). No product images are downloaded. Search terms/barcodes go to Open Food Facts only when requested. Search uses its legacy keyword endpoint pending a stable replacement; barcode uses v2 product lookup.
- Inspect the label before saving. Unknown nutrients are marked unknown; totals with missing nutrients are partial. Existing v0.1 zeros remain as recorded because missing values cannot be reconstructed retroactively. Food data is scaled only in the same reference unit (grams or milliliters, verified by the user); no density conversion is attempted.
- Offline cache preserves favorites and recently used items and up to 400 unused online foods. Internet access is necessary for uncached lookup. Not all barcodes/products exist in the source database.
- Existing journal file path and bundle ID are unchanged. Use the same personal signing identity and update without uninstalling. No explicit backup/restore yet.
- USDA search, nutrition goals, recipes, reminders, automatic schedule advancement, widgets, HealthKit, and backups remain planned. Manually entered injection dates do not advance automatically. Uninstalling the app can delete its records.
- Automated tests cover v0.1 decoding, food parsing, unknowns, portion scaling, persistence round-trip, and barcode validation. Camera and live data need real-device testing.

## Changelog

- 2026-12-20: Initial product requirements, architecture and release roadmap.
- 2026-12-20: v0.1.0 foundation source and unsigned IPA CI workflow; Build 1 compiled and packaged successfully.

- 2026-12-20: v0.2.0 Build 2 adds food database, camera barcode scanner, portion calculations, local saved food library and original app icon. Automated tests and [Build 2](https://github.com/midsubspace/Salus/actions/runs/50706212553) passed; unsigned IPA uploaded.


## v0.3.0 Build 3 — food source improvements

- Normalize and validate GTIN checksums; scanner distinguishes UPC-E and EAN-8. Compressed UPC-E `01274600` expands to `012000007460` (Diet Mountain Dew 2 L). Typed ambiguous eight-digit codes require the format to be selected.
- Settings > Food database preferences: enable Open Food Facts, USDA FoodData Central, and UPCitemdb; choose automatic comparisons, preferred-first, or per-search source. UPCitemdb is barcode identification only.
- USDA uses the free, limited DEMO_KEY by default; personal free keys can be configured in Keychain. No keys are committed.
- Display source labels and optional HTTPS product images. Verify package labels; UPCitemdb does not supply dependable nutrition, and USDA barcode searches require matching GTINs.
- Local rejection ("Report incorrect match") hides a source record for that barcode on this device; it does not submit an external report. Corrections are saved independently of the online cache and take precedence, including offline. Create a correction manually or pin a matching product; remove corrections and clear rejections explicitly.
- Build 1/2 records, icon, iOS 17 deployment target, unsigned IPA workflow, and bundle ID remain unchanged. Historical entries are not rewritten.
- FatSecret is deferred until free-tier eligibility/approval is established. USDA and UPCitemdb enforce free-tier limits; external availability and exact coverage are not guaranteed.
- Data sources: [Open Food Facts (ODbL)](https://world.openfoodfacts.org/data), [USDA FoodData Central (CC0)](https://fdc.nal.usda.gov/api-guide/), [UPCitemdb free API](https://www.upcitemdb.com/api/explorer). API keys are locally stored; requests send only search terms/barcodes, plus authentication when required. Remote images can be disabled.
- Automated tests include the Diet Mountain Dew barcode regression, EAN-8 checks, checksum validation, USDA nutrient parsing, and legacy journal decoding.

### Changelog

- 2026-12-20: Implemented v0.3.0 Build 3: barcode normalization, selectable providers, source attribution, images, permanent corrections and local rejection.

- [Build 3](https://github.com/midsubspace/Salus/actions/runs/50707543111) passed automated tests (including the UPC-E regression), iOS compilation and IPA packaging; device and live provider testing pending.


## v0.4.0 Build 4 — optional fasting journal

- Opt-in Fasting tab and Today card. Module can be hidden without deleting entries.
- Start/end timestamps, neutral elapsed-time display, manual historical entries, notes, editing, overlap validation, cancel and delete.
- Calendar day/date-range history and user-initiated JSON/CSV exports. Dates persist in the same local journal; prior versions decode without new optional fields.
- Food diary defaults to asking whether to end an open record after saving a new food item; optional automatic record closure or independent logging. This never blocks food logging and never changes medication instructions.
- Optional one-time check-in reminder with neutral wording and silent option; disabled by default.
- No diet targets, prescriptive fasting schedules, achievement rings, duration milestones, weight-loss correlations or prompts to extend fasting. This is a record of actual history, not a fasting regimen.
- Widgets, Live Activities and full backup/import remain deferred; no changes to bundle ID, deployment target or signing.
- 2026-12-23: Build 4 adds the fasting journal, local export, food integration and neutral check-ins; verification pending.
