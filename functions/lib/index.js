"use strict";
var __createBinding = (this && this.__createBinding) || (Object.create ? (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    var desc = Object.getOwnPropertyDescriptor(m, k);
    if (!desc || ("get" in desc ? !m.__esModule : desc.writable || desc.configurable)) {
      desc = { enumerable: true, get: function() { return m[k]; } };
    }
    Object.defineProperty(o, k2, desc);
}) : (function(o, m, k, k2) {
    if (k2 === undefined) k2 = k;
    o[k2] = m[k];
}));
var __setModuleDefault = (this && this.__setModuleDefault) || (Object.create ? (function(o, v) {
    Object.defineProperty(o, "default", { enumerable: true, value: v });
}) : function(o, v) {
    o["default"] = v;
});
var __importStar = (this && this.__importStar) || (function () {
    var ownKeys = function(o) {
        ownKeys = Object.getOwnPropertyNames || function (o) {
            var ar = [];
            for (var k in o) if (Object.prototype.hasOwnProperty.call(o, k)) ar[ar.length] = k;
            return ar;
        };
        return ownKeys(o);
    };
    return function (mod) {
        if (mod && mod.__esModule) return mod;
        var result = {};
        if (mod != null) for (var k = ownKeys(mod), i = 0; i < k.length; i++) if (k[i] !== "default") __createBinding(result, mod, k[i]);
        __setModuleDefault(result, mod);
        return result;
    };
})();
Object.defineProperty(exports, "__esModule", { value: true });
exports.countVotes = void 0;
const firestore_1 = require("firebase-functions/v2/firestore");
const admin = __importStar(require("firebase-admin"));
const firestore_2 = require("firebase-admin/firestore");
const logger = __importStar(require("firebase-functions/logger"));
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
exports.countVotes = (0, firestore_1.onDocumentUpdated)("fire_events/{reportId}", async (event) => {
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
        logger.log("No vote change. Exiting function.", { reportId: reportId });
        return null; // Stop the function
    }
    logger.log(`Votes changed for report: ${reportId}`);
    const currentStatus = newData.status;
    // --- Check 2: Count the votes ---
    let firstAlarmVotes = 0;
    let underControlVotes = 0;
    // Loop through all the values (the votes) in the map
    for (const vote of Object.values(newVotes)) {
        if (vote === "1st_alarm")
            firstAlarmVotes++;
        if (vote === "under_control")
            underControlVotes++;
    }
    logger.log(`Votes: ${firstAlarmVotes} (1st Alarm), ${underControlVotes} (Under Control)`, { reportId: reportId });
    // --- Check 3: Apply your status logic ---
    let newStatus = currentStatus;
    let notificationDetails = null;
    const addressMap = newData.address || {};
    const address = addressMap.street || addressMap.barangay || "the location";
    // Logic for 1st Alarm
    if (firstAlarmVotes >= VOTES_FOR_1ST_ALARM &&
        (currentStatus === "on_scene" || currentStatus === "responding" || currentStatus === "pending")) {
        newStatus = "1st Alarm";
        notificationDetails = {
            title: "🔥 1st Alarm Confirmed!",
            body: `A ${newData.fireType || "fire"} at ${address} is now a 1st Alarm.`,
        };
        logger.log(`Threshold met: Changing status to ${newStatus}`, { reportId: reportId });
    }
    // Logic for Under Control
    if (underControlVotes >= VOTES_FOR_UNDER_CONTROL &&
        currentStatus !== "under_control" && currentStatus !== "resolved") {
        newStatus = "under_control";
        notificationDetails = {
            title: "✅ Fire Under Control",
            body: `The ${newData.fireType || "fire"} at ${address} is now Under Control.`,
        };
        logger.log(`Threshold met: Changing status to ${newStatus}`, { reportId: reportId });
    }
    // --- Check 4: Update the document ONLY if the status changed ---
    if (newStatus !== currentStatus) {
        // Get a reference to the report document
        const reportRef = db.collection("fire_events").doc(reportId);
        await reportRef.update({
            status: newStatus,
            lastStatusUpdateAt: firestore_2.FieldValue.serverTimestamp(), // Use imported FieldValue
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
//# sourceMappingURL=index.js.map