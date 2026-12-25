/**
 * Smoke-test the callable functions against the LOCAL emulators.
 * Signs in as the seeded test user, then calls askAssistant and
 * sendEmergencyBlast the same way the app would.
 *
 *   node scripts/test_functions_emulator.js
 */

process.env.FIRESTORE_EMULATOR_HOST =
  process.env.FIRESTORE_EMULATOR_HOST || "localhost:8080";
process.env.FIREBASE_AUTH_EMULATOR_HOST =
  process.env.FIREBASE_AUTH_EMULATOR_HOST || "localhost:9099";

const path = require("path");
const admin = require(path.join(__dirname, "..", "functions", "node_modules", "firebase-admin"));

admin.initializeApp({ projectId: "hemolink-codepulse" });

const AUTH = "http://localhost:9099/identitytoolkit.googleapis.com/v1";
const FNS = "http://localhost:5001/hemolink-codepulse/us-central1";

async function idTokenFor(phone) {
  const user = await admin.auth().getUserByPhoneNumber(phone);
  const custom = await admin.auth().createCustomToken(user.uid);
  const res = await fetch(`${AUTH}/accounts:signInWithCustomToken?key=fake-api-key`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ token: custom, returnSecureToken: true }),
  });
  const body = await res.json();
  if (!body.idToken) throw new Error("No idToken: " + JSON.stringify(body));
  return { idToken: body.idToken, uid: user.uid };
}

async function callable(name, data, idToken) {
  const res = await fetch(`${FNS}/${name}`, {
    method: "POST",
    headers: {
      "Content-Type": "application/json",
      Authorization: `Bearer ${idToken}`,
    },
    body: JSON.stringify({ data }),
  });
  return res.json();
}

(async () => {
  const { idToken } = await idTokenFor("+8801712345678");
  console.log("Signed in as +8801712345678 via auth emulator.");

  const ask = await callable(
    "askAssistant",
    { question: "Who can donate to an A+ patient?" },
    idToken
  );
  console.log("\naskAssistant →", JSON.stringify(ask, null, 2).slice(0, 800));

  const blast = await callable("sendEmergencyBlast", { requestId: "demo-request-1" }, idToken);
  console.log("\nsendEmergencyBlast →", JSON.stringify(blast, null, 2).slice(0, 400));

  process.exit(0);
})().catch((e) => {
  console.error("Test failed:", e);
  process.exit(1);
});
