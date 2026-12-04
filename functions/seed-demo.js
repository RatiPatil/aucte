const {createHash} = require('node:crypto');
const {initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');
const {getFirestore, FieldValue} = require('firebase-admin/firestore');

const projectId = 'demo-aucte';
const authHost = '127.0.0.1:9099';
const firestoreHost = '127.0.0.1:8085';
const password = 'AucteDemo2026!';

async function findOrCreate(auth, email, displayName) {
  try {
    const user = await auth.getUserByEmail(email);
    return await auth.updateUser(user.uid, {password, disabled: false});
  } catch (error) {
    if (error.code !== 'auth/user-not-found') throw error;
    return auth.createUser({email, password, displayName});
  }
}

async function main() {
  // Only use fixed loopback endpoints, even if production credentials are set.
  process.env.FIREBASE_AUTH_EMULATOR_HOST = authHost;
  process.env.FIRESTORE_EMULATOR_HOST = firestoreHost;
  const app = initializeApp({projectId});
  const auth = getAuth(app);
  const db = getFirestore(app);

  const admin = await findOrCreate(auth, 'admin@aucte.test', 'AUCTE Test Admin');
  await auth.setCustomUserClaims(admin.uid, {...admin.customClaims, superAdmin: true});

  const clinic = await findOrCreate(auth, 'clinic@aucte.test', 'AUCTE Test Practitioner');
  if (clinic.customClaims?.superAdmin) {
    throw new Error('The test clinic already has an administrator role. Use a clean emulator.');
  }
  const registration = db.collection('hospitalRegistrations').doc(clinic.uid);
  const locks = ['number:AUCTEDEMO001', 'email:clinic@aucte.test'].map((key) =>
    db.collection('registrationUniqueness').doc(createHash('sha256').update(key).digest('hex')));
  await db.runTransaction(async (tx) => {
    const [request, ...existingLocks] = await tx.getAll(registration, ...locks);
    if (existingLocks.some((lock) => lock.exists && lock.data().uid !== clinic.uid)) {
      throw new Error('A test registration number or email is already reserved.');
    }
    for (const lock of locks) tx.set(lock, {uid: clinic.uid});
    if (request.exists) {
      tx.update(registration, {status: 'APPROVED', updatedAt: FieldValue.serverTimestamp()});
    } else {
      tx.create(registration, {
        organization: 'AUCTE Sample Clinic', organizationType: 'Clinic',
        registrationNumber: 'AUCTE-DEMO-001', organizationEmail: clinic.email,
        contact: '9999999999', alternate: '', address: 'Sample test address',
        city: 'Pune', state: 'Maharashtra', country: 'India', pin: '411001', website: '',
        personName: 'AUCTE Test Practitioner', designation: 'Practitioner',
        personEmail: clinic.email, mobile: '9999999999',
        status: 'APPROVED', submittedAt: FieldValue.serverTimestamp(),
      });
    }
  });
  console.log('Local Super Admin: admin@aucte.test');
  console.log('Local approved clinic: clinic@aucte.test');
  console.log('Password for both: ' + password);
}
main().catch((error) => {
  console.error('Local setup failed. Start the demo-aucte Auth and Firestore emulators first.');
  console.error(error.message);
  process.exitCode = 1;
});
