// Laadt seed.json in Firestore. Overschrijft documenten met hetzelfde ID en
// verwijdert catalogus-documenten (carModels, parts, colors, tracks) die niet meer in seed.json staan.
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
    // oude catalogus-items opruimen (bv. onderdelen die vervangen zijn)
    const existing = await db.collection(collection).listDocuments();
    const stale = existing.filter((ref) => !(ref.id in docs));
    for (const ref of stale) await ref.delete();
    if (stale.length) console.log(`${collection}: ${stale.length} oude documenten verwijderd`);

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
