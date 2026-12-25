/**
 * Seed the LOCAL Firebase emulators with demo data. Run while
 * `firebase emulators:start` is up:
 *
 *   node scripts/seed_emulator.js
 *
 * Creates:
 *   - hospitals/*  — full 106-entry directory from app/assets/hospitals.json
 *   - a test donor account (+8801712345678) with a completed profile
 *   - admins/{uid} for that account, so /admin/ works locally
 *
 * Production is untouched — this talks only to the emulators.
 */

process.env.FIRESTORE_EMULATOR_HOST =
  process.env.FIRESTORE_EMULATOR_HOST || "localhost:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST =
  process.env.FIREBASE_AUTH_EMULATOR_HOST || "localhost:9099";

const path = require("path");
const fs = require("fs");
const admin = require(path.join(__dirname, "..", "functions", "node_modules", "firebase-admin"));

admin.initializeApp({ projectId: "hemolink-codepulse" });
const db = admin.firestore();

const TEST_PHONE = "+8801712345678";

function slug(s) {
  return String(s)
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, "-")
    .replace(/^-+|-+$/g, "")
    .slice(0, 80);
}

async function seedHospitals() {
  const file = path.join(__dirname, "..", "app", "assets", "hospitals.json");
  const hospitals = JSON.parse(fs.readFileSync(file, "utf8"));
  let batch = db.batch();
  let ops = 0;
  for (const h of hospitals) {
    const id = slug(`${h.name}-${h.district || ""}`);
    batch.set(db.collection("hospitals").doc(id), h, { merge: true });
    if (++ops === 400) {
      await batch.commit();
      batch = db.batch();
      ops = 0;
    }
  }
  if (ops) await batch.commit();
  console.log(`Seeded ${hospitals.length} hospitals.`);
}

async function seedTestUser() {
  let user;
  try {
    user = await admin.auth().getUserByPhoneNumber(TEST_PHONE);
  } catch {
    user = await admin.auth().createUser({
      phoneNumber: TEST_PHONE,
      displayName: "Demo Donor",
    });
  }

  // Fields mirror app/lib/models/app_user.dart.
  await db.collection("users").doc(user.uid).set(
    {
      name: "Demo Donor",
      phone: TEST_PHONE,
      bloodGroup: "O+",
      area: "Dhaka",
      isAvailable: true,
      verifiedBadge: true,
      verificationSubmitted: true,
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    },
    { merge: true }
  );

  // Identity on file (private, client-unreadable) so forms show "on file".
  await db.collection("users").doc(user.uid)
    .collection("private").doc("id").set({
      idType: "NID",
      idNumber: "1234567890",
      address: "House 12, Road 5, Mirpur-10, Dhaka",
      submittedAt: admin.firestore.FieldValue.serverTimestamp(),
    }, { merge: true });

  await db.collection("admins").doc(user.uid).set({ role: "admin" }, { merge: true });
  console.log(`Test user ${TEST_PHONE} ready (uid ${user.uid}) — profile + admin.`);
  return user.uid;
}

// A small donor registry so the Donors tab has content locally.
// Fields mirror app/lib/models/app_user.dart.
async function seedDemoDonors() {
  const days = (n) =>
    admin.firestore.Timestamp.fromDate(new Date(Date.now() - n * 86400000));
  const donors = [
    { id: "demo-donor-arif",   name: "Arif Hossain",    bloodGroup: "O-",  area: "Dhaka",      isAvailable: true,  verifiedBadge: true },
    { id: "demo-donor-sumaiya",name: "Sumaiya Akter",   bloodGroup: "A+",  area: "Dhaka",      isAvailable: true,  verifiedBadge: false },
    { id: "demo-donor-tanvir", name: "Tanvir Ahmed",    bloodGroup: "B+",  area: "Gazipur",    isAvailable: true,  verifiedBadge: true },
    { id: "demo-donor-nusrat", name: "Nusrat Jahan",    bloodGroup: "AB+", area: "Chattogram", isAvailable: true,  verifiedBadge: false },
    { id: "demo-donor-rakib",  name: "Rakibul Islam",   bloodGroup: "O+",  area: "Dhaka",      isAvailable: false, verifiedBadge: false },
    { id: "demo-donor-mim",    name: "Mim Chowdhury",   bloodGroup: "A-",  area: "Sylhet",     isAvailable: true,  verifiedBadge: true,  lastDonationDate: days(30) },
    { id: "demo-donor-shanto", name: "Shanto Barua",    bloodGroup: "B-",  area: "Khulna",     isAvailable: true,  verifiedBadge: false, lastDonationDate: days(120) },
    { id: "demo-donor-farhana",name: "Farhana Rahman",  bloodGroup: "O+",  area: "Rajshahi",   isAvailable: true,  verifiedBadge: true },
  ];
  const batch = db.batch();
  for (const { id, ...d } of donors) {
    batch.set(db.collection("users").doc(id), {
      phone: "",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
      ...d,
    }, { merge: true });
  }
  await batch.commit();
  console.log(`Seeded ${donors.length} demo donors.`);
}

async function seedSampleRequest(uid) {
  // Fields mirror app/lib/models/blood_request.dart.
  const ref = db.collection("requests").doc("demo-request-1");
  await ref.set(
    {
      requesterId: uid,
      requesterName: "Demo Donor",
      bloodGroup: "A+",
      hospitalName: "Dhaka Medical College Hospital",
      address: "Ward 7, 2nd floor, Secretariat Road, Shahbag, Dhaka-1000",
      area: "Dhaka",
      patientCondition: "Surgery — scheduled operation, blood needed on standby",
      unitsNeeded: 2,
      urgency: "urgent",
      status: "open",
      createdAt: admin.firestore.FieldValue.serverTimestamp(),
    },
    { merge: true }
  );
  console.log("Sample open request created (demo-request-1).");
}

(async () => {
  await seedHospitals();
  const uid = await seedTestUser();
  await seedDemoDonors();
  await seedSampleRequest(uid);
  console.log("Emulator seed complete.");
  process.exit(0);
})().catch((e) => {
  console.error("Seed failed:", e);
  process.exit(1);
});
