# Salus

A free, privacy-first native iOS health journal combining a food and nutrition diary, GLP-1 injection tracker, and general medication manager.

- **Custom bundle ID:** `com.midsubspace.salus`
- **Platform:** iOS / SwiftUI
- **Status:** v0.1.0 Build 1 compiled successfully; on-device testing pending.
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
| v0.1 Foundations | App shell, Today dashboard, local storage, manual food diary, water, medication profiles, dose and injection logs | Build 1 compiled; device testing pending |
| v0.2 Nutrition | Nutrition totals/goals, saved foods and meals, food lookup, barcode scanning | Planned |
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
- AVFoundation or Vision for barcode scanning.
- UserNotifications for local reminders.
- WidgetKit and HealthKit only when signing supports the required capabilities.
- GitHub Actions for reproducible Xcode builds and downloadable sideload-compatible IPA artifacts.
- Initial testing using Sideloadly; paid-team signing and TestFlight can be added when available.
- Review food-data attribution and licensing before distribution. Online nutritional records may be incomplete or inaccurate.
- Minimum deployment target: iOS 17.0. The generated Xcode project is built unsigned for personal signing; no paid-only entitlements in v0.1.

## Privacy and safety

Salus is a journal, not a medical device or substitute for medical care. It does not recommend doses, automatically alter prescriptions, suggest taking extra doses, or prescribe diets. Personal records remain local by default. No real health records, signing secrets, or API keys belong in this public repository. Food search services receive only the necessary lookup information, never personal health history. Optional integrations and exports must be explicit and documented.

## v0.1.0 foundation

Implemented in source: Today dashboard, manual food and nutrition entries, water diary, editable GLP-1 and general medication profiles, manual planned injection dates, dose status/site/notes history, weight history, local persistence, configurable modules and system appearance.

### Build and install

- GitHub Actions: [Build iOS IPA](https://github.com/midsubspace/Salus/actions) runs when app files change or via manual dispatch.
- The macOS runner generates the Xcode project from project.yml using XcodeGen, compiles the iPhone app, and packages an unsigned IPA artifact.
- Download the artifact, extract Salus-unsigned.ipa and sign it locally with Sideloadly using the bundle ID above.
- See [TESTING.md](TESTING.md) for the device smoke test and known limitations.
- Unsigned IPA is not an App Store or TestFlight build. [Build 1](https://github.com/midsubspace/Salus/actions/runs/50698533992) completed successfully and uploaded the Salus-unsigned-IPA artifact. No successful device test has been confirmed.

### Current limitations

Manual nutrition entries only (unknown nutrients count as zero); no barcode/database lookup, notification reminders, automatic schedule advancement, widgets, HealthKit, or backups yet. The manually entered planned injection date remains unchanged until edited. No app icon yet. Uninstalling the app can delete its stored records.

## Changelog

- 2026-12-20: Initial product requirements, architecture and release roadmap.\n- 2026-12-20: v0.1.0 foundation source and unsigned IPA CI workflow; Build 1 compiled and packaged successfully.
