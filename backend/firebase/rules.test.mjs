// Firestore security rules tests. Run from backend/firebase:
//   npm ci && npx firebase emulators:exec --only firestore --project demo-membership-hub "node --test rules.test.mjs"
import {readFileSync} from 'node:fs';
import {after, before, beforeEach, test} from 'node:test';
import {assertFails, assertSucceeds, initializeTestEnvironment} from '@firebase/rules-unit-testing';
import {Bytes, deleteDoc, doc, getDoc, serverTimestamp, setDoc, writeBatch} from 'firebase/firestore';

let env;
before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-membership-hub',
    firestore: {rules: readFileSync(new URL('./firestore.rules', import.meta.url), 'utf8'), host: '127.0.0.1', port: 8085},
  });
});
after(() => env.cleanup());
beforeEach(() => env.clearFirestore());

const db = (uid) => env.authenticatedContext(uid).firestore();
const meta = (revision, extra = {}) => ({revision, chunks: 1, size: 3, deviceLabel: 'Pixel 9', updatedAt: serverTimestamp(), ...extra});
const chunk = (revision, size = 3) => ({revision, data: Bytes.fromUint8Array(new Uint8Array(size))});

function upload(firestore, uid, revision, {metaData = meta(revision), chunkData = chunk(revision), index = '0'} = {}) {
  const batch = writeBatch(firestore);
  batch.set(doc(firestore, 'backups', uid), metaData);
  batch.set(doc(firestore, 'backups', uid, 'chunks', index), chunkData);
  return batch.commit();
}

async function seed(revision = 5) {
  await env.withSecurityRulesDisabled(async (ctx) => {
    const f = ctx.firestore();
    await setDoc(doc(f, 'backups', 'alice'), {...meta(revision), updatedAt: new Date()});
    await setDoc(doc(f, 'backups', 'alice', 'chunks', '0'), chunk(revision));
  });
}

test('the owner creates a backup with metadata and chunk in one commit', async () => {
  await assertSucceeds(upload(db('alice'), 'alice', 1765184400000));
});

test('nobody else can read, write or delete it, signed in or not', async () => {
  await seed();
  await assertFails(getDoc(doc(db('bob'), 'backups', 'alice')));
  await assertFails(getDoc(doc(db('bob'), 'backups', 'alice', 'chunks', '0')));
  await assertFails(upload(db('bob'), 'alice', 6));
  await assertFails(deleteDoc(doc(db('bob'), 'backups', 'alice')));
  const anon = env.unauthenticatedContext().firestore();
  await assertFails(getDoc(doc(anon, 'backups', 'alice')));
  await assertSucceeds(getDoc(doc(db('alice'), 'backups', 'alice')));
});

test('an update must move the revision forward by exactly one', async () => {
  await seed(5);
  await assertFails(upload(db('alice'), 'alice', 5));
  await assertFails(upload(db('alice'), 'alice', 7));
  await assertFails(upload(db('alice'), 'alice', 4));
  await assertSucceeds(upload(db('alice'), 'alice', 6));
});

test('a chunk must carry the revision written in the same commit', async () => {
  await seed(5);
  await assertFails(upload(db('alice'), 'alice', 6, {chunkData: chunk(5)}));
  await assertFails(setDoc(doc(db('alice'), 'backups', 'alice', 'chunks', '0'), chunk(6)));
});

test('metadata is checked for fields, types, limits and the server time', async () => {
  const f = db('alice');
  await assertFails(upload(f, 'alice', 0));
  await assertFails(upload(f, 'alice', 1, {metaData: meta(1, {email: 'a@example.com'})}));
  await assertFails(upload(f, 'alice', 1, {metaData: meta(1, {chunks: 6})}));
  await assertFails(upload(f, 'alice', 1, {metaData: meta(1, {size: 4194305})}));
  await assertFails(upload(f, 'alice', 1, {metaData: meta(1, {deviceLabel: 'x'.repeat(81)})}));
  await assertFails(upload(f, 'alice', 1, {metaData: meta(1, {updatedAt: new Date(0)})}));
  const {deviceLabel, ...missing} = meta(1);
  await assertFails(upload(f, 'alice', 1, {metaData: missing}));
});

test('chunks are limited in index, fields and size', async () => {
  const f = db('alice');
  await assertFails(upload(f, 'alice', 1, {index: '5'}));
  await assertFails(upload(f, 'alice', 1, {chunkData: {...chunk(1), note: 'x'}}));
  await assertFails(upload(f, 'alice', 1, {chunkData: {revision: 1, data: 'not bytes'}}));
  await assertFails(upload(f, 'alice', 1, {chunkData: chunk(1, 900001)}));
  await assertSucceeds(upload(f, 'alice', 1, {chunkData: chunk(1, 900000)}));
});

test('the owner can delete everything', async () => {
  await seed();
  const f = db('alice');
  const batch = writeBatch(f);
  batch.delete(doc(f, 'backups', 'alice'));
  batch.delete(doc(f, 'backups', 'alice', 'chunks', '0'));
  batch.delete(doc(f, 'backups', 'alice', 'chunks', '4'));
  await assertSucceeds(batch.commit());
});

test('every other path is closed', async () => {
  await assertFails(setDoc(doc(db('alice'), 'users', 'alice'), {a: 1}));
  await assertFails(getDoc(doc(db('alice'), 'feedback', 'x')));
});
