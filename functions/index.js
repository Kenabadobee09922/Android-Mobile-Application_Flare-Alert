// --- FILE: functions/index.js ---
const { onDocumentWritten } = require("firebase-functions/v2/firestore");
const { onCall, HttpsError } = require("firebase-functions/v2/https");
const admin = require("firebase-admin");

admin.initializeApp();

// Helper Function: Calculates distance in Kilometers between two GeoPoints
function getDistanceInKm(lat1, lon1, lat2, lon2) {
  const R = 6371; // Radius of the earth in km
  const dLat = (lat2 - lat1) * (Math.PI / 180);
  const dLon = (lon2 - lon1) * (Math.PI / 180);
  const a = Math.sin(dLat / 2) * Math.sin(dLat / 2) +
            Math.cos(lat1 * (Math.PI / 180)) * Math.cos(lat2 * (Math.PI / 180)) * Math.sin(dLon / 2) * Math.sin(dLon / 2);
  const c = 2 * Math.atan2(Math.sqrt(a), Math.sqrt(1 - a));
  return R * c; // Distance in km
}

exports.sendEmergencyAlert = onDocumentWritten("fire_events/{eventId}", async (event) => {
  const beforeData = event.data.before.exists ? event.data.before.data() : null;
  const afterData = event.data.after.exists ? event.data.after.data() : null;

  if (!afterData) return null;

  const isNewlyCreated = !beforeData;
  const wasVerifiedBefore = beforeData && beforeData.status === 'verified';
  const isVerifiedNow = afterData.status === 'verified';
  const isVerificationNow = afterData.status === 'verification';

  const fireLoc = afterData.location; // Must be a GeoPoint
  const fireType = afterData.fireType || "Emergency";
  const address = afterData.address?.barangay || afterData.address?.city || "Check Map";

  // ====================================================================
  // PHASE 1: SCOUT DISPATCH (Only nearby volunteers get the Verification Alert)
  // ====================================================================
  if (isNewlyCreated && isVerificationNow) {
    console.log(`New unverified fire at ${address}. Dispatching nearest scouts...`);
    
    // 1. Get all approved volunteers
    const volunteersSnap = await admin.firestore().collection('users')
      .where('role', '==', 'volunteer')
      .where('accountStatus', '==', 'approved') // Make sure this matches your DB!
      .get();

    let targetTokens = [];
    const SCOUT_RADIUS_KM = 3.0; // Sends alert to volunteers within 3 Kilometers

    // 2. Find who is nearby
    volunteersSnap.forEach(doc => {
      if (doc.id === afterData.reportedBy) return; // Skip the reporter themselves
      const volData = doc.data();
      if (volData.lastLocation && volData.fcmToken) {
        const distance = getDistanceInKm(
          fireLoc.latitude, fireLoc.longitude,
          volData.lastLocation.latitude, volData.lastLocation.longitude
        );

        if (distance <= SCOUT_RADIUS_KM) {
          targetTokens.push(volData.fcmToken);
        }
      }
    });

    // 3. Send Targeted Notification
    if (targetTokens.length > 0) {
      const payload = {
        notification: {
          title: "🔎 SCOUT REQUEST: Unverified Fire",
          body: `Report near ${address}. You are nearby, please scout and verify!`,
        },
        data: { reportId: event.params.eventId, click_action: "FLUTTER_NOTIFICATION_CLICK" },
        tokens: targetTokens // Sending ONLY to specific devices!
      };
      
      try {
        await admin.messaging().sendEachForMulticast(payload);
        console.log(`Scout alert sent to ${targetTokens.length} nearby volunteers.`);
      } catch (e) { console.error("Error sending multicast:", e); }
    } else {
      console.log("No volunteers within radius. (Radius expansion logic would go here).");
    }
    return { success: true };
  }

  // ====================================================================
  // PHASE 2: CITY-WIDE DEPLOYMENT (Fire is verified, tell EVERYONE)
  // ====================================================================
  const createdAsVerified = isNewlyCreated && isVerifiedNow;
  const updatedToVerified = !isNewlyCreated && !wasVerifiedBefore && isVerifiedNow;

  if (createdAsVerified || updatedToVerified) {
    console.log(`Incident ${event.params.eventId} VERIFIED! Initiating city-wide broadcast...`);
    
    const payload = {
      notification: { 
        title: `🚨 VERIFIED ${fireType.toUpperCase()} 🚨`, 
        body: `Location: ${address}. All available brigades please respond!`,
      },
      data: { reportId: event.params.eventId, click_action: "FLUTTER_NOTIFICATION_CLICK" },
      topic: "verified_emergencies", // Blasts to the whole city
    };

    try {
      await admin.messaging().send(payload);
      return { success: true };
    } catch (e) { return { error: e.message }; }
  }

  return null;
});

// ... (Keep your arriveOnScene and updateEmergencyStatus functions here) ...