import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flare_new/main.dart' show navigatorKey; 
import 'package:flare_new/views/pages/volunteer/volunteer_response_page.dart';
import 'package:flare_new/views/pages/volunteer/notification/notification.dart';

class NotificationService {
  final FirebaseMessaging _firebaseMessaging = FirebaseMessaging.instance;
  final FlutterLocalNotificationsPlugin _localNotifications = FlutterLocalNotificationsPlugin();

  // --- INITIALIZE ---
  Future<void> initNotifications() async {
    await _firebaseMessaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );

    final fcmToken = await _firebaseMessaging.getToken();
    print("=== FCM TOKEN: $fcmToken ===");

    // Subscribe to topic so you can message all volunteers at once
    await _firebaseMessaging.subscribeToTopic('all_volunteers');

    // Initialize Local Notifications (for Android)
    const AndroidInitializationSettings androidSettings =
        AndroidInitializationSettings('@mipmap/ic_launcher');
        
    const InitializationSettings settings =
        InitializationSettings(android: androidSettings);

    await _localNotifications.initialize(
      settings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        if (response.payload != null) {
          final message = RemoteMessage(data: {'reportId': response.payload});
          handleMessage(message);
        }
      },
    );

    initPushNotifications();
  }

  // --- LISTENER SETUP ---
  Future<void> initPushNotifications() async {
    FirebaseMessaging.instance.getInitialMessage().then(handleMessage);
    FirebaseMessaging.onMessageOpenedApp.listen(handleMessage);

    FirebaseMessaging.onMessage.listen((RemoteMessage message) {
      final notification = message.notification;
      final android = message.notification?.android;
      
      if (notification != null && android != null) {
        _showLocalNotification(message);
        _showInAppDialog(message);
      }
    });
  }

  // --- LOGIC: WHERE TO GO ON TAP (WITH ROLE SECURITY) ---
  Future<void> handleMessage(RemoteMessage? message) async {
    if (message == null) return;

    final user = FirebaseAuth.instance.currentUser;
    if (user == null) return; 

    try {
      final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      final String role = doc.data()?['role'] ?? 'citizen';

      // Block Citizens from accessing Volunteer pages
      if (role != 'volunteer') {
        print("Blocked: Citizens cannot access notification pages.");
        return; 
      }

      if (message.data.containsKey('reportId')) {
        final reportId = message.data['reportId'];
        navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (context) => VolunteerResponsePage(reportId: reportId)),
        );
      } else {
        navigatorKey.currentState?.push(
          MaterialPageRoute(builder: (context) => const NotificationPage()),
        );
      }
    } catch (e) {
      print("Error routing notification: $e");
    }
  }

  // --- PRIVATE: SHOW SYSTEM TRAY NOTIFICATION ---
  Future<void> _showLocalNotification(RemoteMessage message) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'High Importance Notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details = NotificationDetails(android: androidDetails);

    await _localNotifications.show(
      message.hashCode,
      message.notification?.title,
      message.notification?.body,
      details,
      payload: message.data['reportId'], 
    );
  }

  // --- PUBLIC: SHOW MANUAL NOTIFICATION ---
  Future<void> showNotification({String? title, String? body}) async {
    const AndroidNotificationDetails androidDetails = AndroidNotificationDetails(
      'high_importance_channel',
      'High Importance Notifications',
      importance: Importance.max,
      priority: Priority.high,
      playSound: true,
    );
    const NotificationDetails details = NotificationDetails(android: androidDetails);

    await _localNotifications.show(DateTime.now().millisecond, title, body, details);
  }

  // --- PRIVATE: SHOW IN-APP DIALOG ---
  void _showInAppDialog(RemoteMessage message) {
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final title = message.notification?.title ?? 'New Alert';
    final body = message.notification?.body ?? 'Check your dashboard.';
    final reportId = message.data['reportId'];

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
        backgroundColor: Colors.white,
        title: Row(
          children: [
            const Icon(Icons.warning_amber_rounded, color: Colors.red, size: 28),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold))),
          ],
        ),
        content: Text(body, style: const TextStyle(fontSize: 16)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text("Dismiss", style: TextStyle(color: Colors.grey)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: Colors.blue),
            onPressed: () {
              Navigator.pop(context);
              if (reportId != null) {
                navigatorKey.currentState?.push(MaterialPageRoute(builder: (context) => VolunteerResponsePage(reportId: reportId)));
              } else {
                navigatorKey.currentState?.push(MaterialPageRoute(builder: (context) => const NotificationPage()));
              }
            },
            child: const Text("View Details", style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }
}