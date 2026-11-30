const {createHash} = require('node:crypto');
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {onCall, HttpsError} = require('firebase-functions/v2/https');

initializeApp();
const db = getFirestore();
const requests = db.collection('hospitalRegistrations');
const endpoint = (handler) => onCall({region: 'asia-south1', timeoutSeconds: 120}, handler);

async function account(call) {
  if (!call.auth || call.auth.token.firebase.sign_in_provider !== 'password') {
    throw new HttpsError('unauthenticated', 'Sign in with email and password.');
  }
  const user = await getAuth().getUser(call.auth.uid);
  if (user.disabled) throw new HttpsError('permission-denied', 'This account is disabled.');
  return user;
}

async function admin(call) {
  const user = await account(call);
  if (user.customClaims?.superAdmin !== true) {
    throw new HttpsError('permission-denied', 'Super Admin access is required.');
  }
  return user;
}

function invalid(message) {
  throw new HttpsError('invalid-argument', message);
}

function field(data, key, max, optional = false) {
  const value = data?.[key];
  if (typeof value !== 'string' || value.trim().length > max ||
      (!optional && !value.trim())) invalid('Check the ' + key + ' field.');
  return value.trim();
}

function email(value) {
  if (!/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(value)) invalid('Enter a valid email.');
  return value.toLowerCase();
}

function phone(value) {
  if (value && !/^\+?[0-9]{8,15}$/.test(value.replace(/[\s()-]/g, ''))) {
    invalid('Enter a valid telephone number.');
  }
  return value;
}

function requestRef(data) {
  const id = field(data, 'id', 128);
  if (!/^[a-zA-Z0-9_-]+$/.test(id)) invalid('Invalid request ID.');
  return requests.doc(id);
}

function serialize(snapshot) {
  const {documents: _legacyDocuments, ...data} = snapshot.data();
  return {
    ...data, id: snapshot.id,
    submittedAt: data.submittedAt?.toDate().toISOString() ?? null,
    updatedAt: data.updatedAt?.toDate().toISOString() ?? null,
  };
}

exports.registrationSession = endpoint(async (call) => {
  const user = await account(call);
  if (user.customClaims?.superAdmin === true) return {role: 'superAdmin'};
  const request = await requests.doc(user.uid).get();
  return request.exists ? {
    role: 'hospital', status: request.data().status,
    name: request.data().personName, organization: request.data().organization,
  } : {role: 'hospital', status: 'UNSUBMITTED'};
});

exports.submitRegistration = endpoint(async (call) => {
  const user = await account(call);
  if (user.customClaims?.superAdmin === true) {
    throw new HttpsError('permission-denied', 'Use a hospital account to register.');
  }
  const data = call.data;
  const ref = requests.doc(user.uid);
  if ((await ref.get()).exists) return {submitted: true};
  const info = {};
  const limits = {
    organization: 160, organizationType: 10, registrationNumber: 80,
    organizationEmail: 254, contact: 30, alternate: 30, address: 500,
    city: 100, state: 100, pin: 16, country: 100, website: 250,
    personName: 160, designation: 100, personEmail: 254, mobile: 30,
  };
  for (const [key, max] of Object.entries(limits)) {
    info[key] = field(data, key, max, ['alternate', 'website'].includes(key));
  }
  if (!['Hospital', 'Clinic'].includes(info.organizationType)) invalid('Select Hospital or Clinic.');
  info.organizationEmail = email(info.organizationEmail);
  info.personEmail = email(info.personEmail);
  if (info.personEmail !== user.email?.toLowerCase()) invalid('Use the authorized account email.');
  for (const key of ['mobile', 'contact', 'alternate']) info[key] = phone(info[key]);
  if (info.country.toLowerCase() === 'india' && !/^[1-9]\d{5}$/.test(info.pin)) {
    invalid('Enter a valid six-digit Indian PIN code.');
  }
  if (info.website && !/^https?:\/\/[^\s/]+\.[^\s]+$/i.test(info.website)) {
    invalid('Enter a website starting with https:// or http://.');
  }
  const normalized = info.registrationNumber.normalize('NFKC').toUpperCase().replace(/[\s-]/g, '');
  if (!/^[A-Z0-9][A-Z0-9/._]*$/.test(normalized)) invalid('Enter a valid registration number.');
  const uniqueValues = new Set(['number:' + normalized,
    'email:' + info.organizationEmail, 'email:' + info.personEmail]);
  const locks = [...uniqueValues].map((key) => db.collection('registrationUniqueness')
    .doc(createHash('sha256').update(key).digest('hex')));
  await db.runTransaction(async (tx) => {
    const [registration, ...duplicates] = await tx.getAll(ref, ...locks);
    if (registration.exists) return;
    if (duplicates.some((snapshot) => snapshot.exists)) {
      throw new HttpsError('already-exists', 'That registration number or email is already registered.');
    }
    for (const lock of locks) tx.create(lock, {uid: user.uid});
    tx.create(ref, {...info, status: 'PENDING', submittedAt: FieldValue.serverTimestamp()});
  });
  return {submitted: true};
});

exports.listRegistrations = endpoint(async (call) => {
  await admin(call);
  const filter = call.data?.status;
  if (!['ALL', 'PENDING', 'APPROVED', 'REJECTED', 'SUSPENDED'].includes(filter)) invalid('Invalid filter.');
  const after = call.data?.after;
  let query = requests.orderBy('__name__');
  if (filter !== 'ALL') query = query.where('status', '==', filter);
  if (after) query = query.startAfter(requestRef({id: after}));
  const page = await query.limit(50).get();
  return {requests: page.docs.map(serialize), next: page.size === 50 ? page.docs.at(-1).id : null};
});

exports.reviewRegistration = endpoint(async (call) => {
  const reviewer = await admin(call);
  const ref = requestRef(call.data);
  const action = field(call.data, 'action', 30);
  const remark = field(call.data, 'remark', 1000, true);
  await db.runTransaction(async (tx) => {
    const snapshot = await tx.get(ref);
    if (!snapshot.exists) throw new HttpsError('not-found', 'Registration not found.');
    const data = snapshot.data();
    const audit = {updatedAt: FieldValue.serverTimestamp(), reviewedBy: reviewer.uid};
    const transitions = {
      APPROVE: {from: 'PENDING', to: 'APPROVED'},
      REJECT: {from: 'PENDING', to: 'REJECTED'},
      SUSPEND: {from: 'APPROVED', to: 'SUSPENDED'},
      RESTORE: {from: 'SUSPENDED', to: 'APPROVED'},
    };
    const transition = Object.hasOwn(transitions, action) ? transitions[action] : null;
    if (!transition || transition.from !== data.status) invalid('This action is unavailable for the current status.');
    if (['REJECT', 'SUSPEND'].includes(action) && !remark) invalid('Enter a reason.');
    tx.update(ref, {status: transition.to, decisionRemark: remark, ...audit});
    tx.create(ref.collection('audit').doc(), {
      action, remark, reviewer: reviewer.uid, status: transition.to, at: FieldValue.serverTimestamp(),
    });
  });
  return serialize(await ref.get());
});
