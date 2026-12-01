const {randomBytes, randomUUID} = require('node:crypto');
const {readFileSync, writeFileSync} = require('node:fs');
const {join} = require('node:path');
const {homedir} = require('node:os');
const {applicationDefault, initializeApp} = require('firebase-admin/app');
const {getAuth} = require('firebase-admin/auth');

const projectId = 'aucte-test';
const filename = join(homedir(), 'aucte-test-users.local.json');
const options = {encoding: 'utf8', flag: 'wx', mode: 0o600};

async function main() {
  const keyPath = process.env.GOOGLE_APPLICATION_CREDENTIALS;
  if (process.env.FIREBASE_AUTH_EMULATOR_HOST || !keyPath) {
    throw new Error('Set GOOGLE_APPLICATION_CREDENTIALS to an aucte-test key and clear FIREBASE_AUTH_EMULATOR_HOST.');
  }
  const key = JSON.parse(readFileSync(keyPath, 'utf8'));
  if (key.type !== 'service_account' || key.project_id !== projectId) {
    throw new Error('The service account must belong to aucte-test.');
  }
  initializeApp({projectId, credential: applicationDefault()});
  const auth = getAuth();
  // Check project access before writing any passwords.
  await auth.listUsers(1);

  let accounts;
  try {
    accounts = JSON.parse(readFileSync(filename, 'utf8')).accounts;
  } catch (error) {
    if (error.code !== 'ENOENT') throw error;
    accounts = Array.from({length: 10}, (_, index) => {
      const number = String(index + 1).padStart(2, '0');
      return {
        uid: 'aucte-test-' + randomUUID(),
        email: 'demo' + number + '@aucte.test',
        displayName: 'AUCTE Demo ' + number,
        password: 'Au7!' + randomBytes(18).toString('base64url'),
      };
    });
    writeFileSync(filename, JSON.stringify({accounts}, null, 2) + '\n', options);
  }

  for (const account of accounts) {
    const existing = await auth.getUserByEmail(account.email).catch(error => {
      if (error.code === 'auth/user-not-found') return null;
      throw error;
    });
    if (existing) {
      if (existing.uid !== account.uid) {
        throw new Error('Existing account belongs to someone else: ' + account.email);
      }
      console.log('Already created: ' + account.email);
      continue;
    }
    await auth.createUser({...account, emailVerified: true});
    console.log('Created: ' + account.email);
  }
  console.log('Ten test accounts are listed in ' + filename);
}

main().catch(error => {
  console.error(error.message);
  process.exitCode = 1;
});
