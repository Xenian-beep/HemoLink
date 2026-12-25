/* ============================================================
   common.js — shared helpers for every HemoLink page.
   Load AFTER the Firebase compat SDKs and firebase-config.js.

   Everything lives on a single global object `DB` so page
   scripts stay tidy: DB.groupChip(), DB.timeAgo(), DB.db() …
   ============================================================ */

const DB = (() => {
  "use strict";

  /* -------- Firebase state helpers -------- */

  /** True once a real (non-placeholder) config has been pasted in. */
  function isConfigured() {
    return (
      typeof firebaseConfig !== "undefined" &&
      firebaseConfig.apiKey !== "REPLACE_ME" &&
      typeof firebase !== "undefined" &&
      firebase.apps &&
      firebase.apps.length > 0
    );
  }

  /** Firestore handle (null in demo mode — always check first). */
  function db() {
    return isConfigured() ? firebase.firestore() : null;
  }

  /** Auth handle (null in demo mode). */
  function auth() {
    return isConfigured() ? firebase.auth() : null;
  }

  /* -------- Escaping (never inject raw Firestore strings) -------- */

  function esc(s) {
    return String(s == null ? "" : s)
      .replace(/&/g, "&amp;")
      .replace(/</g, "&lt;")
      .replace(/>/g, "&gt;")
      .replace(/"/g, "&quot;")
      .replace(/'/g, "&#39;");
  }

  /* -------- Signature components -------- */

  const BLOOD_GROUPS = ["A+", "A-", "B+", "B-", "AB+", "AB-", "O+", "O-"];

  /**
   * Droplet "Group Chip" — filled crimson for positive groups,
   * outlined for negative (so O+ can never be misread as O−).
   * size: "sm" | "" (medium) | "lg"
   */
  function groupChip(bg, size) {
    const group = String(bg || "?");
    const neg = group.includes("-");
    const cls = ["gchip", neg ? "gchip-neg" : "gchip-pos", size ? "gchip-" + size : ""]
      .filter(Boolean)
      .join(" ");
    // Display with a proper minus sign; announce e.g. "B negative" to screen readers.
    const label = group.replace("-", "−");
    const spoken = group.replace("+", " positive").replace("-", " negative");
    return (
      '<span class="' + cls + '" role="img" aria-label="Blood group ' + esc(spoken) + '">' +
      "<span aria-hidden=\"true\">" + esc(label) + "</span></span>"
    );
  }

  /** Urgency badge, triple-encoded: color + icon + label. */
  function urgencyBadge(u) {
    const map = {
      emergency: { cls: "ub-emergency", icon: "⚠", label: "Emergency" },
      urgent: { cls: "ub-urgent", icon: "●", label: "Urgent" },
      normal: { cls: "ub-normal", icon: "○", label: "Normal" },
    };
    const m = map[u] || map.normal;
    return (
      '<span class="ubadge ' + m.cls + '"><span aria-hidden="true">' + m.icon +
      "</span>" + m.label + "</span>"
    );
  }

  /** Request status pill (open | matched | fulfilled | cancelled). */
  function statusBadge(s) {
    const known = ["open", "matched", "fulfilled", "cancelled"];
    const st = known.includes(s) ? s : "open";
    const label = st.charAt(0).toUpperCase() + st.slice(1);
    return '<span class="sbadge sb-' + st + '">' + label + "</span>";
  }

  /** "5 min ago" from a Firestore Timestamp, Date or millis. */
  function timeAgo(ts) {
    if (!ts) return "just now";
    let d;
    if (typeof ts.toDate === "function") d = ts.toDate(); // Firestore Timestamp
    else if (ts instanceof Date) d = ts;
    else d = new Date(ts);
    const s = Math.floor((Date.now() - d.getTime()) / 1000);
    if (s < 60) return "just now";
    if (s < 3600) return Math.floor(s / 60) + " min ago";
    if (s < 86400) return Math.floor(s / 3600) + " hr ago";
    if (s < 604800) return Math.floor(s / 86400) + " day" + (s < 172800 ? "" : "s") + " ago";
    return d.toLocaleDateString("en-GB", { day: "numeric", month: "short", year: "numeric" });
  }

  /** One request → card markup (used by index + requests pages). */
  function requestCard(id, r) {
    return (
      '<a class="card req-card" href="request.html?id=' + encodeURIComponent(id) + '">' +
      groupChip(r.bloodGroup) +
      '<div class="req-body">' +
      "<h3>" + esc(r.hospitalName || "Hospital not set") + "</h3>" +
      '<p class="req-meta">' + esc(r.area || "") +
      (r.patientCondition ? " · " + esc(r.patientCondition) : "") + "</p>" +
      '<div class="req-foot">' +
      urgencyBadge(r.urgency) +
      "<span>" + esc(String(r.unitsNeeded || 1)) + " unit" + ((r.unitsNeeded || 1) > 1 ? "s" : "") + "</span>" +
      "<span>" + timeAgo(r.createdAt) + "</span>" +
      "</div></div></a>"
    );
  }

  /* -------- Demo data (used when Firebase config is placeholder) -------- */

  const DEMO_REQUESTS = [
    { id: "demo1", requesterName: "Rahim", bloodGroup: "B-", hospitalName: "Dhaka Medical College Hospital", area: "Dhaka", patientCondition: "Surgery patient", unitsNeeded: 2, urgency: "emergency", status: "open", createdAt: new Date(Date.now() - 12 * 60000) },
    { id: "demo2", requesterName: "Fatema", bloodGroup: "O+", hospitalName: "Square Hospital", area: "Dhaka", patientCondition: "Thalassemia patient", unitsNeeded: 1, urgency: "urgent", status: "open", createdAt: new Date(Date.now() - 55 * 60000) },
    { id: "demo3", requesterName: "Karim", bloodGroup: "A+", hospitalName: "Chittagong Medical College Hospital", area: "Chattogram", patientCondition: "Accident victim", unitsNeeded: 3, urgency: "emergency", status: "open", createdAt: new Date(Date.now() - 2 * 3600000) },
    { id: "demo4", requesterName: "Nusrat", bloodGroup: "AB+", hospitalName: "United Hospital", area: "Dhaka", patientCondition: "Maternity case", unitsNeeded: 2, urgency: "normal", status: "open", createdAt: new Date(Date.now() - 5 * 3600000) },
    { id: "demo5", requesterName: "Sabbir", bloodGroup: "O-", hospitalName: "Rajshahi Medical College Hospital", area: "Rajshahi", patientCondition: "Dialysis patient", unitsNeeded: 1, urgency: "urgent", status: "open", createdAt: new Date(Date.now() - 8 * 3600000) },
    { id: "demo6", requesterName: "Mitu", bloodGroup: "B+", hospitalName: "Sylhet MAG Osmani Medical College Hospital", area: "Sylhet", patientCondition: "Cancer treatment", unitsNeeded: 2, urgency: "normal", status: "open", createdAt: new Date(Date.now() - 26 * 3600000) },
  ];

  /* Offline hospital directory — the full generated list from js/bd-data.js
     when that file is loaded, else this minimal built-in copy. Used as a
     fallback when Firestore is unreachable or the config is a placeholder. */
  const FALLBACK_HOSPITALS = (window.DB_DATA && window.DB_DATA.HOSPITALS) || [
    { id: "dmch", name: "Dhaka Medical College Hospital", district: "Dhaka", division: "Dhaka", type: "public", lat: 23.7257, lng: 90.3979, contact: "+88028626812", hasBloodBank: true },
    { id: "bsmmu", name: "Bangabandhu Sheikh Mujib Medical University (BSMMU)", district: "Dhaka", division: "Dhaka", type: "public", lat: 23.739, lng: 90.3944, contact: "+88029661051", hasBloodBank: true },
    { id: "square", name: "Square Hospital", district: "Dhaka", division: "Dhaka", type: "private", lat: 23.753, lng: 90.3835, contact: "+8801713377775", hasBloodBank: true },
    { id: "united", name: "United Hospital", district: "Dhaka", division: "Dhaka", type: "private", lat: 23.8028, lng: 90.4171, contact: "+880102", hasBloodBank: true },
    { id: "labaid", name: "Labaid Specialized Hospital", district: "Dhaka", division: "Dhaka", type: "private", lat: 23.7461, lng: 90.3792, contact: "+8801066", hasBloodBank: false },
    { id: "cmch", name: "Chittagong Medical College Hospital", district: "Chattogram", division: "Chattogram", type: "public", lat: 22.3607, lng: 91.8313, contact: "+880316", hasBloodBank: true },
    { id: "rmch", name: "Rajshahi Medical College Hospital", district: "Rajshahi", division: "Rajshahi", type: "public", lat: 24.3745, lng: 88.5972, contact: "+880721772150", hasBloodBank: true },
    { id: "smch", name: "Sylhet MAG Osmani Medical College Hospital", district: "Sylhet", division: "Sylhet", type: "public", lat: 24.9007, lng: 91.8687, contact: "+880821713667", hasBloodBank: true },
    { id: "kmch", name: "Khulna Medical College Hospital", district: "Khulna", division: "Khulna", type: "public", lat: 22.8098, lng: 89.554, contact: "+880417", hasBloodBank: true },
    { id: "bmch", name: "Sher-e-Bangla Medical College Hospital", district: "Barishal", division: "Barishal", type: "public", lat: 22.6954, lng: 90.3441, contact: "+880431", hasBloodBank: false },
    { id: "rpmch", name: "Rangpur Medical College Hospital", district: "Rangpur", division: "Rangpur", type: "public", lat: 25.736, lng: 89.2752, contact: "+880521", hasBloodBank: true },
    { id: "mmch", name: "Mymensingh Medical College Hospital", district: "Mymensingh", division: "Mymensingh", type: "public", lat: 24.7565, lng: 90.4072, contact: "+880912", hasBloodBank: true },
  ];

  /* -------- Phone normalisation (Bangladesh) --------
     Accepts "01712345678", "8801712345678", "+880 1712-345678" …
     Returns "+8801712345678" or null if it doesn't look valid. */
  function normalizeBdPhone(raw) {
    let p = String(raw || "").replace(/[\s\-()]/g, "");
    if (p.startsWith("+880")) p = p.slice(4);
    else if (p.startsWith("880")) p = p.slice(3);
    else if (p.startsWith("0")) p = p.slice(1);
    // Now expect a 10-digit local number starting with 1 (mobile).
    if (!/^1[3-9]\d{8}$/.test(p)) return null;
    return "+880" + p;
  }

  /* -------- Shared chrome: navbar / banner / footer --------
     Pages contain <header id="site-header">, <div id="site-banner">
     and <footer id="site-footer"> placeholders. `data-root` on <body>
     is "" for top-level pages, "../" inside /admin. `data-page`
     marks the active nav link. */

  function injectChrome() {
    const root = document.body.dataset.root || "";
    const page = document.body.dataset.page || "";

    const links = [
      { href: "index.html", key: "home", label: "Home" },
      { href: "requests.html", key: "requests", label: "Requests" },
      { href: "hospitals.html", key: "hospitals", label: "Hospitals" },
      { href: "donate.html", key: "donate", label: "Become a Donor" },
      { href: "create.html", key: "create", label: "Create Request", cta: true },
    ];

    const header = document.getElementById("site-header");
    if (header) {
      header.innerHTML =
        '<nav class="navbar" aria-label="Main navigation">' +
        '<div class="container navbar-inner">' +
        '<a class="nav-brand" href="' + root + 'index.html">' +
        '<img src="' + root + 'assets/hemolink-logo.png" alt="HemoLink logo">' +
        "<span>HemoLink<small class=\"bn\">রক্ত দিন, জীবন বাঁচান</small></span>" +
        "</a>" +
        '<button class="nav-toggle" aria-expanded="false" aria-controls="nav-links" aria-label="Toggle menu">☰</button>' +
        '<ul class="nav-links" id="nav-links">' +
        links
          .map(
            (l) =>
              "<li><a href=\"" + root + l.href + '"' +
              (l.key === page ? ' aria-current="page"' : "") +
              (l.cta ? ' class="nav-cta"' : "") +
              ">" + l.label + "</a></li>"
          )
          .join("") +
        "</ul></div></nav>";

      const toggle = header.querySelector(".nav-toggle");
      const list = header.querySelector(".nav-links");
      toggle.addEventListener("click", () => {
        const open = list.classList.toggle("open");
        toggle.setAttribute("aria-expanded", String(open));
      });
    }

    const footer = document.getElementById("site-footer");
    if (footer) {
      footer.innerHTML =
        '<div class="site-footer"><div class="container">' +
        '<div class="footer-inner">' +
        '<div class="footer-brand">' +
        '<img src="' + root + 'assets/hemolink-logo.png" alt="HemoLink logo">' +
        "<p><strong>HemoLink</strong>: smart blood donation and coordination.<br>" +
        '<span class="bn" lang="bn">রক্ত দিন, জীবন বাঁচান</span> — donate blood, save lives.</p>' +
        "</div>" +
        '<div class="footer-col"><h4>Pages</h4><ul>' +
        '<li><a href="' + root + 'index.html">Home</a></li>' +
        '<li><a href="' + root + 'requests.html">Live requests</a></li>' +
        '<li><a href="' + root + 'hospitals.html">Hospitals</a></li>' +
        '<li><a href="' + root + 'donate.html">Become a donor</a></li>' +
        '<li><a href="' + root + 'create.html">Create request</a></li>' +
        "</ul></div>" +
        '<div class="footer-col"><h4>System</h4><ul>' +
        '<li><a href="' + root + 'admin/index.html">Admin panel</a></li>' +
        '<li><a href="' + root + 'index.html#app">Get the app</a></li>' +
        '<li><a href="' + root + 'index.html#compat">Compatibility chart</a></li>' +
        "</ul></div>" +
        "</div>" +
        '<div class="footer-bottom">© ' + new Date().getFullYear() +
        " HemoLink · Team CodePulse. Based on HemoLink (MIT).</div>" +
        "</div></div>";
    }

    // Setup banner when Firebase config is still the placeholder.
    const bannerHost = document.getElementById("site-banner");
    if (bannerHost && !isConfigured() && !sessionStorage.getItem("db-banner-dismissed")) {
      bannerHost.innerHTML =
        '<div class="banner" role="status"><div class="container banner-inner">' +
        "<span>⚠ Website not yet connected to Firebase — showing demo data. " +
        "Paste your config into <code>js/firebase-config.js</code> to go live.</span>" +
        '<button aria-label="Dismiss notice">✕</button></div></div>';
      bannerHost.querySelector("button").addEventListener("click", () => {
        sessionStorage.setItem("db-banner-dismissed", "1");
        bannerHost.innerHTML = "";
      });
    }
  }

  document.addEventListener("DOMContentLoaded", injectChrome);

  /* -------- Blood compatibility --------
     Key = patient group, value = donor groups that are safe. Mirrors
     functions/lib/bloodCompatibility.js and the app's BloodCompatibility so
     the website never offers a donor a request their group cannot serve. */
  const CAN_RECEIVE_FROM = {
    "O-":  ["O-"],
    "O+":  ["O-", "O+"],
    "A-":  ["O-", "A-"],
    "A+":  ["O-", "O+", "A-", "A+"],
    "B-":  ["O-", "B-"],
    "B+":  ["O-", "O+", "B-", "B+"],
    "AB-": ["O-", "A-", "B-", "AB-"],
    "AB+": ["O-", "O+", "A-", "A+", "B-", "B+", "AB-", "AB+"],
  };
  function canDonate(donorGroup, patientGroup) {
    const safe = CAN_RECEIVE_FROM[patientGroup];
    return !!safe && safe.indexOf(donorGroup) !== -1;
  }

  /* -------- public API -------- */
  return {
    isConfigured, db, auth, esc,
    BLOOD_GROUPS, groupChip, urgencyBadge, statusBadge, timeAgo, requestCard,
    DEMO_REQUESTS, FALLBACK_HOSPITALS, normalizeBdPhone,
    CAN_RECEIVE_FROM, canDonate,
  };
})();
