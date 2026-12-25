// Creates the Firebase project and connects the app and website to it.
// Run from the project root after `firebase login`:  node scripts/firebase_setup.js [project-id]
const { execSync } = require("child_process");
const fs = require("fs");

const DEFAULT_ID = "hemolink-codepulse";
const id = process.argv[2] || DEFAULT_ID;
if (!/^[a-z][a-z0-9-]{4,28}[a-z0-9]$/.test(id)) throw new Error("Invalid project id: " + id);

const run = (cmd, cwd) => execSync(cmd, { cwd, stdio: "inherit" });
const json = (cmd) => JSON.parse(execSync(cmd + " --json", { encoding: "utf8" })).result;
const attempt = (label, fn) => {
  try { fn(); } catch (e) { console.warn(`\n!! ${label} failed. Check the message above, then continue by hand.`); }
};

try {
  run(`firebase projects:create ${id} --display-name HemoLink`);
} catch (e) {
  console.warn("Could not create the project. Continuing only if you already own it.");
  if (!json("firebase projects:list").some((p) => p.projectId === id)) process.exit(1);
}

if (id !== DEFAULT_ID) {
  for (const f of [".firebaserc", "firebase.json", ".github/workflows/ci.yml", "storage.rules",
    "scripts/seed_emulator.js", "scripts/test_functions_emulator.js", "tests/package.json", "tests/rules.test.mjs"]) {
    fs.writeFileSync(f, fs.readFileSync(f, "utf8").split(DEFAULT_ID).join(id));
  }
}

attempt("Firestore database", () =>
  run(`firebase firestore:databases:create "(default)" --location=nam5 --project ${id}`));
attempt("Flutter configuration", () =>
  run(`flutterfire configure --project=${id} --platforms=android,ios --android-package-name=com.codepulse.hemolink --ios-bundle-id=com.codepulse.hemolink --yes`, "app"));
attempt("Website configuration", () => {
  let web = json(`firebase apps:list WEB --project ${id}`)[0];
  if (!web) web = json(`firebase apps:create WEB "HemoLink Web" --project ${id}`);
  const cfg = json(`firebase apps:sdkconfig WEB ${web.appId} --project ${id}`).sdkConfig;
  const template = fs.readFileSync("website/js/firebase-config.example.js", "utf8");
  fs.writeFileSync("website/js/firebase-config.js",
    template.replace(/const firebaseConfig = \{[\s\S]*?\};/, `const firebaseConfig = ${JSON.stringify(cfg, null, 2)};`));
});
attempt("Rules and website deploy", () =>
  run(`firebase deploy --only firestore,hosting --project ${id}`));
console.log("\nNow do the console steps in SETUP.md.");
