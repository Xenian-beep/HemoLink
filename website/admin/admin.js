/* ============================================================
   admin.js — HemoLink admin panel logic.

   ACCESS MODEL
   ------------
   After phone sign-in, this panel checks that a document exists
   at admins/{uid}. Create one manually in the Firebase console
   (any content, e.g. { role: "admin" }) for each admin's auth UID.

   firestore.rules already grants everything this panel needs via
   its isAdmin() helper: reading admins/{uid}, setting verifiedBadge /
   verificationSubmitted on users, updating request status, and
   writing/deleting hospitals.
   ============================================================ */

(function () {
  "use strict";

  /* ---------- tiny DOM helpers ---------- */
  const $ = (id) => document.getElementById(id);
  const msg = $("msg");
  function say(kind, text) {
    msg.innerHTML = text
      ? '<div class="alert alert-' + kind + '">' + DB.esc(text) + "</div>"
      : "";
  }
  function showScreen(which) {
    ["admin-auth", "admin-denied", "admin-app"].forEach((s) =>
      $(s).classList.toggle("hidden", s !== which)
    );
  }

  /* ---------- tabs ---------- */
  const tabButtons = document.querySelectorAll(".admin-tabs [role=tab]");
  tabButtons.forEach((btn) => {
    btn.addEventListener("click", () => {
      tabButtons.forEach((b) => {
        const active = b === btn;
        b.classList.toggle("active", active);
        b.setAttribute("aria-selected", String(active));
        $(b.dataset.tab).classList.toggle("hidden", !active);
      });
    });
  });

  /* ============================================================
     DEMO MODE — placeholder Firebase config. Render the layout
     with sample data so it can be reviewed; all writes disabled.
     ============================================================ */
  if (!DB.isConfigured()) {
    showScreen("admin-app");
    $("admin-phone").textContent = "demo mode";
    $("admin-signout").disabled = true;

    $("m-users").textContent = "128";
    $("m-verified").textContent = "54";
    $("m-open").textContent = "6";
    $("m-fulfilled").textContent = "87";
    $("m-rate").textContent = "82%";

    $("dash-recent").innerHTML = DB.DEMO_REQUESTS.map((r) =>
      "<tr><td>" + DB.esc(r.bloodGroup) + "</td><td>" + DB.esc(r.hospitalName) +
      "</td><td>" + DB.esc(r.area) + "</td><td>" + DB.urgencyBadge(r.urgency) +
      "</td><td>" + DB.statusBadge(r.status) + "</td><td>" + DB.timeAgo(r.createdAt) + "</td></tr>"
    ).join("");

    $("verify-body").innerHTML =
      '<tr><td>Demo Donor</td><td>+8801XXXXXXXXX</td><td>B+</td><td>Dhaka</td>' +
      '<td><button class="btn btn-teal btn-sm" disabled>Approve</button> ' +
      '<button class="btn btn-outline btn-sm" disabled>Reject</button></td></tr>';

    $("req-body").innerHTML = DB.DEMO_REQUESTS.map((r) =>
      "<tr><td>" + DB.esc(r.bloodGroup) + "</td><td>" + DB.esc(r.hospitalName) +
      "</td><td>" + DB.esc(r.area) + "</td><td>" + DB.esc(r.requesterName) +
      "</td><td>" + DB.urgencyBadge(r.urgency) + "</td><td>" + DB.statusBadge(r.status) +
      "</td><td>" + DB.timeAgo(r.createdAt) +
      '</td><td><button class="btn btn-teal btn-sm" disabled>Fulfilled</button> ' +
      '<button class="btn btn-outline btn-sm" disabled>Cancel</button></td></tr>'
    ).join("");

    $("bank-body").innerHTML = '<tr><td colspan="6" class="muted">Demo mode: no blood banks.</td></tr>';

    $("hosp-body").innerHTML = DB.FALLBACK_HOSPITALS.map((h) =>
      "<tr><td>" + DB.esc(h.name) + "</td><td>" + DB.esc(h.district) +
      "</td><td>" + DB.esc(h.division) + "</td><td>" + DB.esc(h.type) +
      "</td><td>" + (h.hasBloodBank ? '<span class="yes">✓</span>' : "—") +
      "</td><td>" + DB.esc(h.contact) +
      '</td><td><button class="btn btn-ghost btn-sm" disabled>Delete</button></td></tr>'
    ).join("");

    $("hospital-form").addEventListener("submit", (e) => {
      e.preventDefault();
      say("info", "Demo mode — connect Firebase in js/firebase-config.js to enable writes.");
    });
    return;
  }

  /* ============================================================
     LIVE MODE
     ============================================================ */
  const auth = DB.auth();
  const db = DB.db();

  let confirmationResult = null;
  let recaptcha = null;

  function getRecaptcha() {
    if (!recaptcha) {
      recaptcha = new firebase.auth.RecaptchaVerifier("recaptcha-container", { size: "invisible" });
    }
    return recaptcha;
  }

  /* ---------- phone sign-in ---------- */
  $("phone-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const phone = DB.normalizeBdPhone($("phone").value);
    if (!phone) { say("error", "Enter a valid Bangladeshi mobile number."); return; }
    say("", "");
    const btn = $("send-otp");
    btn.disabled = true; btn.textContent = "Sending…";
    auth.signInWithPhoneNumber(phone, getRecaptcha())
      .then((result) => {
        confirmationResult = result;
        $("otp-phone-label").textContent = phone;
        $("phone-form").classList.add("hidden");
        $("otp-form").classList.remove("hidden");
        $("otp").focus();
      })
      .catch((err) => {
        console.warn("OTP send failed:", err);
        say("error", "Could not send the code (" + err.code + ").");
        if (recaptcha) { recaptcha.clear(); recaptcha = null; }
      })
      .finally(() => { btn.disabled = false; btn.textContent = "Send code"; });
  });

  $("otp-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const code = $("otp").value.trim();
    if (!/^\d{6}$/.test(code)) { say("error", "Enter the 6-digit code."); return; }
    confirmationResult.confirm(code)
      .then(() => say("", ""))
      .catch(() => say("error", "Wrong or expired code — try again."));
  });

  $("change-phone").addEventListener("click", () => {
    $("otp-form").classList.add("hidden");
    $("phone-form").classList.remove("hidden");
  });
  $("denied-signout").addEventListener("click", () => auth.signOut());
  $("admin-signout").addEventListener("click", () => auth.signOut());

  /* ---------- gatekeeper: admins/{uid} must exist ---------- */
  auth.onAuthStateChanged((user) => {
    if (!user) { showScreen("admin-auth"); return; }
    db.collection("admins").doc(user.uid).get()
      .then((doc) => {
        if (doc.exists) {
          $("admin-phone").textContent = user.phoneNumber || user.uid;
          showScreen("admin-app");
          loadDashboard();
          loadVerificationQueue();
          loadRequests();
          loadHospitals();
          loadBloodBanks();
        } else {
          $("denied-phone").textContent = user.phoneNumber || user.uid;
          showScreen("admin-denied");
        }
      })
      .catch((err) => {
        // permission-denied here means firestore.rules don't yet allow
        // an admin to read their own admins/{uid} doc — see file header.
        console.warn("Admin check failed:", err);
        $("denied-phone").textContent = (user.phoneNumber || "") + " (rules blocked the admin check)";
        showScreen("admin-denied");
      });
  });

  /* ---------- Blood bank approval ---------- */
  let stopBanks = null;

  function loadBloodBanks() {
    if (stopBanks) stopBanks();
    // Live, so a new registration appears without reloading. Pending first.
    stopBanks = db.collection("bloodBanks").limit(200).onSnapshot((snap) => {
      const rank = { pending: 0, approved: 1, rejected: 2 };
      const docs = snap.docs.slice().sort((a, b) => rank[a.data().status] - rank[b.data().status]);
      const button = (status, label, style) =>
        '<button class="btn ' + style + ' btn-sm" data-status="' + status + '">' + label + "</button> ";
      $("bank-body").innerHTML = docs.length === 0
        ? '<tr><td colspan="6" class="muted">No registrations yet.</td></tr>'
        : docs.map((d) => {
            const b = d.data();
            return '<tr data-id="' + DB.esc(d.id) + '"><td>' + DB.esc(b.name) + "</td><td>" +
              DB.esc(b.phone) + "</td><td>" + DB.esc(b.address) + "</td><td>" + DB.esc(b.district) +
              "</td><td>" + DB.esc(b.status) + "</td><td>" +
              (b.status !== "approved" ? button("approved", "✓ Approve", "btn-teal") : "") +
              (b.status !== "rejected" ? button("rejected", "Reject", "btn-outline") : "") +
              "</td></tr>";
          }).join("");
    }, (err) => {
      console.warn(err);
      $("bank-body").innerHTML = '<tr><td colspan="6" class="muted">Could not load (check rules).</td></tr>';
    });
  }

  $("bank-body").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-status]");
    if (!btn || !DB.isConfigured()) return;
    const id = btn.closest("tr").dataset.id;
    btn.disabled = true;
    db.collection("bloodBanks").doc(id).update({ status: btn.dataset.status })
      .catch((err) => {
        btn.disabled = false;
        say("error", "Update blocked (" + err.code + "). Deploy the latest firestore.rules.");
      });
  });

  /* ---------- Tab 1: dashboard ---------- */
  function countQuery(query) {
    // Aggregate count where supported; capped fallback otherwise.
    return typeof query.count === "function"
      ? query.count().get().then((s) => s.data().count)
      : query.limit(1000).get().then((s) => s.size);
  }

  function loadDashboard() {
    const jobs = [
      ["m-users", countQuery(db.collection("users"))],
      ["m-verified", countQuery(db.collection("users").where("verifiedBadge", "==", true))],
      ["m-open", countQuery(db.collection("requests").where("status", "==", "open"))],
      ["m-fulfilled", countQuery(db.collection("requests").where("status", "==", "fulfilled"))],
    ];
    const results = {};
    Promise.all(jobs.map(([id, p]) =>
      p.then((n) => { results[id] = n; $(id).textContent = n.toLocaleString(); })
       .catch(() => { $(id).textContent = "—"; })
    )).then(() => {
      // Fulfillment rate = fulfilled / (fulfilled + open + everything else counted)
      return countQuery(db.collection("requests")).then((total) => {
        const f = results["m-fulfilled"];
        $("m-rate").textContent = total > 0 && f != null ? Math.round((f / total) * 100) + "%" : "—";
      }).catch(() => { $("m-rate").textContent = "—"; });
    });

    db.collection("requests").orderBy("createdAt", "desc").limit(10).get()
      .then((snap) => {
        $("dash-recent").innerHTML = snap.empty
          ? '<tr><td colspan="6" class="muted">No requests yet.</td></tr>'
          : snap.docs.map((d) => {
              const r = d.data();
              return "<tr><td><strong>" + DB.esc(r.bloodGroup) + "</strong></td><td>" +
                DB.esc(r.hospitalName) + "</td><td>" + DB.esc(r.area) + "</td><td>" +
                DB.urgencyBadge(r.urgency) + "</td><td>" + DB.statusBadge(r.status) +
                "</td><td>" + DB.timeAgo(r.createdAt) + "</td></tr>";
            }).join("");
      })
      .catch((err) => {
        console.warn(err);
        $("dash-recent").innerHTML = '<tr><td colspan="6" class="muted">Could not load (check rules).</td></tr>';
      });
  }

  /* ---------- Tab 2: verification queue ---------- */
  function loadVerificationQueue() {
    // Two equality filters — served by Firestore's automatic index merging.
    db.collection("users")
      .where("verificationSubmitted", "==", true)
      .where("verifiedBadge", "==", false)
      .limit(100).get()
      .then((snap) => {
        if (snap.empty) {
          $("verify-body").innerHTML = '<tr><td colspan="5" class="muted">Queue is empty 🎉</td></tr>';
          return;
        }
        $("verify-body").innerHTML = snap.docs.map((d) => {
          const u = d.data();
          return "<tr data-uid=\"" + DB.esc(d.id) + "\"><td>" + DB.esc(u.name || "—") +
            "</td><td>" + DB.esc(u.phone || "—") + "</td><td><strong>" + DB.esc(u.bloodGroup || "—") +
            "</strong></td><td>" + DB.esc(u.area || "—") + "</td><td>" +
            '<button class="btn btn-teal btn-sm" data-act="approve">✓ Approve</button> ' +
            '<button class="btn btn-outline btn-sm" data-act="reject">✕ Reject</button></td></tr>';
        }).join("");
      })
      .catch((err) => {
        console.warn(err);
        $("verify-body").innerHTML = '<tr><td colspan="5" class="muted">Could not load queue (rules must allow admin reads of users).</td></tr>';
      });
  }

  // Event delegation for approve/reject.
  $("verify-body").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-act]");
    if (!btn) return;
    const uid = btn.closest("tr").dataset.uid;
    const update = btn.dataset.act === "approve"
      ? { verifiedBadge: true, verificationSubmitted: false } // approve → badge granted
      : { verificationSubmitted: false };                     // reject → back out of queue
    btn.disabled = true;
    db.collection("users").doc(uid).update(update)
      .then(() => { say("ok", btn.dataset.act === "approve" ? "Donor verified." : "Submission rejected."); loadVerificationQueue(); })
      .catch((err) => {
        btn.disabled = false;
        console.warn(err);
        say("error", "Update blocked (" + err.code + "). firestore.rules must let admins change verifiedBadge / verificationSubmitted.");
      });
  });

  /* ---------- Tab 3: requests review ---------- */
  let requestRows = []; // cached for the status filter

  function loadRequests() {
    db.collection("requests").orderBy("createdAt", "desc").limit(200).get()
      .then((snap) => {
        requestRows = snap.docs.map((d) => ({ id: d.id, data: d.data() }));
        renderRequests();
      })
      .catch((err) => {
        console.warn(err);
        $("req-body").innerHTML = '<tr><td colspan="8" class="muted">Could not load requests.</td></tr>';
      });
  }

  function renderRequests() {
    const f = $("req-status-filter").value;
    const rows = requestRows.filter((r) => !f || r.data.status === f);
    if (rows.length === 0) {
      $("req-body").innerHTML = '<tr><td colspan="8" class="muted">No requests.</td></tr>';
      return;
    }
    $("req-body").innerHTML = rows.map((r) => {
      const d = r.data;
      const closable = d.status === "open" || d.status === "matched";
      return "<tr data-id=\"" + DB.esc(r.id) + "\"><td><strong>" + DB.esc(d.bloodGroup) +
        "</strong></td><td>" + DB.esc(d.hospitalName) + "</td><td>" + DB.esc(d.area) +
        "</td><td>" + DB.esc(d.requesterName || "—") + "</td><td>" + DB.urgencyBadge(d.urgency) +
        "</td><td>" + DB.statusBadge(d.status) + "</td><td>" + DB.timeAgo(d.createdAt) + "</td><td>" +
        (closable
          ? '<button class="btn btn-teal btn-sm" data-act="fulfilled">✓ Fulfilled</button> ' +
            '<button class="btn btn-outline btn-sm" data-act="cancelled">✕ Cancel</button>'
          : "") +
        "</td></tr>";
    }).join("");
  }

  $("req-status-filter").addEventListener("change", renderRequests);

  $("req-body").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-act]");
    if (!btn) return;
    const id = btn.closest("tr").dataset.id;
    btn.disabled = true;
    db.collection("requests").doc(id).update({ status: btn.dataset.act })
      .then(() => { say("ok", "Request marked " + btn.dataset.act + "."); loadRequests(); })
      .catch((err) => {
        btn.disabled = false;
        console.warn(err);
        say("error", "Update blocked (" + err.code + "). Rules must let admins update any request.");
      });
  });

  /* ---------- Tab 4: hospitals ---------- */
  function loadHospitals() {
    db.collection("hospitals").orderBy("name").get()
      .then((snap) => {
        if (snap.empty) {
          $("hosp-body").innerHTML = '<tr><td colspan="7" class="muted">No hospitals yet — add the first one above.</td></tr>';
          return;
        }
        $("hosp-body").innerHTML = snap.docs.map((d) => {
          const h = d.data();
          return "<tr data-id=\"" + DB.esc(d.id) + "\"><td>" + DB.esc(h.name) + "</td><td>" +
            DB.esc(h.district) + "</td><td>" + DB.esc(h.division) + "</td><td>" + DB.esc(h.type) +
            "</td><td>" + (h.hasBloodBank ? '<span class="yes">✓</span>' : "—") + "</td><td>" +
            DB.esc(h.contact || "—") +
            '</td><td><button class="btn btn-ghost btn-sm" data-act="delete">🗑 Delete</button></td></tr>';
        }).join("");
      })
      .catch((err) => {
        console.warn(err);
        $("hosp-body").innerHTML = '<tr><td colspan="7" class="muted">Could not load hospitals.</td></tr>';
      });
  }

  $("hospital-form").addEventListener("submit", (e) => {
    e.preventDefault();
    const name = $("h-name").value.trim();
    const district = $("h-district").value.trim();
    if (!name || !district) { say("error", "Hospital name and district are required."); return; }

    const lat = parseFloat($("h-lat").value);
    const lng = parseFloat($("h-lng").value);
    const doc = {
      name: name,
      district: district,
      division: $("h-division").value,
      type: $("h-type").value,                    // 'public' | 'private'
      contact: $("h-contact").value.trim(),
      hasBloodBank: $("h-bloodbank").checked,
    };
    if (!isNaN(lat)) doc.lat = lat;
    if (!isNaN(lng)) doc.lng = lng;

    db.collection("hospitals").add(doc)
      .then(() => { say("ok", "Hospital added."); e.target.reset(); loadHospitals(); })
      .catch((err) => {
        console.warn(err);
        say("error", "Write blocked (" + err.code + "). Rules must allow admins to write hospitals.");
      });
  });

  /* One-click seed: writes the full bundled directory (js/bd-data.js,
     ~106 hospitals covering all 64 districts) into Firestore. Uses each
     hospital's stable id, so re-running just refreshes the same docs. */
  $("hosp-import").addEventListener("click", () => {
    const list = (window.DB_DATA && window.DB_DATA.HOSPITALS) || [];
    if (!list.length) { say("error", "Bundled hospital list not loaded."); return; }
    if (!confirm("Import/refresh all " + list.length + " bundled hospitals into the live directory?")) return;
    const btn = $("hosp-import");
    btn.disabled = true; btn.textContent = "Importing…";
    const batch = db.batch();
    list.forEach((h) => {
      const doc = Object.assign({}, h);
      delete doc.id;
      batch.set(db.collection("hospitals").doc(h.id), doc);
    });
    batch.commit()
      .then(() => { say("ok", list.length + " hospitals imported."); loadHospitals(); })
      .catch((err) => {
        console.warn(err);
        say("error", "Import blocked (" + err.code + "). Rules must allow admins to write hospitals.");
      })
      .finally(() => { btn.disabled = false; btn.textContent = "⬇ Import full directory"; });
  });

  $("hosp-body").addEventListener("click", (e) => {
    const btn = e.target.closest("button[data-act=delete]");
    if (!btn) return;
    const row = btn.closest("tr");
    if (!confirm("Delete this hospital from the directory?")) return;
    btn.disabled = true;
    db.collection("hospitals").doc(row.dataset.id).delete()
      .then(() => { say("ok", "Hospital deleted."); loadHospitals(); })
      .catch((err) => {
        btn.disabled = false;
        console.warn(err);
        say("error", "Delete blocked (" + err.code + "). Rules must allow admins to delete hospitals.");
      });
  });
})();
