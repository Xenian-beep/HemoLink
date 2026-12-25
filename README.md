# HemoLink

**Smart blood donation and coordination platform for Bangladesh.** Hemo (blood) + Link (connection).

Built by Team CodePulse on [DonorBridge BD](https://github.com/Lokkhita/DonorBridge-BD) by Nadia Sultana Bushra (MIT License, see [LICENSE](LICENSE)).

## The problem
In an emergency, families call donors and blood banks one by one. It is hard to know where blood is, who can give now, and whether a request has been closed.

## Features
| Inherited from the base project | HemoLink adds (planned) |
|---|---|
| Phone OTP sign-in, optional NID badge | Blood bank registration and admin verification |
| Blood requests and donor responses | Group-wise availability, updated manually, with last-updated time |
| Compatibility, location and 90-day cooldown matching | Nearby verified bank search and direct call |
| Push alerts, mark fulfilled | Nearby banks shown beside donor matches |
| Hospital directory, website, admin panel | "Closed" status with reason, and status history |

Availability is entered by bank staff. There is no live hospital inventory sync, so always call to confirm.

## Roadmap
**Current status:** project renamed and structure added. HemoLink features are not built yet.

**30% milestone (proposed)**
- [ ] Base app runs on the Firebase Emulator and existing flows are checked
- [ ] `bloodBanks` data structure and security rules, with tests
- [ ] Bank registration saves as pending
- [ ] Admin approves or rejects; only approved banks are public

| Week | Goal |
|---|---|
| 1 | Code audit, setup, `bloodBanks` design |
| 2 | Registration, verification, availability updates, location discovery |
| 3 | Closed status and history, banks beside donor matches |
| 4 | Testing, fixes, demo data, documentation |

**Future work:** donor trust levels, donation reminders, Bangla interface, live inventory sync.

## Tech stack
Flutter, Dart, Riverpod, Firebase (Auth, Firestore, Cloud Functions on Node 22, Messaging, Hosting), plain HTML/JS website, GitHub Actions.

The base project also contains an AI assistant and payment code, which are outside HemoLink's scope.

## Project structure
```
app/lib/
  models/blood_bank.dart                  new
  services/blood_bank_service.dart        new
  features/blood_banks/                   new: register, list, details, availability
  features/request/request_tracking_screen.dart   new
functions/    Cloud Functions (matching, notifications)
website/      public site and admin panel (bank approval goes in website/admin/)
tests/        Firestore security rules tests
firestore.rules
```
The new files are placeholders: they are not yet connected to the app's navigation.

## Getting started
See [SETUP.md](SETUP.md).

## Team CodePulse
| Member | ID | Role |
|---|---|---|
| Khandker Subah Noor Raisa | 011213134 | Project lead, documentation |
| MD Habib | 0112310531 | Backend, Cloud Functions |
| Rebeka Rafiq Shorna | 0112330763 | Flutter UI: blood banks |
| Sameya Islam Labonno | 011221478 | Flutter UI: requests |
| Kazi Masnun Akhter | 011222033 | QA, test automation |
| Ahanaf Ali Shuvo | 0112230819 | Admin panel, deployment |
