/**
 * Knowledge base for the RAG assistant (docs/09-RAG-SYSTEM.md).
 *
 * Each chunk is a small, self-contained fact sheet. At seed time
 * (seedKnowledgeBase) every chunk is embedded and stored in the
 * `kb_chunks` Firestore collection with a vector field; at query time
 * the assistant retrieves the nearest chunks and answers from them ONLY.
 *
 * Content is general guidance for Bangladesh, English + Bangla.
 * NO PII ever goes in here. Medical facts follow standard blood-bank
 * guidance; the assistant always adds a "not medical advice" disclaimer.
 */

const KB_CHUNKS = [
  {
    id: 'eligibility-basics',
    title: 'Who can donate blood',
    text:
      'Basic eligibility to donate blood in Bangladesh: age 18-60 years, ' +
      'body weight at least 50 kg (110 lb), generally healthy, hemoglobin ' +
      'at least 12.5 g/dL (checked at the blood bank before donating). ' +
      'You must not have donated whole blood in the last 90 days (males) ' +
      'or 120 days (females). রক্তদানের যোগ্যতা: বয়স ১৮-৬০ বছর, ওজন কমপক্ষে ' +
      '৫০ কেজি, সুস্থ শরীর, এবং পুরুষদের ক্ষেত্রে শেষ রক্তদানের পর ৯০ দিন ও ' +
      'নারীদের ক্ষেত্রে ১২০ দিন পার হতে হবে।',
  },
  {
    id: 'eligibility-deferrals',
    title: 'Temporary reasons you cannot donate (deferrals)',
    text:
      'You should NOT donate blood temporarily if you: have a fever, cold or ' +
      'infection right now (wait until fully recovered), took antibiotics in ' +
      'the last 7 days, had a tattoo or piercing in the last 6 months, had ' +
      'dental extraction in the last 72 hours, are pregnant or breastfeeding, ' +
      'had major surgery in the last 6 months, or received a blood transfusion ' +
      'in the last 12 months. People with hepatitis B/C, HIV, or heart disease ' +
      'must not donate. জ্বর, সংক্রমণ, গর্ভাবস্থা, সাম্প্রতিক ট্যাটু বা বড় ' +
      'অস্ত্রোপচারের ক্ষেত্রে সাময়িকভাবে রক্তদান করা যাবে না।',
  },
  {
    id: 'donation-gap',
    title: 'How often can I donate blood',
    text:
      'Whole blood can be donated every 90 days (about 3 months) for men and ' +
      'every 120 days (about 4 months) for women. Your body replaces the ' +
      'fluid within 24-48 hours and red cells within a few weeks. Platelets ' +
      'can be donated more frequently (every 2 weeks, up to 24 times a year) ' +
      'because they regenerate quickly. পুরুষরা প্রতি ৯০ দিনে এবং নারীরা প্রতি ' +
      '১২০ দিনে একবার রক্ত দিতে পারেন। এই অ্যাপে "I donated today" চাপলে ' +
      'আপনার ৯০ দিনের বিশ্রাম ঘড়ি চালু হয়।',
  },
  {
    id: 'pre-donation',
    title: 'How to prepare before donating blood',
    text:
      'Before donating: sleep at least 6-7 hours the night before, eat a ' +
      'proper meal 2-3 hours before donating (never donate on an empty ' +
      'stomach), drink extra water (2-3 glasses in the hours before), avoid ' +
      'fatty foods right before donation, and do not smoke for at least 2 ' +
      'hours before. Bring your ID. রক্তদানের আগে: ভালো ঘুম, ভরপেট খাবার, ' +
      'বেশি করে পানি পান করুন। খালি পেটে কখনো রক্ত দেবেন না।',
  },
  {
    id: 'post-donation',
    title: 'Aftercare: what to do after donating blood',
    text:
      'After donating: rest for 10-15 minutes at the blood bank before ' +
      'leaving, drink extra fluids for the next 24-48 hours, eat iron-rich ' +
      'foods (red meat, liver, spinach, lentils, dates), keep the bandage on ' +
      'for 4-6 hours, avoid heavy lifting or strenuous exercise with the ' +
      'donation arm for 24 hours, avoid smoking for 3 hours and alcohol for ' +
      '24 hours. If you feel dizzy, lie down and raise your feet. রক্তদানের ' +
      'পরে: ১০-১৫ মিনিট বিশ্রাম নিন, প্রচুর পানি পান করুন, আয়রনসমৃদ্ধ খাবার ' +
      'খান, এবং ২৪ ঘণ্টা ভারী কাজ এড়িয়ে চলুন।',
  },
  {
    id: 'donation-safety',
    title: 'Is donating blood safe?',
    text:
      'Yes. A healthy adult has about 5 liters of blood; one donation takes ' +
      'only 350-450 ml (less than 10%), which the body replaces quickly. ' +
      'Sterile, single-use needles are used, so you cannot catch any disease ' +
      'by donating. Most donors feel completely normal within a day. Regular ' +
      'donation may even help the donor through free health screening each ' +
      'time. রক্তদান সম্পূর্ণ নিরাপদ — প্রতিবার নতুন জীবাণুমুক্ত সুই ব্যবহার ' +
      'করা হয় এবং শরীর দ্রুত রক্ত পূরণ করে নেয়।',
  },
  {
    id: 'compatibility-table',
    title: 'Blood group compatibility: who can donate to whom',
    text:
      'Blood group compatibility for red cell (whole blood) transfusion: ' +
      'O- can donate to everyone (universal donor). O+ can donate to O+, A+, ' +
      'B+, AB+. A- donates to A-, A+, AB-, AB+. A+ donates to A+ and AB+. ' +
      'B- donates to B-, B+, AB-, AB+. B+ donates to B+ and AB+. AB- donates ' +
      'to AB- and AB+. AB+ donates only to AB+ but can RECEIVE from everyone ' +
      '(universal recipient). A patient can always receive their own exact ' +
      'group. O− সবাইকে রক্ত দিতে পারে (সর্বজনীন দাতা); AB+ সবার কাছ থেকে ' +
      'রক্ত নিতে পারে (সর্বজনীন গ্রহীতা)।',
  },
  {
    id: 'compatibility-receiving',
    title: 'Which donors can help each patient group',
    text:
      'Donors a patient can receive red cells from: O- patients: only O-. ' +
      'O+ patients: O-, O+. A- patients: O-, A-. A+ patients: O-, O+, A-, A+. ' +
      'B- patients: O-, B-. B+ patients: O-, O+, B-, B+. AB- patients: O-, ' +
      'A-, B-, AB-. AB+ patients: any group (universal recipient). Rh-negative ' +
      'patients should receive Rh-negative blood. The app checks this ' +
      'automatically and only alerts compatible donors.',
  },
  {
    id: 'rare-groups',
    title: 'Rare blood groups in Bangladesh',
    text:
      'In Bangladesh, Rh-negative groups are rare: roughly 2-3% of people ' +
      'are Rh-negative (O-, A-, B-, AB-). B+ and O+ are the most common ' +
      'groups. Because negative groups are so rare, negative-group donors ' +
      'are especially valuable — if you are Rh-negative, keeping your ' +
      'availability ON in the app can save lives. Negative-group patients ' +
      'often need the app\'s alert network because walk-in supply is scarce.',
  },
  {
    id: 'components',
    title: 'Blood components: whole blood, platelets, plasma',
    text:
      'Whole blood is the standard donation (350-450 ml, used in surgery, ' +
      'accidents, anemia). Platelets are needed by dengue, cancer and ' +
      'leukemia patients — platelet donation (apheresis) takes 1.5-2 hours ' +
      'at equipped centers and can be repeated every 2 weeks. Plasma helps ' +
      'burn and liver patients. Dengue season in Bangladesh (June-October) ' +
      'creates high platelet demand. ডেঙ্গু রোগীদের জন্য প্লাটিলেট খুবই ' +
      'গুরুত্বপূর্ণ — আক্রান্ত মৌসুমে প্লাটিলেট দাতার চাহিদা অনেক বেড়ে যায়।',
  },
  {
    id: 'myths',
    title: 'Common myths about blood donation',
    text:
      'Myths vs facts: "Donating makes you weak" — false; the body replaces ' +
      'fluid in 1-2 days. "You can catch diseases by donating" — false; ' +
      'needles are sterile and single-use. "Fasting people cannot donate" — ' +
      'during Ramadan you can donate at night after iftar. "Women should not ' +
      'donate" — healthy women 18-60 above 50 kg can donate safely (a 120-day ' +
      'gap is advised). "Smokers cannot donate" — smokers can donate; just ' +
      'avoid smoking 2 hours before and 3 hours after. রক্তদানে শরীর দুর্বল ' +
      'হয় না — এটি একটি ভুল ধারণা।',
  },
  {
    id: 'no-payment',
    title: 'Blood is never bought or sold',
    text:
      'Under the Safe Blood Transfusion Act 2002 of Bangladesh, buying or ' +
      'selling blood is illegal. On HemoLink, donors are NEVER paid and ' +
      'patients NEVER pay for blood or for alerts — every alert and every ' +
      'donation is free and voluntary. If anyone demands money for blood ' +
      'through this platform, report them immediately from the app; their ' +
      'account will be suspended. Voluntary "support the platform" ' +
      'contributions only cover SMS and hosting costs and appear on a public ' +
      'transparency ledger. বাংলাদেশে রক্ত কেনাবেচা আইনত নিষিদ্ধ — এই ' +
      'প্ল্যাটফর্মে রক্তদান সম্পূর্ণ বিনামূল্যে ও স্বেচ্ছায়।',
  },
  {
    id: 'howto-request',
    title: 'How to request blood in the app',
    text:
      'To request blood: tap "Request blood" on the home screen, select the ' +
      'patient\'s blood group, enter the hospital name, area/district, ' +
      'patient condition, units needed (1-6 bags) and urgency, then tap ' +
      '"Post & notify donors". Compatible, available donors near the area ' +
      'get an instant push alert. You can watch who accepted on the "My ' +
      'requests" screen — each accepted donor appears with call and WhatsApp ' +
      'buttons. Mark the request "fulfilled" once you have enough donors so ' +
      'alerts stop.',
  },
  {
    id: 'howto-donate',
    title: 'How to respond to a request as a donor',
    text:
      'As a donor: keep "Available to donate" switched ON in your profile to ' +
      'receive alerts. When you see a request you can help with, tap "I can ' +
      'help" — the requester\'s phone number is then revealed and they are ' +
      'notified that you accepted. Call or WhatsApp them to agree on time ' +
      'and place (usually the hospital\'s blood bank). After donating, tap ' +
      '"I donated today" in your profile — this starts your 90-day recovery ' +
      'clock and pauses alerts until you are eligible again.',
  },
  {
    id: 'howto-verify',
    title: 'Getting verified on HemoLink',
    text:
      'Verification builds trust: from your profile, open "Get verified" and ' +
      'submit your NID (National ID) number and date of birth. The data is ' +
      'stored in a private, server-only area — no other user can ever read ' +
      'it — and an admin reviews it manually. Once approved you get a blue ' +
      'verified badge next to your name. Verified requesters and donors get ' +
      'more responses because people trust them more.',
  },
  {
    id: 'howto-emergency',
    title: 'Emergency re-alert (blast)',
    text:
      'If your request is very urgent and no donor has responded yet, open ' +
      '"My requests" and tap "Re-alert donors". This sends a fresh ' +
      'high-priority push notification to all compatible available donors. ' +
      'Re-alerts are FREE but rate-limited (a short cooldown between blasts ' +
      'and a maximum per request) to prevent alert fatigue — donors who get ' +
      'spammed stop responding, which hurts every patient.',
  },
  {
    id: 'hospital-directory',
    title: 'Finding hospitals and blood banks',
    text:
      'The Hospitals screen lists major hospitals and blood banks across ' +
      'Bangladesh with district filter, phone numbers, and one-tap ' +
      'directions in Google Maps. Public options include national ' +
      'institutes and medical college hospitals; Sandhani and Quantum ' +
      'Foundation also run voluntary blood banks in many districts. Always ' +
      'confirm by phone that the hospital\'s blood bank can perform ' +
      'cross-matching before bringing a donor.',
  },
  {
    id: 'crossmatch',
    title: 'What happens at the hospital (screening and cross-match)',
    text:
      'When a donor arrives, the blood bank checks hemoglobin, blood ' +
      'pressure and weight, then screens the donated blood for hepatitis B, ' +
      'hepatitis C, HIV, syphilis and malaria, and cross-matches it against ' +
      'the patient\'s sample. This takes time — for scheduled surgery, ' +
      'arrange donors a day early. The donor should bring an ID card and ' +
      'should have eaten within the last 3-4 hours.',
  },
  {
    id: 'about-hemolink',
    title: 'About HemoLink',
    text:
      'HemoLink connects voluntary blood donors with patients across ' +
      'Bangladesh. Motto: "রক্ত দিন, জীবন বাঁচান" (donate blood, save lives). ' +
      'It is open to everyone. The app ' +
      'never charges for blood or alerts; identity verification, privacy ' +
      'protection (your number is only shared after YOU accept a request), ' +
      'and moderated requests keep the community safe.',
  },
];

module.exports = { KB_CHUNKS };
