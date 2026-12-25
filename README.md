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

## Roadmap and progress
**Overall: about 40-45% of HemoLink's planned work.** The percentage uses the weights below, which are the team's own estimate. Features inherited from the base project are not counted as HemoLink work.

| Phase | Weight | Done |
|---|---|---|
| 1. Setup and audit | 15% | 15% |
| 2. Blood bank data and security | 10% | 10% |
| 3. Registration and admin approval | 20% | 20% |
| 4. Availability and discovery | 20% | 0% |
| 5. Request tracking and matching | 20% | 0% |
| 6. Testing, demo and documentation | 15% | 0% |

### Phase 1: Setup and audit (week 1)
- [x] Rename the base project to HemoLink (3%)
- [x] Connect Firebase, build the APK, sign in with a test phone number (4%)
- [x] Publish the repository (1%)
- [x] Add placeholder model, service and screens (2%)
- [x] Audit existing flows (5%)
  - [x] Registration and profile
  - [x] Create a blood request and respond as a second user
  - [x] Donor matching and push notification
  - [x] Hospital directory in the app (call and map)
  - [x] Website and admin panel (Mobile App integration?)

### Phase 2: Blood bank data and security (week 1)
- [x] `bloodBanks` fields: name, phone, address, district, location, owner, status, availability, updatedAt (3%)
- [x] Security rules: new banks start as pending, only admins change status, only the owner updates availability, public reads approved banks only (5%)
- [x] Rules tests for each of those cases (2%)

### Phase 3: Registration and admin approval (week 2)
- [x] Registration form with validation, saved as pending (8%)
- [x] Link the screen into app navigation (2%)
- [x] Admin panel: list pending banks, approve or reject (10%)
- [x] Owner can delete their own registration

### Phase 4: Availability and discovery (week 2)
- [ ] Bank staff update availability per blood group (7%)
- [ ] Approved bank list, sorted by distance, with district filter (8%)
- [ ] Details screen with last-updated time and direct call (5%)

### Phase 5: Request tracking and matching (week 3)
- [ ] Add `closed` status with a required reason; decide how it differs from the existing `cancelled` (7%)
- [ ] Record status history and show it on the tracking screen (8%)
- [ ] Show nearby verified banks beside donor matches, including when no donor is found (5%)

### Phase 6: Testing, demo and documentation (week 4)
- [ ] Widget tests for new screens and security rules tests passing in CI (6%)
- [ ] End-to-end test of the full request workflow (4%)
- [ ] Bug fixes, demo data and final documentation (5%)

### Next target: 60%
Availability updates by bank staff (7%) and the approved bank list with district filter and distance sorting (8%).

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
Blood bank registration is connected to the Profile tab, and approval is in the admin panel. The list, details, availability and tracking screens are still placeholders.

## Getting started
See [SETUP.md](SETUP.md).

## Team
Team CodePulse