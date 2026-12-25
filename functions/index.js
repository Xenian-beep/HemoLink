/**
 * Cloud Functions for HemoLink — Blood Donation.
 *
 * Server-side responsibilities (never trust the client):
 *   1. matchDonorsOnRequest — on new request, alert compatible+nearby available
 *      donors via FCM (per-donor daily throttle).
 *   2. notifyOnResponse     — when a donor accepts, notify the requester.
 *   3. sendEmergencyBlast   — FREE high-priority re-alert, rate-limited per
 *      request (money is never attached to a request — docs 01/08).
 *   4. verifyPayment        — verify a voluntary bKash/Nagad PLATFORM-FUND
 *      contribution (transparency ledger). Never grants request privileges.
 *   5. askAssistant         — RAG assistant (docs 09): Firestore vector search
 *      over the knowledge base + Claude API answer with sources.
 *   6. seedKnowledgeBase    — admin-only: embed KB chunks into kb_chunks.
 */

const { onDocumentCreated, onDocumentWritten } = require('firebase-functions/v2/firestore');
const { onCall, HttpsError } = require('firebase-functions/v2/https');
const { defineSecret } = require('firebase-functions/params');
const admin = require('firebase-admin');
const { FieldValue } = require('firebase-admin/firestore');
const { eligibleDonorGroups } = require('./lib/bloodCompatibility');
const { KB_CHUNKS } = require('./lib/knowledgeBase');
const geo = require('./lib/geo');
const channels = require('./lib/channels');

admin.initializeApp();
const db = admin.firestore();
const messaging = admin.messaging();

// ---- Secrets (set with: firebase functions:secrets:set NAME) ----
const ANTHROPIC_API_KEY = defineSecret('ANTHROPIC_API_KEY');
const VOYAGE_API_KEY = defineSecret('VOYAGE_API_KEY');

// ---- Config knobs ----
const MAX_ALERTS_PER_DONOR_PER_DAY = 5;   // spam guard
const MATCH_LIMIT = 100;                  // cap fan-out per request
const MAX_BLASTS_PER_REQUEST = 3;         // free re-alerts per request
const BLAST_COOLDOWN_MINUTES = 15;        // between re-alerts
const ASSISTANT_DAILY_LIMIT = 20;         // questions per user per day
const KB_TOP_K = 4;                       // chunks retrieved per question
const MISSCALL_COST_BDT = 1.5;            // telecom cost per donor reached
const MISSCALL_MIN_DONORS = 5;            // don't sell an escalation that reaches nobody

/**
 * Optional paid-channel credentials live in a single server-only document
 * (config/channels), NOT in Secret Manager.
 *
 * Tradeoff, stated plainly: Secret Manager is the stronger store, but every
 * secret declared with defineSecret must exist before `firebase deploy`
 * succeeds — so declaring six optional providers would break deploys for
 * anyone who has configured none of them. firestore.rules denies this document
 * to every client, so it is reachable only by server code. If you later commit
 * to a provider, move that key to Secret Manager and read it here instead.
 */
async function channelConfig() {
  const snap = await db.doc('config/channels').get();
  return snap.exists ? (snap.data() || {}) : {};
}

/** Feature switches (config/features). Everything paid defaults to OFF. */
async function featureFlags() {
  const snap = await db.doc('config/features').get();
  const d = snap.exists ? (snap.data() || {}) : {};
  return {
    smsAlerts: !!d.smsAlerts,
    whatsappAlerts: !!d.whatsappAlerts,
    missCallEscalation: !!d.missCallEscalation,
  };
}

/**
 * Select donors for a request.
 *
 * Preferred path is geographic: geohash range queries around the request's
 * coordinates, widened through RADIUS_TIERS_KM until enough donors appear, then
 * refined with a true great-circle distance. Requests or donors without
 * coordinates fall back to district equality, so profiles that predate location
 * capture still match rather than silently dropping out of the registry.
 *
 * Returns { docs, radiusKm, mode } — mode is 'geo' or 'district'.
 */
async function selectDonors(req) {
  const donorGroups = eligibleDonorGroups(req.bloodGroup);
  if (donorGroups.length === 0) {
    return { docs: [], radiusKm: null, mode: 'unknown-group' };
  }

  const base = db.collection('users')
    .where('bloodGroup', 'in', donorGroups)
    .where('isAvailable', '==', true);

  if (geo.toLatLng(req.location)) {
    const result = await geo.findNearbyDonors(base, req.location, MATCH_LIMIT);
    // A geo-located request with zero nearby donors still deserves the district
    // net — better an imprecise alert than none at all.
    if (result.docs.length > 0) return result;
  }

  let query = base;
  if (req.area) query = query.where('area', '==', req.area);
  const snap = await query.limit(MATCH_LIMIT).get();
  return { docs: snap.docs, radiusKm: null, mode: 'district' };
}

/**
 * Fan an alert out across every channel each donor has opted into.
 * Push is free and always attempted; SMS/WhatsApp run only when both the
 * feature flag and provider credentials are present.
 */
async function fanOutAlert(donorDocs, { title, body, data, priorityHigh }) {
  const flags = await featureFlags();
  const cfg = await channelConfig();

  const pushTokens = [];
  const smsNumbers = [];
  const waNumbers = [];

  for (const doc of donorDocs) {
    const d = doc.data();
    if (d.fcmToken && channels.donorAccepts(d, 'push')) pushTokens.push(d.fcmToken);
    if (flags.smsAlerts && d.phone && channels.donorAccepts(d, 'sms')) smsNumbers.push(d.phone);
    if (flags.whatsappAlerts && d.phone && channels.donorAccepts(d, 'whatsapp')) waNumbers.push(d.phone);
  }

  const results = { push: 0, sms: 0, whatsapp: 0 };

  if (pushTokens.length > 0) {
    const resp = await messaging.sendEachForMulticast({
      notification: { title, body },
      data,
      ...(priorityHigh ? { android: { priority: 'high' } } : {}),
      tokens: pushTokens,
    });
    results.push = resp.successCount;
  }

  if (smsNumbers.length > 0) {
    const r = await channels.sendSms(
      { apiKey: cfg.smsApiKey, senderId: cfg.smsSenderId },
      smsNumbers,
      `${title}. ${body}`.slice(0, 300));
    results.sms = r.sent || 0;
    if (r.skipped) results.smsSkipped = r.skipped;
  }

  if (waNumbers.length > 0) {
    const r = await channels.sendWhatsApp(
      {
        token: cfg.whatsappToken,
        phoneNumberId: cfg.whatsappPhoneNumberId,
        templateName: cfg.whatsappTemplateName,
        languageCode: cfg.whatsappLanguageCode,
      },
      waNumbers,
      [data.bloodGroup || '', data.hospitalName || '', data.requestUrl || '']);
    results.whatsapp = r.sent || 0;
    if (r.skipped) results.whatsappSkipped = r.skipped;
  }

  return results;
}

/**
 * 1) On new request → notify compatible, available donors.
 */
exports.matchDonorsOnRequest = onDocumentCreated('requests/{requestId}', async (event) => {
  const snap = event.data;
  if (!snap) return;
  // A request created and deleted in quick succession still delivers its
  // create event, but by then the snapshot carries no data. Reading through
  // it throws, and an unhandled throw kills the whole runtime — taking the
  // NEXT request's alert down with it. Bail out quietly instead.
  const req = snap.data();
  if (!req) return;

  if (eligibleDonorGroups(req.bloodGroup).length === 0) {
    console.warn('Unknown blood group on request', req.bloodGroup);
    return;
  }

  // Stamp the request's geohash so later re-alerts reuse the same geo query.
  const requestGeohash = geo.geohashFor(req.location);
  if (requestGeohash && req.geohash !== requestGeohash) {
    await snap.ref.set({ geohash: requestGeohash }, { merge: true });
  }

  const selection = await selectDonors(req);

  const today = todayKey();
  const alertable = [];
  const notifWrites = [];
  let matched = 0; // compatible + available donors found, reachable or not

  for (const doc of selection.docs) {
    const donor = doc.data();
    if (doc.id === req.requesterId) continue;      // don't alert the requester
    matched++;
    if (await isThrottled(doc.id, today)) continue; // per-donor daily cap

    alertable.push(doc);
    notifWrites.push({ userId: doc.id });
  }

  // Record what actually happened. The requester is otherwise told "donors are
  // being alerted" no matter what, which is false whenever the matched donors
  // have no device token (e.g. everyone who joined via the website). Writing
  // the real numbers lets the UI say how many were actually reached.
  const recordOutcome = (results) => snap.ref.set({
    matchedCount: matched,
    alertedCount: (results.push || 0) + (results.sms || 0) + (results.whatsapp || 0),
    alertBreakdown: {
      push: results.push || 0,
      sms: results.sms || 0,
      whatsapp: results.whatsapp || 0,
    },
    matchRadiusKm: selection.radiusKm || null,
    matchMode: selection.mode,
    matchedAt: FieldValue.serverTimestamp(),
  }, { merge: true });

  if (alertable.length === 0) {
    console.log(
      `No reachable donors for request ${event.params.requestId} ` +
      `(${matched} matched, all throttled or unreachable; mode=${selection.mode})`);
    await recordOutcome({});
    return;
  }

  const results = await fanOutAlert(alertable, {
    title: `Urgent: ${req.bloodGroup} blood needed`,
    body: `${req.patientCondition || 'A patient'} needs help nearby. Tap to respond.`,
    data: {
      requestId: event.params.requestId,
      bloodGroup: String(req.bloodGroup),
      hospitalName: String(req.hospitalName || ''),
      type: 'blood_request',
    },
  });

  console.log(
    `Request ${event.params.requestId}: matched ${matched} via ${selection.mode}` +
    `${selection.radiusKm ? ` (${selection.radiusKm}km)` : ''} → ` +
    `push ${results.push}, sms ${results.sms}, whatsapp ${results.whatsapp}`);
  await recordOutcome(results);

  // Audit + throttle bookkeeping.
  const batch = db.batch();
  for (const w of notifWrites) {
    const ref = db.collection('notifications').doc();
    batch.set(ref, {
      userId: w.userId,
      requestId: event.params.requestId,
      dayKey: today,
      createdAt: FieldValue.serverTimestamp(),
    });
  }
  await batch.commit();
});

/**
 * 2) When a donor accepts a request (requests/{id}/responses/{donorId}),
 *    push the good news to the requester so the live board isn't the only
 *    place they find out.
 */
exports.notifyOnResponse = onDocumentCreated(
  'requests/{requestId}/responses/{donorId}',
  async (event) => {
    const snap = event.data;
    if (!snap) return;
    const response = snap.data();
    if (!response) return; // accept withdrawn before the event was delivered

    const reqSnap = await db.collection('requests').doc(event.params.requestId).get();
    if (!reqSnap.exists) return;
    const req = reqSnap.data();

    const requesterSnap = await db.collection('users').doc(req.requesterId).get();
    const token = requesterSnap.exists && requesterSnap.data().fcmToken;
    if (!token) return;

    await messaging.send({
      token,
      notification: {
        title: 'A donor accepted your request! 🎉',
        body: `${response.donorName || 'A donor'} (${response.bloodGroup || ''}) can help. ` +
          'Open "My requests" to call them.',
      },
      data: { requestId: event.params.requestId, type: 'donor_accepted' },
    });
  });

/**
 * 2b) Public donor counter.
 *
 * The homepage wants to show how many donors are registered, but users/{uid}
 * is readable only to signed-in accounts (profiles carry phone numbers), so a
 * logged-out visitor could never count them and the stat sat on "—" forever.
 * Keep a single world-readable aggregate here instead of opening the
 * collection up. A profile counts as a donor once it has both a name and a
 * blood group — the same test the app's registry uses.
 */
exports.updateDonorStats = onDocumentWritten('users/{uid}', async (event) => {
  const isDonor = (d) => !!(d && d.name && d.bloodGroup);
  const before = event.data.before.exists ? event.data.before.data() : null;
  const after = event.data.after.exists ? event.data.after.data() : null;

  const was = isDonor(before);
  const now = isDonor(after);
  if (was === now) return; // nothing that affects the count changed

  await db.doc('stats/public').set({
    donorCount: FieldValue.increment(now ? 1 : -1),
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
});

/**
 * 2d) Keep users/{uid}.geohash in step with users/{uid}.location.
 *
 * The geohash is derived data, so the client never writes it — that keeps one
 * implementation of the encoding (server-side) and stops a bad client from
 * poisoning proximity results by claiming a hash that doesn't match its
 * coordinates. Writes back only on an actual change, otherwise this trigger
 * would re-fire on its own write forever.
 */
exports.maintainUserGeohash = onDocumentWritten('users/{uid}', async (event) => {
  const after = event.data.after.exists ? event.data.after.data() : null;
  if (!after) return;

  const expected = geo.geohashFor(after.location);
  if (expected === (after.geohash || null)) return; // already correct (or both absent)

  await event.data.after.ref.set(
    expected ? { geohash: expected } : { geohash: FieldValue.delete() },
    { merge: true });
});

/**
 * 2c) Admin-only: recompute stats/public.donorCount from scratch.
 *
 * updateDonorStats only sees writes that happen after it is deployed, so run
 * this once after deploying to backfill donors who registered earlier, and
 * again if the counter ever drifts.
 */
exports.recomputeDonorStats = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');
  const adminDoc = await db.collection('admins').doc(uid).get();
  if (!adminDoc.exists) throw new HttpsError('permission-denied', 'Admins only.');

  let donorCount = 0;
  let cursor = null;
  // Page through so a large registry cannot exhaust memory.
  for (;;) {
    let q = db.collection('users').orderBy('__name__').limit(500);
    if (cursor) q = q.startAfter(cursor);
    const snap = await q.get();
    if (snap.empty) break;
    for (const doc of snap.docs) {
      const d = doc.data();
      if (d.name && d.bloodGroup) donorCount++;
    }
    cursor = snap.docs[snap.docs.length - 1];
    if (snap.size < 500) break;
  }

  await db.doc('stats/public').set({
    donorCount,
    updatedAt: FieldValue.serverTimestamp(),
  }, { merge: true });
  return { donorCount };
});

/**
 * 3) Emergency re-alert. FREE for everyone — money is never attached to a
 *    request (Safe Blood Transfusion Act 2002; docs 01/08). Abuse is prevented
 *    with a per-request cap and cooldown instead of payment.
 */
exports.sendEmergencyBlast = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');

  const { requestId } = request.data || {};
  if (!requestId) {
    throw new HttpsError('invalid-argument', 'requestId is required.');
  }

  const reqRef = db.collection('requests').doc(requestId);
  const reqSnap = await reqRef.get();
  if (!reqSnap.exists) throw new HttpsError('not-found', 'Request not found.');
  const req = reqSnap.data();
  if (req.requesterId !== uid) {
    throw new HttpsError('permission-denied', 'Not your request.');
  }
  if (req.status !== 'open') {
    throw new HttpsError('failed-precondition', 'Request is not open.');
  }

  // Rate limit: max N blasts per request, with a cooldown between them.
  const blastCount = req.blastCount || 0;
  if (blastCount >= MAX_BLASTS_PER_REQUEST) {
    throw new HttpsError('resource-exhausted',
      `Re-alert limit reached (${MAX_BLASTS_PER_REQUEST} per request).`);
  }
  const lastBlastAt = req.lastBlastAt ? req.lastBlastAt.toDate() : null;
  if (lastBlastAt) {
    const minutesSince = (Date.now() - lastBlastAt.getTime()) / 60000;
    if (minutesSince < BLAST_COOLDOWN_MINUTES) {
      throw new HttpsError('resource-exhausted',
        `Please wait ${Math.ceil(BLAST_COOLDOWN_MINUTES - minutesSince)} more minute(s) before re-alerting.`);
    }
  }

  // Re-run matching (geo first, district fallback) to get current donors.
  const selection = await selectDonors(req);
  const donors = selection.docs.filter((d) => d.id !== uid);
  if (donors.length === 0) {
    return { ok: true, sent: 0, matchMode: selection.mode };
  }

  // Record the blast BEFORE sending so retries can't bypass the limiter.
  await reqRef.update({
    blastCount: FieldValue.increment(1),
    lastBlastAt: FieldValue.serverTimestamp(),
  });

  const results = await fanOutAlert(donors, {
    title: `EMERGENCY: ${req.bloodGroup} blood needed NOW`,
    body: `${req.patientCondition || 'Critical patient'} at ${req.hospitalName}. Please respond.`,
    data: {
      requestId,
      bloodGroup: String(req.bloodGroup),
      hospitalName: String(req.hospitalName || ''),
      type: 'emergency_blast',
    },
    priorityHigh: true,
  });

  return {
    ok: true,
    sent: (results.push || 0) + (results.sms || 0) + (results.whatsapp || 0),
    breakdown: results,
    matchMode: selection.mode,
    radiusKm: selection.radiusKm || null,
  };
});

/**
 * 4) Verify a voluntary PLATFORM-FUND contribution (bKash/Nagad). The client
 *    sends only the transaction id; the server confirms with the provider and
 *    records it on the public transparency ledger. Contributions are never
 *    linked to a request or donor and never unlock features (docs FR-9).
 */
exports.verifyPayment = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');

  const { provider, trxId, expectedAmount } = request.data || {};
  if (!provider || !trxId) {
    throw new HttpsError('invalid-argument', 'provider and trxId are required.');
  }

  // Idempotency: never double-record the same transaction.
  const payRef = db.collection('payments').doc(`${provider}_${trxId}`);
  const existing = await payRef.get();
  if (existing.exists) {
    return { ok: true, verified: true, alreadyProcessed: true };
  }

  // TODO: call the bKash/Nagad verification API here with merchant credentials
  // and confirm amount + status. Until then this stays sandbox-only.
  // const verified = await verifyWithProvider(provider, trxId, expectedAmount);
  const verified = false; // <-- replace once provider creds are wired
  if (!verified) {
    throw new HttpsError('failed-precondition', 'Payment could not be verified.');
  }

  const { purpose, requestId } = request.data || {};
  const allowedPurposes = ['platform_fund', 'misscall_cost'];
  const chosenPurpose = allowedPurposes.includes(purpose) ? purpose : 'platform_fund';

  await payRef.set({
    userId: uid,
    provider,
    trxId,
    amount: Number(expectedAmount) || 0,
    purpose: chosenPurpose,
    // Only a miss-call payment is tied to a request, and only so the telecom
    // cost can be attributed on the ledger. It confers no queue priority.
    requestId: chosenPurpose === 'misscall_cost' ? String(requestId || '') : null,
    consumed: false,
    status: 'verified',
    createdAt: FieldValue.serverTimestamp(),
  });

  return { ok: true, verified: true, purpose: chosenPurpose };
});

/**
 * 4b) Quote a miss-call escalation.
 *
 * Read-only: tells the requester how many donors a voice blast would reach and
 * what the outbound telecom cost would be. Charging covers that cost and
 * NOTHING else — matching order, alert priority and donor visibility are
 * identical whether or not anyone pays. Blood and alerts remain free
 * (Safe Blood Transfusion Act 2002); this is a telecom pass-through.
 */
exports.estimateMissCall = onCall(async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');

  const flags = await featureFlags();
  if (!flags.missCallEscalation) {
    return { available: false, reason: 'disabled' };
  }

  const { requestId } = request.data || {};
  if (!requestId) throw new HttpsError('invalid-argument', 'requestId is required.');

  const reqSnap = await db.collection('requests').doc(requestId).get();
  if (!reqSnap.exists) throw new HttpsError('not-found', 'Request not found.');
  const req = reqSnap.data();
  if (req.requesterId !== uid) throw new HttpsError('permission-denied', 'Not your request.');

  const selection = await selectDonors(req);
  const reachable = selection.docs.filter((d) =>
    d.id !== uid && d.data().phone && channels.donorAccepts(d.data(), 'voice'));

  if (reachable.length < MISSCALL_MIN_DONORS) {
    return {
      available: false,
      reason: 'too-few-donors',
      donorCount: reachable.length,
      minimum: MISSCALL_MIN_DONORS,
    };
  }

  return {
    available: true,
    donorCount: reachable.length,
    unitCostBdt: MISSCALL_COST_BDT,
    totalCostBdt: Number((reachable.length * MISSCALL_COST_BDT).toFixed(2)),
    matchMode: selection.mode,
    radiusKm: selection.radiusKm || null,
  };
});

/**
 * 4c) Run a paid miss-call escalation.
 *
 * Requires a verified, unconsumed `misscall_cost` payment for THIS request.
 * The payment is marked consumed inside a transaction before any call is
 * placed, so a retry cannot spend the same transaction twice.
 */
exports.startMissCallEscalation = onCall({ timeoutSeconds: 300 }, async (request) => {
  const uid = request.auth && request.auth.uid;
  if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');

  const flags = await featureFlags();
  if (!flags.missCallEscalation) {
    throw new HttpsError('failed-precondition', 'Miss-call escalation is disabled.');
  }

  const { requestId, paymentId } = request.data || {};
  if (!requestId || !paymentId) {
    throw new HttpsError('invalid-argument', 'requestId and paymentId are required.');
  }

  const reqRef = db.collection('requests').doc(requestId);
  const reqSnap = await reqRef.get();
  if (!reqSnap.exists) throw new HttpsError('not-found', 'Request not found.');
  const req = reqSnap.data();
  if (req.requesterId !== uid) throw new HttpsError('permission-denied', 'Not your request.');
  if (req.status !== 'open') throw new HttpsError('failed-precondition', 'Request is not open.');

  // Claim the payment atomically — this is what makes the call non-repeatable.
  const payRef = db.collection('payments').doc(paymentId);
  await db.runTransaction(async (tx) => {
    const pay = await tx.get(payRef);
    if (!pay.exists) throw new HttpsError('not-found', 'Payment not found.');
    const p = pay.data();
    if (p.userId !== uid) throw new HttpsError('permission-denied', 'Not your payment.');
    if (p.status !== 'verified') throw new HttpsError('failed-precondition', 'Payment not verified.');
    if (p.purpose !== 'misscall_cost') throw new HttpsError('failed-precondition', 'Wrong payment purpose.');
    if (p.requestId !== requestId) throw new HttpsError('failed-precondition', 'Payment is for another request.');
    if (p.consumed) throw new HttpsError('failed-precondition', 'Payment already used.');
    tx.update(payRef, { consumed: true, consumedAt: FieldValue.serverTimestamp() });
  });

  const selection = await selectDonors(req);
  const reachable = selection.docs.filter((d) =>
    d.id !== uid && d.data().phone && channels.donorAccepts(d.data(), 'voice'));

  const cfg = await channelConfig();
  const result = await channels.placeVoiceCalls(
    { endpoint: cfg.voiceEndpoint, apiKey: cfg.voiceApiKey, callerId: cfg.voiceCallerId },
    reachable.map((d) => d.data().phone),
    `${req.bloodGroup} blood needed at ${req.hospitalName || 'a hospital'}. ` +
    'Open HemoLink to respond.');

  await reqRef.set({
    missCallCount: FieldValue.increment(1),
    lastMissCallAt: FieldValue.serverTimestamp(),
    lastMissCallPlaced: result.placed || 0,
  }, { merge: true });

  // Refund path: if the provider placed nothing, release the payment so the
  // requester is not charged for a blast that never happened.
  if (!result.placed) {
    await payRef.set({
      consumed: false,
      refundDue: true,
      refundReason: result.skipped || result.error || 'no-calls-placed',
    }, { merge: true });
    return { ok: false, placed: 0, reason: result.skipped || result.error || 'no-calls-placed' };
  }

  return { ok: true, placed: result.placed, donorCount: reachable.length };
});

/**
 * 5) RAG assistant (docs 09). Retrieval: embed the question (Voyage AI),
 *    k-NN search on the kb_chunks Firestore vector index; falls back to
 *    keyword scoring when no embedding key is configured. Generation:
 *    Claude answers ONLY from the retrieved chunks, in the user's language,
 *    with a standing medical disclaimer.
 */
exports.askAssistant = onCall(
  { secrets: [ANTHROPIC_API_KEY, VOYAGE_API_KEY], timeoutSeconds: 60 },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');

    const question = String((request.data || {}).question || '').trim();
    if (!question) throw new HttpsError('invalid-argument', 'question is required.');
    if (question.length > 1000) {
      throw new HttpsError('invalid-argument', 'Question too long (max 1000 chars).');
    }

    // Per-user daily quota — cost guard.
    const usageRef = db.collection('assistant_usage').doc(`${uid}_${todayKey()}`);
    const usageSnap = await usageRef.get();
    const used = usageSnap.exists ? usageSnap.data().count || 0 : 0;
    if (used >= ASSISTANT_DAILY_LIMIT) {
      throw new HttpsError('resource-exhausted',
        'Daily assistant limit reached. Try again tomorrow.');
    }
    await usageRef.set({
      count: FieldValue.increment(1),
      updatedAt: FieldValue.serverTimestamp(),
    }, { merge: true });

    const chunks = await retrieveChunks(question);
    const answer = await generateAnswer(question, chunks);

    return {
      answer,
      sources: chunks.map((c) => c.title),
    };
  });

/**
 * 6) Admin-only: embed every KB chunk and write it to kb_chunks with a
 *    Firestore vector field. Run once after deploy (and after KB edits).
 *
 * Requires the vector index (see SETUP.md):
 *   gcloud firestore indexes composite create --collection-group=kb_chunks
 *     --query-scope=COLLECTION
 *     --field-config field-path=embedding,vector-config='{"dimension":"1024","flat":"{}"}'
 */
exports.seedKnowledgeBase = onCall(
  { secrets: [VOYAGE_API_KEY], timeoutSeconds: 300 },
  async (request) => {
    const uid = request.auth && request.auth.uid;
    if (!uid) throw new HttpsError('unauthenticated', 'Sign in required.');
    const adminDoc = await db.collection('admins').doc(uid).get();
    if (!adminDoc.exists) {
      throw new HttpsError('permission-denied', 'Admins only.');
    }

    const texts = KB_CHUNKS.map((c) => `${c.title}\n${c.text}`);
    const embeddings = await embedTexts(texts, 'document');

    const batch = db.batch();
    KB_CHUNKS.forEach((chunk, i) => {
      const ref = db.collection('kb_chunks').doc(chunk.id);
      batch.set(ref, {
        title: chunk.title,
        text: chunk.text,
        embedding: FieldValue.vector(embeddings[i]),
        updatedAt: FieldValue.serverTimestamp(),
      });
    });
    await batch.commit();

    return { ok: true, chunks: KB_CHUNKS.length };
  });

// ---- RAG helpers ----

/** Retrieve the most relevant KB chunks for a question. */
async function retrieveChunks(question) {
  if (VOYAGE_API_KEY.value()) {
    try {
      const [queryVec] = await embedTexts([question], 'query');
      const nearest = await db.collection('kb_chunks')
        .findNearest('embedding', FieldValue.vector(queryVec), {
          limit: KB_TOP_K,
          distanceMeasure: 'COSINE',
        })
        .get();
      if (!nearest.empty) {
        return nearest.docs.map((d) => ({ title: d.data().title, text: d.data().text }));
      }
      // kb_chunks not seeded yet — fall through to keyword scoring.
    } catch (err) {
      console.warn('Vector search failed, using keyword fallback:', err.message);
    }
  }
  return keywordFallback(question);
}

/** Simple keyword-overlap retrieval so the assistant works without embeddings. */
function keywordFallback(question) {
  const words = question.toLowerCase().split(/[^a-z0-9ঀ-৿+-]+/).filter((w) => w.length > 2);
  const scored = KB_CHUNKS.map((c) => {
    const hay = `${c.title} ${c.text}`.toLowerCase();
    const score = words.reduce((s, w) => s + (hay.includes(w) ? 1 : 0), 0);
    return { chunk: c, score };
  });
  scored.sort((a, b) => b.score - a.score);
  return scored.slice(0, KB_TOP_K)
    .filter((s) => s.score > 0)
    .map((s) => ({ title: s.chunk.title, text: s.chunk.text }));
}

/** Embed texts with Voyage AI (Anthropic-recommended embedding provider). */
async function embedTexts(texts, inputType) {
  const key = VOYAGE_API_KEY.value();
  if (!key) throw new HttpsError('failed-precondition', 'VOYAGE_API_KEY is not configured.');

  const res = await fetch('https://api.voyageai.com/v1/embeddings', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${key}`,
    },
    body: JSON.stringify({
      model: 'voyage-3.5', // multilingual, 1024 dims — matches the vector index
      input: texts,
      input_type: inputType, // 'document' at seed time, 'query' at ask time
    }),
  });
  if (!res.ok) {
    const body = await res.text();
    console.error('Voyage embeddings error', res.status, body);
    throw new HttpsError('internal', 'Embedding service error.');
  }
  const json = await res.json();
  return json.data.map((d) => d.embedding);
}

/**
 * Degraded answer for when Claude cannot be reached — no key configured, or
 * the API call failed (exhausted credits, rate limit, overload, network).
 * Returning the closest chunk verbatim keeps the feature useful instead of
 * surfacing an opaque INTERNAL error in the app.
 */
function fallbackAnswer(chunks, reason) {
  if (chunks.length > 0) {
    return `${chunks[0].text}\n\n(${reason} — this is the closest knowledge-base article.)`;
  }
  return 'I could not find an answer to that right now. Please try again later, ' +
    'or ask hospital or blood bank staff.';
}

/** Ask Claude to answer from the retrieved context only. */
async function generateAnswer(question, chunks) {
  const apiKey = ANTHROPIC_API_KEY.value();
  if (!apiKey) {
    return fallbackAnswer(chunks, 'the AI assistant is not configured yet');
  }

  const Anthropic = require('@anthropic-ai/sdk');
  const client = new Anthropic({ apiKey });

  const context = chunks.length > 0
    ? chunks.map((c, i) => `[${i + 1}] ${c.title}\n${c.text}`).join('\n\n')
    : '(no relevant knowledge-base article found)';

  let response;
  try {
    response = await client.messages.create({
      model: 'claude-opus-4-8',
      max_tokens: 1024,
      thinking: { type: 'adaptive' },
      output_config: { effort: 'low' },
      system:
        'You are the HemoLink blood-donation assistant for Bangladesh. Answer ' +
        'ONLY from the knowledge-base excerpts provided in the user message. ' +
        'If the excerpts do not contain the answer, say you do not know and ' +
        'suggest asking hospital or blood-bank staff. Reply in the same ' +
        'language the user asked in (Bangla or English). Keep answers short ' +
        'and practical (2-6 sentences). You give general guidance only, never ' +
        'medical advice — for medical decisions, tell the user to consult ' +
        'hospital or blood bank staff. Never discuss buying or selling blood: ' +
        'it is illegal in Bangladesh and forbidden on this platform.',
      messages: [{
        role: 'user',
        content: `Knowledge base excerpts:\n\n${context}\n\nQuestion: ${question}`,
      }],
    });
  } catch (err) {
    console.error('Claude request failed:', err.status || '', err.message);
    return fallbackAnswer(chunks, 'the AI service is temporarily unavailable');
  }

  if (response.stop_reason === 'refusal') {
    return 'I cannot help with that question. Please ask about blood donation, eligibility, or how to use the app.';
  }
  const textBlock = response.content.find((b) => b.type === 'text');
  return textBlock ? textBlock.text : 'Sorry, I could not generate an answer. Please try again.';
}

// ---- generic helpers ----
function todayKey() {
  // Server date; used for daily throttle buckets.
  return new Date().toISOString().slice(0, 10); // YYYY-MM-DD
}

async function isThrottled(userId, dayKey) {
  const snap = await db.collection('notifications')
    .where('userId', '==', userId)
    .where('dayKey', '==', dayKey)
    .count().get();
  return snap.data().count >= MAX_ALERTS_PER_DONOR_PER_DAY;
}
