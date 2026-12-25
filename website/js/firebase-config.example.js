/* ============================================================
   Firebase configuration — HemoLink (TEMPLATE)
   ------------------------------------------------------------
   Copy this file to website/js/firebase-config.js (git-ignored) and paste
   the web-app config from:
     Firebase console → Project settings → Your apps → Web app → SDK setup
   The values are public client identifiers; access control is enforced
   by firestore.rules, not by hiding this config.
   ============================================================ */

const firebaseConfig = {
  apiKey: "REPLACE_ME",
  authDomain: "your-project-id.firebaseapp.com",
  projectId: "your-project-id",
  storageBucket: "your-project-id.firebasestorage.app",
  messagingSenderId: "000000000000",
  appId: "1:000000000000:web:0000000000000000000000",
};

/* Initialise Firebase only when a real config has been pasted in.
   (Initialising with a fake key would make every SDK call throw.) */
if (firebaseConfig.apiKey !== "REPLACE_ME" && typeof firebase !== "undefined") {
  firebase.initializeApp(firebaseConfig);

  /* When served by `firebase emulators:start` (localhost), talk to the local
     Auth/Firestore emulators instead of production. */
  if (location.hostname === "localhost" || location.hostname === "127.0.0.1") {
    if (typeof firebase.auth === "function") {
      firebase.auth().useEmulator("http://" + location.hostname + ":9099", {
        disableWarnings: true,
      });
    }
    if (typeof firebase.firestore === "function") {
      firebase.firestore().useEmulator(location.hostname, 8080);
    }
  }
}
