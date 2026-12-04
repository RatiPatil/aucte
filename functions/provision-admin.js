const {applicationDefault, initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');

async function main() {
  const [projectId, email] = process.argv.slice(2);
  if (!projectId || !email) throw new Error('Usage: node provision-admin.js PROJECT_ID ADMIN_EMAIL');
  const emulatorHost = process.env.FIREBASE_AUTH_EMULATOR_HOST;
  if (projectId === 'demo-aucte') {
    if (emulatorHost !== '127.0.0.1:9099') {
      throw new Error('Set FIREBASE_AUTH_EMULATOR_HOST to 127.0.0.1:9099 for local setup.');
    }
    initializeApp({projectId});
  } else {
    if (emulatorHost) throw new Error('Clear FIREBASE_AUTH_EMULATOR_HOST for hosted setup.');
    initializeApp({credential: applicationDefault(), projectId});
  }
  const auth = getAuth();
  const user = await auth.getUserByEmail(email);
  if (user.disabled || !user.providerData.some((provider) => provider.providerId === 'password')) {
    throw new Error('Select an enabled, dedicated email/password account.');
  }
  await auth.setCustomUserClaims(user.uid, {...user.customClaims, superAdmin: true});
  console.log('Super Admin claim assigned in ' + projectId);
}
main().catch((error) => {
  console.error(error.message);
  process.exitCode = 1;
});
