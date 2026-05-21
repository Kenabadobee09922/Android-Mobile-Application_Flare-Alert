import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flare_new/home/widget_tree.dart';
import 'package:flare_new/services/auth_service.dart';
import 'package:flare_new/Authentication/onboarding.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key});

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {

  // --- THE MAGIC: Centralized Notification Logic ---
  Future<void> _handleNotificationSubscription(User? user) async {
    if (user == null) {
      // 1. User is completely logged out. Take the radio away.
      await FirebaseMessaging.instance.unsubscribeFromTopic('all_volunteers');
      debugPrint("AuthGate: Logged out. Unsubscribed from alerts.");
      return;
    }

    try {
      // 2. User is logged in. Let's check their official role in Firestore.
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      
      if (doc.exists && doc.data()?['role'] == 'volunteer') {
        // 3. They are a verified volunteer! Give them the radio.
        await FirebaseMessaging.instance.subscribeToTopic('all_volunteers');
        debugPrint("AuthGate: User is Volunteer! Subscribed to alerts.");
      } else {
        // 4. They are a citizen (or pending). Take the radio away.
        await FirebaseMessaging.instance.unsubscribeFromTopic('all_volunteers');
        debugPrint("AuthGate: User is Citizen. Unsubscribed from alerts.");
      }
    } catch (e) {
      debugPrint("AuthGate Error checking role for notifications: $e");
    }
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<User?>(
      stream: authService.value.authStateChanges,
      builder: (context, snapshot) {
        
        // Every time the auth state changes (login, logout, app open), run the security check
        if (snapshot.connectionState == ConnectionState.active) {
          _handleNotificationSubscription(snapshot.data);
        }

        // If the user is logged in, show the main app
        if (snapshot.hasData) {
          return const MainWidget();
        } else {
          return const Onboarding();
        }
      },
    );
  }
}