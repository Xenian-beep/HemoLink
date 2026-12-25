/**
 * Outbound alert channels for HemoLink.
 *
 * Push (FCM) is free and always on. SMS, WhatsApp and voice cost money and
 * need third-party accounts, so each provider here is OPTIONAL: with no
 * credentials configured it returns {skipped: 'not-configured'} instead of
 * throwing, and the caller carries on with whatever channels do work.
 *
 * CONSENT: a channel is only used for a donor who opted into it
 * (users/{uid}.alertChannels). Push and SMS default ON because registering as
 * a donor is a request to be alerted; WhatsApp and voice default OFF because
 * they are more intrusive, and WhatsApp's own policy requires prior opt-in
 * before a business may message a number.
 */

const CHANNEL_DEFAULTS = Object.freeze({
  push: true,
  sms: true,
  whatsapp: false,
  voice: false,
});

/** True when this donor accepts alerts on `channel`. */
function donorAccepts(donor, channel) {
  const prefs = (donor && donor.alertChannels) || {};
  return prefs[channel] === undefined ? CHANNEL_DEFAULTS[channel] : !!prefs[channel];
}

/**
 * Normalise a Bangladeshi number to E.164 digits with no '+' (8801XXXXXXXXX),
 * which is what every provider below expects. Returns null if it can't be
 * made sense of — better to skip one number than to spam a wrong one.
 */
function normalizeBdPhone(raw) {
  if (!raw) return null;
  const digits = String(raw).replace(/\D/g, '');
  if (/^8801\d{9}$/.test(digits)) return digits;          // 8801XXXXXXXXX
  if (/^01\d{9}$/.test(digits)) return `88${digits}`;      // 01XXXXXXXXX
  if (/^1\d{9}$/.test(digits)) return `880${digits}`;      // 1XXXXXXXXX
  return null;
}

// ---------------------------------------------------------------- SMS

/**
 * BulkSMS BD (bulksmsbd.net). Config: { apiKey, senderId }.
 * Their API takes a comma-separated number list in one call.
 */
async function sendSms(config, numbers, text) {
  if (!config || !config.apiKey || !config.senderId) {
    return { sent: 0, skipped: 'not-configured' };
  }
  const to = numbers.map(normalizeBdPhone).filter(Boolean);
  if (to.length === 0) return { sent: 0, skipped: 'no-valid-numbers' };

  try {
    const res = await fetch('https://bulksmsbd.net/api/smsapi', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        api_key: config.apiKey,
        senderid: config.senderId,
        number: to.join(','),
        message: text,
      }),
    });
    const body = await res.text();
    if (!res.ok) {
      console.error('SMS provider error', res.status, body);
      return { sent: 0, error: `http_${res.status}` };
    }
    // Provider returns a response code in the body; 202 == accepted.
    const accepted = /"response_code"\s*:\s*202/.test(body) || res.status === 200;
    if (!accepted) {
      console.error('SMS rejected by provider:', body);
      return { sent: 0, error: 'rejected' };
    }
    return { sent: to.length };
  } catch (err) {
    console.error('SMS send failed:', err.message);
    return { sent: 0, error: 'exception' };
  }
}

// ------------------------------------------------------------ WhatsApp

/**
 * WhatsApp via Meta Cloud API. Config: { token, phoneNumberId, templateName,
 * languageCode }.
 *
 * IMPORTANT: business-initiated WhatsApp messages must use a template that
 * Meta has approved in advance; free-form text to a number that has not
 * messaged you first WILL be rejected. `templateName` must therefore name a
 * template already approved on your WhatsApp Business account, with exactly
 * three body variables: blood group, hospital, and the request link.
 */
async function sendWhatsApp(config, numbers, vars) {
  if (!config || !config.token || !config.phoneNumberId || !config.templateName) {
    return { sent: 0, skipped: 'not-configured' };
  }
  const to = numbers.map(normalizeBdPhone).filter(Boolean);
  if (to.length === 0) return { sent: 0, skipped: 'no-valid-numbers' };

  const url = `https://graph.facebook.com/v21.0/${config.phoneNumberId}/messages`;
  const parameters = (vars || []).map((v) => ({ type: 'text', text: String(v) }));

  // The Cloud API is one-recipient-per-call, so fan out with bounded concurrency.
  let sent = 0;
  const CHUNK = 10;
  for (let i = 0; i < to.length; i += CHUNK) {
    const batch = to.slice(i, i + CHUNK);
    const results = await Promise.all(batch.map(async (number) => {
      try {
        const res = await fetch(url, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${config.token}`,
          },
          body: JSON.stringify({
            messaging_product: 'whatsapp',
            to: number,
            type: 'template',
            template: {
              name: config.templateName,
              language: { code: config.languageCode || 'en' },
              components: parameters.length
                ? [{ type: 'body', parameters }]
                : [],
            },
          }),
        });
        if (!res.ok) {
          console.error('WhatsApp error', res.status, (await res.text()).slice(0, 300));
          return false;
        }
        return true;
      } catch (err) {
        console.error('WhatsApp send failed:', err.message);
        return false;
      }
    }));
    sent += results.filter(Boolean).length;
  }
  return { sent };
}

// ---------------------------------------------------------------- Voice

/**
 * Miss-call / voice alert through a generic HTTP voice provider.
 * Config: { endpoint, apiKey, callerId }.
 *
 * Bangladeshi voice providers differ in payload shape, so this posts a simple
 * documented body and expects 2xx. Adapt `body` to your provider's spec.
 */
async function placeVoiceCalls(config, numbers, message) {
  if (!config || !config.endpoint || !config.apiKey) {
    return { placed: 0, skipped: 'not-configured' };
  }
  const to = numbers.map(normalizeBdPhone).filter(Boolean);
  if (to.length === 0) return { placed: 0, skipped: 'no-valid-numbers' };

  let placed = 0;
  const CHUNK = 10;
  for (let i = 0; i < to.length; i += CHUNK) {
    const batch = to.slice(i, i + CHUNK);
    const results = await Promise.all(batch.map(async (number) => {
      try {
        const res = await fetch(config.endpoint, {
          method: 'POST',
          headers: {
            'Content-Type': 'application/json',
            Authorization: `Bearer ${config.apiKey}`,
          },
          body: JSON.stringify({
            to: number,
            from: config.callerId || undefined,
            message,
          }),
        });
        if (!res.ok) {
          console.error('Voice error', res.status, (await res.text()).slice(0, 200));
          return false;
        }
        return true;
      } catch (err) {
        console.error('Voice call failed:', err.message);
        return false;
      }
    }));
    placed += results.filter(Boolean).length;
  }
  return { placed };
}

module.exports = {
  CHANNEL_DEFAULTS,
  donorAccepts,
  normalizeBdPhone,
  sendSms,
  sendWhatsApp,
  placeVoiceCalls,
};
