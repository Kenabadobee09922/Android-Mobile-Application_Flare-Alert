import {onDocumentUpdated} from "firebase-functions/v2/firestore";
import * as admin from "firebase-admin";
import {FieldValue} from "firebase-admin/firestore";
import * as logger from "firebase-functions/logger";

// Initialize the Firebase app
admin.initializeApp();
const db = admin.firestore();

// --- These are your voting rules ---
const VOTES_FOR_1ST_ALARM = 5;
const VOTES_FOR_UNDER_CONTROL = 20;

/**
 * This is a v2 "trigger". It automatically runs
 * ANY time a document in 'fire_events' is updated.
 */
export const countVotes = onDocumentUpdated("fire_events/{reportId}", async (event) => {
  // Get the new and old data
  if (!event.data) {
    logger.log("No data in event, exiting.");
    return null; // Should not happen on an update
  }
  const newData = event.data.after.data();
  const oldData = event.data.before.data();

  // Get the report ID from the event parameters
  const reportId = event.params.reportId;

  // Get the new votes map
  const newVotes = newData.onSceneVotes || {};
  const oldVotes = oldData.onSceneVotes || {};

  // --- Check 1: Did the votes even change? ---
  if (JSON.stringify(newVotes) === JSON.stringify(oldVotes)) {
    logger.log("No vote change. Exiting function.", {reportId: reportId});
    return null; // Stop the function
  }

  logger.log(`Votes changed for report: ${reportId}`);
  const currentStatus = newData.status;

  // --- Check 2: Count the votes ---
  let firstAlarmVotes = 0;
  let underControlVotes = 0;

  // Loop through all the values (the votes) in the map
  for (const vote of Object.values(newVotes)) {
    if (vote === "1st_alarm") firstAlarmVotes++;
    if (vote === "under_control") underControlVotes++;
  }

  logger.log(
    `Votes: ${firstAlarmVotes} (1st Alarm), ${underControlVotes} (Under Control)`, 
    {reportId: reportId}
  );

  // --- Check 3: Apply your status logic ---
  let newStatus = currentStatus;
  let notificationDetails = null;
  
  const addressMap = newData.address || {};
  const address = addressMap.street || addressMap.barangay || "the location";

  // Logic for 1st Alarm
  if (
    firstAlarmVotes >= VOTES_FOR_1ST_ALARM &&
    (currentStatus === "on_scene" || currentStatus === "responding" || currentStatus === "pending")
  ) {
    newStatus = "1st Alarm";
    notificationDetails = {
      title: "🔥 1st Alarm Confirmed!",
      body: `A ${newData.fireType || "fire"} at ${address} is now a 1st Alarm.`,
    };
    logger.log(`Threshold met: Changing status to ${newStatus}`, {reportId: reportId});
  }
  
  // Logic for Under Control
  if (
    underControlVotes >= VOTES_FOR_UNDER_CONTROL &&
    currentStatus !== "under_control" && currentStatus !== "resolved"
  ) {
    newStatus = "under_control";
    notificationDetails = {
      title: "✅ Fire Under Control",
      body: `The ${newData.fireType || "fire"} at ${address} is now Under Control.`,
    };
    logger.log(`Threshold met: Changing status to ${newStatus}`, {reportId: reportId});
  }

  // --- Check 4: Update the document ONLY if the status changed ---
  if (newStatus !== currentStatus) {
    // Get a reference to the report document
    const reportRef = db.collection("fire_events").doc(reportId);

    await reportRef.update({
      status: newStatus,
      lastStatusUpdateAt: FieldValue.serverTimestamp(), // Use imported FieldValue
    });

    // --- Send notification on status change ---
    if (notificationDetails) {
      await admin.messaging().send({
        topic: "all_volunteers", // This sends to everyone
        notification: {
          title: notificationDetails.title,
          body: notificationDetails.body,
        },
        data: {
          reportId: reportId,
          click_action: "FLUTTER_NOTIFICATION_CLICK",
        },
      });
    }
  }
  
  return null; // Function finished
});