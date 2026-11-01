// Laadt seed.json in Firestore. Overschrijft documenten met hetzelfde ID.
//
// Gebruik:
//   cd firebase/seed
//   npm install firebase-admin
//   export GOOGLE_APPLICATION_CREDENTIALS=/pad/naar/serviceAccountKey.json   (Windows: set ...)
//   node seed.js

const admin = require('firebase-admin');
const data = require('./seed.json');

admin.initializeApp({ credential: admin.credential.applicationDefault() });
const db = admin.firestore();

(async () => {
  for (const [collection, docs] of Object.entries(data)) {
    const batch = db.batch();
    for (const [id, doc] of Object.entries(docs)) {
      batch.set(db.collection(collection).doc(id), doc);
    }
    await batch.commit();
    console.log(`${collection}: ${Object.keys(docs).length} documenten`);
  }
  console.log('Klaar.');
})().catch((e) => {
  console.error(e);
  process.exit(1);
});
