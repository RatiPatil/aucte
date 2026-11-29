const {createHash, randomUUID} = require('node:crypto');
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');
const {getStorage} = require('firebase-admin/storage');
const {onCall, HttpsError} = require('firebase-functions/v2/https');

initializeApp();
const db = getFirestore();
const requests = db.collection('hospitalRegistrations');
const types = [
  'Registration Certificate', 'Clinical Establishment Certificate',
  'Medical License / Authorization', 'NABH Accreditation', 'Other Government Certificate',
];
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
  const data = snapshot.data();
  return {
    ...data, id: snapshot.id,
    submittedAt: data.submittedAt?.toDate().toISOString() ?? null,
    updatedAt: data.updatedAt?.toDate().toISOString() ?? null,
    documents: data.documents.map(({path, ...document}) => document),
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
  const uploads = data.documents;
  if (!Array.isArray(uploads) || uploads.length < 1 || uploads.length > 8) {
    invalid('Upload between 1 and 8 certificates.');
  }
  if (!uploads.some((item) => item?.type === types[0])) {
    invalid('The Hospital / Clinic Registration Certificate is required.');
  }
  const timestamp = new Date().toISOString();
  const attempt = randomUUID();
  const files = uploads.map((item) => {
    const type = field(item, 'type', 100);
    if (!types.includes(type)) invalid('Choose a certificate type.');
    const name = field(item, 'name', 180);
    if (/[\/\\\x00-\x1f\x7f]/.test(name) || !/\.pdf$/i.test(name)) {
      invalid('Upload PDF files with valid file names.');
    }
    const encoded = field(item, 'bytes', 6990512);
    if (!/^[A-Za-z0-9+/]+={0,2}$/.test(encoded) || encoded.length % 4) invalid('Invalid PDF data.');
    const bytes = Buffer.from(encoded, 'base64');
    if (bytes.length > 5 * 1024 * 1024 || bytes.length < 16 ||
        bytes.subarray(0, 5).toString() !== '%PDF-' ||
        !/%%EOF\s*$/.test(bytes.subarray(-1024).toString('latin1'))) {
      invalid('Each certificate must be a nonempty PDF of up to 5 MB.');
    }
    const id = randomUUID();
    return {bytes, document: {
      id, name, type, uploadedAt: timestamp, size: bytes.length,
      status: 'NOT_VERIFIED', remark: '',
      path: 'private-registration/' + user.uid + '/' + attempt + '/' + id + '.pdf',
    }};
  });
  if (files.reduce((sum, item) => sum + item.bytes.length, 0) > 15 * 1024 * 1024) {
    invalid('The combined PDF size must be at most 15 MB.');
  }
  const normalized = info.registrationNumber.normalize('NFKC').toUpperCase().replace(/[\s-]/g, '');
  if (!/^[A-Z0-9][A-Z0-9/._]*$/.test(normalized)) invalid('Enter a valid registration number.');
  const uniqueValues = new Set(['number:' + normalized,
    'email:' + info.organizationEmail, 'email:' + info.personEmail]);
  const locks = [...uniqueValues].map((key) => db.collection('registrationUniqueness')
    .doc(createHash('sha256').update(key).digest('hex')));
  const bucket = getStorage().bucket();
  let committed = false;
  try {
    for (const {bytes, document} of files) {
      await bucket.file(document.path).save(bytes, {
        resumable: false,
        metadata: {contentType: 'application/pdf', cacheControl: 'private, no-store'},
      });
    }
    committed = await db.runTransaction(async (tx) => {
      const snapshots = await tx.getAll(ref, ...locks);
      if (snapshots[0].exists) return false;
      if (snapshots.slice(1).some((snapshot) => snapshot.exists)) {
        throw new HttpsError('already-exists', 'That registration number or email is already registered.');
      }
      for (const lock of locks) tx.create(lock, {uid: user.uid});
      tx.create(ref, {...info, status: 'PENDING', documents: files.map((item) => item.document),
        submittedAt: FieldValue.serverTimestamp()});
      return true;
    });
  } finally {
    if (!committed) {
      // Retain referenced files if the commit succeeded but its acknowledgment was lost.
      const saved = await ref.get();
      const paths = new Set((saved.data()?.documents ?? []).map((document) => document.path));
      await Promise.allSettled(files.filter(({document}) => !paths.has(document.path))
        .map(({document}) => bucket.file(document.path).delete({ignoreNotFound: true})));
    }
  }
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

exports.readCertificate = endpoint(async (call) => {
  await admin(call);
  const snapshot = await requestRef(call.data).get();
  const id = field(call.data, 'documentId', 40);
  const document = snapshot.data()?.documents.find((item) => item.id === id);
  if (!document) throw new HttpsError('not-found', 'Certificate not found.');
  const [bytes] = await getStorage().bucket().file(document.path).download();
  return {name: document.name, bytes: bytes.toString('base64')};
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
    let changes;
    if (action === 'CERTIFICATE') {
      if (data.status !== 'PENDING') invalid('Only pending applications can be edited.');
      const id = field(call.data, 'documentId', 40);
      const status = field(call.data, 'verification', 24);
      if (!['VERIFIED', 'NOT_VERIFIED', 'REQUIRES_CORRECTION'].includes(status)) invalid('Invalid verification status.');
      if (status === 'REQUIRES_CORRECTION' && !remark) invalid('Explain the correction required.');
      if (!data.documents.some((document) => document.id === id)) invalid('Certificate not found.');
      changes = {documents: data.documents.map((document) =>
        document.id === id ? {...document, status, remark} : document)};
    } else {
      const transitions = {
        APPROVE: {from: 'PENDING', to: 'APPROVED'},
        REJECT: {from: 'PENDING', to: 'REJECTED'},
        SUSPEND: {from: 'APPROVED', to: 'SUSPENDED'},
        RESTORE: {from: 'SUSPENDED', to: 'APPROVED'},
      };
      const transition = Object.hasOwn(transitions, action) ? transitions[action] : null;
      if (!transition || transition.from !== data.status) invalid('This action is unavailable for the current status.');
      if (action === 'APPROVE' && data.documents.some((item) => item.status !== 'VERIFIED')) {
        invalid('Verify every uploaded certificate before approval.');
      }
      if (['REJECT', 'SUSPEND'].includes(action) && !remark) invalid('Enter a reason.');
      changes = {status: transition.to, decisionRemark: remark};
    }
    tx.update(ref, {...changes, ...audit});
    tx.create(ref.collection('audit').doc(), {
      action, remark, reviewer: reviewer.uid, at: FieldValue.serverTimestamp(),
      ...(action === 'CERTIFICATE' ? {
        documentId: call.data.documentId, verification: call.data.verification,
      } : {status: changes.status}),
    });
  });
  return serialize(await ref.get());
});
