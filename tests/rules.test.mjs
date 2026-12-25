/**
 * Firestore security-rules test suite for HemoLink.
 *
 * Run:  npm --prefix tests test
 * (Starts a throwaway Firestore emulator on port 8098 via
 *  firebase.rulestest.json, so it never collides with a dev emulator on 8080.)
 *
 * These tests encode the security properties we actually care about. If you
 * change firestore.rules, run this BEFORE deploying — the rules protect real
 * donors' phone numbers and national ID numbers.
 */
import {
  initializeTestEnvironment,
  assertSucceeds,
  assertFails,
} from "@firebase/rules-unit-testing";
import { readFileSync } from "node:fs";
// GeoPoint comes from the client SDK the test env hands back, so the value we
// write is the same type the app writes — a plain {lat,lng} object would be
// stored as a map and would not exercise the real rule path.
import { GeoPoint, serverTimestamp } from "firebase/firestore";

const PROJECT_ID = "hemolink-codepulse";
const [host, port] = (process.env.FIRESTORE_EMULATOR_HOST || "127.0.0.1:8098").split(":");

const env = await initializeTestEnvironment({
  projectId: PROJECT_ID,
  firestore: {
    rules: readFileSync("firestore.rules", "utf8"),
    host,
    port: Number(port),
  },
});

// ---- tiny test harness (no mocha needed) ----
let passed = 0;
const failures = [];
async function it(name, fn) {
  try {
    await fn();
    passed++;
    console.log(`  ✓ ${name}`);
  } catch (err) {
    failures.push({ name, err });
    console.log(`  ✗ ${name}\n      ${err.message.split("\n")[0]}`);
  }
}
function describe(name) {
  console.log(`\n${name}`);
}

const REQUESTER = "requester-uid";
const DONOR = "donor-uid";
const STRANGER = "stranger-uid";
const ADMIN = "admin-uid";
const REQ_ID = "req-1";

const validRequest = (overrides = {}) => ({
  requesterId: REQUESTER,
  requesterName: "Aisha Rahman",
  bloodGroup: "O+",
  hospitalName: "Dhaka Medical College Hospital",
  address: "Ward 7, Bakshibazar",
  area: "Dhaka",
  patientCondition: "Post-surgery transfusion",
  unitsNeeded: 2,
  urgency: "urgent",
  status: "open",
  createdAt: new Date(),
  ...overrides,
});

// Seed baseline data with rules bypassed.
await env.clearFirestore();
await env.withSecurityRulesDisabled(async (ctx) => {
  const db = ctx.firestore();
  await db.doc(`admins/${ADMIN}`).set({ role: "admin" });
  await db.doc(`requests/${REQ_ID}`).set(validRequest());
  await db.doc(`requests/${REQ_ID}/responses/${DONOR}`).set({
    donorId: DONOR,
    donorName: "Karim",
    donorPhone: "+8801712345678",
    bloodGroup: "O+",
    status: "accepted",
  });
  await db.doc(`users/${DONOR}`).set({ name: "Karim", bloodGroup: "O+", phone: "+8801712345678" });
  await db.doc(`users/${DONOR}/private/id`).set({ idNumber: "1234567890" });
  await db.doc(`payments/p1`).set({ userId: REQUESTER, amount: 100 });
});

const asRequester = env.authenticatedContext(REQUESTER).firestore();
const asDonor = env.authenticatedContext(DONOR).firestore();
const asStranger = env.authenticatedContext(STRANGER).firestore();
const asAdmin = env.authenticatedContext(ADMIN).firestore();
const asAnon = env.unauthenticatedContext().firestore();

describe("Donor contact details (responses) — the phone-harvesting surface");
await it("requester CAN read responses to their own request", () =>
  assertSucceeds(asRequester.doc(`requests/${REQ_ID}/responses/${DONOR}`).get()));
await it("donor CAN read their own response", () =>
  assertSucceeds(asDonor.doc(`requests/${REQ_ID}/responses/${DONOR}`).get()));
await it("admin CAN read responses", () =>
  assertSucceeds(asAdmin.doc(`requests/${REQ_ID}/responses/${DONOR}`).get()));
await it("an unrelated signed-in user CANNOT read a donor's phone", () =>
  assertFails(asStranger.doc(`requests/${REQ_ID}/responses/${DONOR}`).get()));
await it("an anonymous visitor CANNOT read a donor's phone", () =>
  assertFails(asAnon.doc(`requests/${REQ_ID}/responses/${DONOR}`).get()));
await it("a donor CANNOT forge a response as someone else", () =>
  assertFails(asStranger.doc(`requests/${REQ_ID}/responses/${DONOR}`).set({ donorId: DONOR })));

describe("National ID (users/{uid}/private) — must be unreadable by every client");
await it("owner CANNOT read their own NID doc", () =>
  assertFails(asDonor.doc(`users/${DONOR}/private/id`).get()));
await it("admin CANNOT read another user's NID doc", () =>
  assertFails(asAdmin.doc(`users/${DONOR}/private/id`).get()));
await it("owner CAN write their own NID doc", () =>
  assertSucceeds(asDonor.doc(`users/${DONOR}/private/id`).set({ idNumber: "999" })));
await it("a stranger CANNOT write someone else's NID doc", () =>
  assertFails(asStranger.doc(`users/${DONOR}/private/id`).set({ idNumber: "999" })));

describe("Privilege escalation on user profiles");
await it("user CANNOT self-grant verifiedBadge", () =>
  assertFails(asDonor.doc(`users/${DONOR}`).update({ verifiedBadge: true })));
await it("user CANNOT self-grant credits", () =>
  assertFails(asDonor.doc(`users/${DONOR}`).update({ credits: 9999 })));
await it("user CAN edit their own ordinary profile fields", () =>
  assertSucceeds(asDonor.doc(`users/${DONOR}`).update({ area: "Chattogram" })));
await it("admin CAN grant a verification badge", () =>
  assertSucceeds(asAdmin.doc(`users/${DONOR}`).update({ verifiedBadge: true, verificationSubmitted: false })));
await it("nobody can write the admin roster", () =>
  assertFails(asAdmin.doc(`admins/${STRANGER}`).set({ role: "admin" })));

describe("Blood request creation — field validation");
await it("a valid request is accepted", () =>
  assertSucceeds(asRequester.doc("requests/new-ok").set(validRequest())));
await it("cannot create a request owned by someone else", () =>
  assertFails(asStranger.doc("requests/new-spoof").set(validRequest())));
await it("cannot pre-set status to fulfilled", () =>
  assertFails(asRequester.doc("requests/new-bad1").set(validRequest({ status: "fulfilled" }))));
await it("cannot smuggle in a server-managed blastCount", () =>
  assertFails(asRequester.doc("requests/new-bad2").set(validRequest({ blastCount: -9999 }))));
await it("cannot store a megabyte in patientCondition", () =>
  assertFails(asRequester.doc("requests/new-bad3").set(validRequest({ patientCondition: "x".repeat(5000) }))));
await it("cannot use a bogus blood group", () =>
  assertFails(asRequester.doc("requests/new-bad4").set(validRequest({ bloodGroup: "Z+" }))));
await it("cannot request an absurd number of units", () =>
  assertFails(asRequester.doc("requests/new-bad5").set(validRequest({ unitsNeeded: 100000 }))));
await it("anonymous visitors cannot create requests", () =>
  assertFails(asAnon.doc("requests/new-bad6").set(validRequest())));

describe("Blood request updates — rate-limit and ownership integrity");
await it("owner CAN mark their request fulfilled", () =>
  assertSucceeds(asRequester.doc(`requests/${REQ_ID}`).update({ status: "fulfilled" })));
await it("owner CANNOT reset the emergency-blast counter", () =>
  assertFails(asRequester.doc(`requests/${REQ_ID}`).update({ blastCount: 0 })));
await it("owner CANNOT clear lastBlastAt to bypass the cooldown", () =>
  assertFails(asRequester.doc(`requests/${REQ_ID}`).update({ lastBlastAt: null })));
await it("owner CANNOT reassign the request to another user", () =>
  assertFails(asRequester.doc(`requests/${REQ_ID}`).update({ requesterId: STRANGER })));
await it("a stranger CANNOT edit someone else's request", () =>
  assertFails(asStranger.doc(`requests/${REQ_ID}`).update({ status: "cancelled" })));
await it("admin CANNOT set a bogus status value", () =>
  assertFails(asAdmin.doc(`requests/${REQ_ID}`).update({ status: "pwned" })));
await it("public request board stays readable without login", () =>
  assertSucceeds(asAnon.doc(`requests/${REQ_ID}`).get()));

describe("Server-only ledgers");
await it("client CANNOT write a payment record", () =>
  assertFails(asRequester.doc("payments/forged").set({ userId: REQUESTER, amount: 1000 })));
await it("user CAN read their own payment", () =>
  assertSucceeds(asRequester.doc("payments/p1").get()));
await it("a stranger CANNOT read someone else's payment", () =>
  assertFails(asStranger.doc("payments/p1").get()));
await it("client CANNOT read the RAG knowledge base", () =>
  assertFails(asRequester.doc("kb_chunks/c1").get()));
await it("client CANNOT tamper with assistant usage quota", () =>
  assertFails(asRequester.doc(`assistant_usage/${REQUESTER}_2026-07-26`).set({ count: 0 })));

describe("Proximity matching — location is client data, geohash is not");
await it("user CAN set their own location coordinates", () =>
  assertSucceeds(asDonor.doc(`users/${DONOR}`).update({
    location: new GeoPoint(23.8103, 90.4125),
  })));
await it("user CANNOT write their own geohash (server-derived)", () =>
  assertFails(asDonor.doc(`users/${DONOR}`).update({ geohash: "wh0r3qs35c" })));
await it("user CANNOT smuggle a geohash in at profile creation", () =>
  assertFails(asStranger.doc(`users/${STRANGER}`).set({
    name: "S", bloodGroup: "O+", area: "Dhaka", geohash: "wh0r3qs35c",
  })));
await it("a request WITH coordinates is accepted", () =>
  assertSucceeds(asRequester.doc("requests/new-geo").set(
    validRequest({ location: new GeoPoint(23.8103, 90.4125) }))));
await it("a request WITHOUT coordinates is still accepted (district fallback)", () =>
  assertSucceeds(asRequester.doc("requests/new-nogeo").set(validRequest())));
await it("requester CANNOT write a request geohash", () =>
  assertFails(asRequester.doc("requests/new-geohash").set(
    validRequest({ geohash: "wh0r3qs35c" }))));
await it("requester CANNOT fake how far their alert travelled", () =>
  assertFails(asRequester.doc(`requests/${REQ_ID}`).update({ matchRadiusKm: 9999 })));
await it("requester CANNOT fake a miss-call blast they never paid for", () =>
  assertFails(asRequester.doc(`requests/${REQ_ID}`).update({ missCallCount: 50 })));

describe("Paid-channel credentials are server-only");
await it("client CANNOT read provider API keys", () =>
  assertFails(asRequester.doc("config/channels").get()));
await it("admin CANNOT read provider API keys either", () =>
  assertFails(asAdmin.doc("config/channels").get()));
await it("client CANNOT flip paid feature flags", () =>
  assertFails(asRequester.doc("config/features").set({ missCallEscalation: true })));

describe("Blood banks");
const OWNER = "bank-owner-uid";
const asOwner = env.authenticatedContext(OWNER).firestore();
const asOther = env.authenticatedContext(STRANGER).firestore();
const asBankAdmin = env.authenticatedContext(ADMIN).firestore();
const asVisitor = env.unauthenticatedContext().firestore();
await env.withSecurityRulesDisabled(async (ctx) => {
  await ctx.firestore().doc(`admins/${ADMIN}`).set({ role: "admin" });
});
const validBank = (overrides = {}) => ({
  ownerId: OWNER,
  name: "Test Blood Bank",
  phone: "01712345678",
  address: "1 Test Road",
  district: "Dhaka",
  status: "pending",
  availability: {},
  createdAt: serverTimestamp(),
  ...overrides,
});
const bank = (db) => db.doc(`bloodBanks/${OWNER}`);

await it("owner can check for a bank before registering", () =>
  assertSucceeds(bank(asOwner).get()));
await it("cannot register an already approved bank", () =>
  assertFails(bank(asOwner).set(validBank({ status: "approved" }))));
await it("cannot register under someone else's account", () =>
  assertFails(bank(asOther).set(validBank())));
await it("owner can register a pending bank", () =>
  assertSucceeds(bank(asOwner).set(validBank())));
await it("visitor cannot read a pending bank", () =>
  assertFails(bank(asVisitor).get()));
await it("owner can read own pending bank", () =>
  assertSucceeds(bank(asOwner).get()));
await it("owner cannot approve own bank", () =>
  assertFails(bank(asOwner).update({ status: "approved" })));
await it("owner cannot set availability before approval", () =>
  assertFails(bank(asOwner).update({ availability: { "A+": true }, updatedAt: serverTimestamp() })));
await it("admin can approve", () =>
  assertSucceeds(bank(asBankAdmin).update({ status: "approved" })));
await it("visitor can read an approved bank", () =>
  assertSucceeds(bank(asVisitor).get()));
await it("owner can update availability", () =>
  assertSucceeds(bank(asOwner).update({ availability: { "A+": true }, updatedAt: serverTimestamp() })));
await it("another user cannot update availability", () =>
  assertFails(bank(asOther).update({ availability: { "A+": false }, updatedAt: serverTimestamp() })));

await it("another user cannot delete a bank", () =>
  assertFails(bank(asOther).delete()));
await it("owner can delete own registration", () =>
  assertSucceeds(bank(asOwner).delete()));

await env.cleanup();

console.log(`\n${passed} passed, ${failures.length} failed`);
if (failures.length) {
  console.log("\nFAILURES:");
  for (const f of failures) console.log(`  - ${f.name}\n    ${f.err.message.split("\n")[0]}`);
  process.exit(1);
}
