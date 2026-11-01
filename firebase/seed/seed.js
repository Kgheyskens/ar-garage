// Laadt seed.json in Firestore. Overschrijft documenten met hetzelfde ID.
//
// Gebruik (Windows cmd):
//   cd firebase\seed
//   npm install firebase-admin
//   set GOOGLE_APPLICATION_CREDENTIALS=D:\pad\naar\ar-garage-key.json
//   node seed.js

const { initializeApp, applicationDefault } = require('firebase-admin/app');
const { getFirestore } = require('firebase-admin/firestore');
const data = require('./seed.json');

initializeApp({ credential: applicationDefault() });
const db = getFirestore();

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
