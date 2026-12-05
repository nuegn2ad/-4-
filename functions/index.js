const { onDocumentCreated } = require("firebase-functions/v2/firestore");
const { initializeApp } = require("firebase-admin/app");
const { getFirestore } = require("firebase-admin/firestore");
const { getMessaging } = require("firebase-admin/messaging");

initializeApp();

// Runs whenever the app saves a document in "notifications".
// Sends a push to every device registered for that user.
exports.sendPush = onDocumentCreated(
  { document: "notifications/{id}", region: "asia-northeast3" },
  async (event) => {
    const data = event.data && event.data.data();
    if (!data) return;

    const db = getFirestore();
    const snap = await db
      .collection("fcmTokens")
      .where("userId", "==", data.userId)
      .get();

    const docs = snap.docs.filter((d) => d.get("token"));
    if (docs.length === 0) return;

    const result = await getMessaging().sendEachForMulticast({
      tokens: docs.map((d) => d.get("token")),
      notification: { title: data.title, body: data.body },
      webpush: { notification: { icon: "/icons/Icon-192.png" } },
    });

    // Remove device tokens that are no longer valid.
    const cleanups = [];
    result.responses.forEach((r, i) => {
      if (r.success) return;
      const code = r.error && r.error.code;
      if (
        code === "messaging/registration-token-not-registered" ||
        code === "messaging/invalid-registration-token"
      ) {
        cleanups.push(docs[i].ref.delete());
      }
    });
    await Promise.all(cleanups);
  }
);
