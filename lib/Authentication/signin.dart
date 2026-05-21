import 'package:flare_new/Authentication/forgotpassword.dart';
import 'package:flare_new/Authentication/signup.dart';
import 'package:flare_new/home/widget_tree.dart'; 
import 'package:flare_new/services/auth_service.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// --- NEW IMPORTS FOR NOTIFICATIONS & LOCATION ---
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:geolocator/geolocator.dart';

class Signin extends StatefulWidget {
  const Signin({super.key});

  @override
  State<Signin> createState() => _SigninState();
}

class _SigninState extends State<Signin> {
  final TextEditingController emailController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _isLoading = false;

  @override
  void dispose() {
    emailController.dispose();
    passwordController.dispose();
    super.dispose();
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  // --- NEW FUNCTION: SET UP VOLUNTEER FCM & LOCATION ---
  Future<void> _setupVolunteerDevice(String userId) async {
    try {
      // 1. Get FCM Token for push notifications
      String? fcmToken = await FirebaseMessaging.instance.getToken();

      // 2. Get current GPS Location (Wrapped in try/catch so login doesn't fail if location is off)
      Position? pos;
      try {
        pos = await Geolocator.getCurrentPosition(
            desiredAccuracy: LocationAccuracy.medium, 
            timeLimit: const Duration(seconds: 5));
      } catch (e) {
        pos = await Geolocator.getLastKnownPosition();
      }

      GeoPoint? currentLoc;
      if (pos != null) {
        currentLoc = GeoPoint(pos.latitude, pos.longitude);
      }

      // 3. Update Firestore User Profile
      Map<String, dynamic> updates = {};
      if (fcmToken != null) updates['fcmToken'] = fcmToken;
      if (currentLoc != null) updates['lastLocation'] = currentLoc;

      if (updates.isNotEmpty) {
        await FirebaseFirestore.instance.collection('users').doc(userId).update(updates);
      }

      // 4. Subscribe to the Phase 2 City-Wide Alert Topic
      await FirebaseMessaging.instance.subscribeToTopic('verified_emergencies');
      print("Volunteer Device Setup Complete: Subscribed to verified_emergencies.");
    } catch (e) {
      print("Error setting up volunteer device: $e");
      // We don't throw an error here because we still want them to log in successfully
    }
  }

  Future<void> _logIn() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    setState(() => _isLoading = true);

    try {
      // 1. Sign In
      await authService.value.signIn(
        email: emailController.text.trim(),
        password: passwordController.text.trim(),
      );
      
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) throw Exception("Login failed.");

      // 2. Check Firestore
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (!doc.exists) {
        await FirebaseAuth.instance.signOut();
        _showErrorSnackbar("User data not found.");
        return;
      }

      // We grab both the role and the status, and force them to lowercase 
      final String role = (doc.data()?['role'] ?? 'citizen').toString().toLowerCase().trim();
      final String rawStatus = doc.data()?['verificationStatus'] ?? 'pending';
      final String status = rawStatus.toLowerCase().trim();

      // 3. Status Check & Routing
      if (role == 'volunteer' && (status == 'approved' || status == 'verified')) {
        
        // --- TRIGGER DEVICE SETUP FOR VOLUNTEERS ---
        await _setupVolunteerDevice(user.uid);
        
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const MainWidget()), 
            (Route<dynamic> route) => false,
          );
        }
      } else if (role == 'citizen') {
        // Citizens go straight in (No topic subscription)
        if (mounted) {
          Navigator.pushAndRemoveUntil(
            context,
            MaterialPageRoute(builder: (context) => const MainWidget()), 
            (Route<dynamic> route) => false,
          );
        }
      } else if (status == 'pending') {
        _showErrorSnackbar('Account pending approval.');
        await FirebaseAuth.instance.signOut();
      } else if (status == 'declined' || status == 'rejected') {
        _showErrorSnackbar('Account declined.');
        await FirebaseAuth.instance.signOut();
      } else {
        _showErrorSnackbar('Unknown status: "$rawStatus"');
        await FirebaseAuth.instance.signOut();
      }

    } on FirebaseAuthException catch (e) {
      _showErrorSnackbar(e.message ?? "Authentication Error");
    } catch (e) {
      _showErrorSnackbar(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        height: MediaQuery.of(context).size.height,
        width: MediaQuery.of(context).size.width,
        decoration: const BoxDecoration(
          image: DecorationImage(
            image: AssetImage("assets/images/background.png"),
            fit: BoxFit.cover,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Padding(
              padding: EdgeInsets.only(left: 30.0, top: 70),
              child: Text("Hello\nSign In!",
                  style: TextStyle(color: Colors.white, fontSize: 40, fontWeight: FontWeight.bold)),
            ),
            const SizedBox(height: 40.0),
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 50),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.only(topLeft: Radius.circular(50), topRight: Radius.circular(50)),
                ),
                child: Form(
                  key: _formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        TextFormField(
                          controller: emailController,
                          decoration: InputDecoration(
                            hintText: "Enter your email",
                            prefixIcon: const Icon(Icons.email_outlined),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          validator: (val) => (val == null || !val.contains('@')) ? 'Invalid email' : null,
                        ),
                        const SizedBox(height: 20.0),
                        TextFormField(
                          obscureText: true,
                          controller: passwordController,
                          decoration: InputDecoration(
                            hintText: "Enter your password",
                            prefixIcon: const Icon(Icons.lock),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                          ),
                          validator: (val) => (val == null || val.isEmpty) ? 'Enter password' : null,
                        ),
                        const SizedBox(height: 50.0),
                        GestureDetector(
                          onTap: _isLoading ? null : _logIn,
                          child: Container(
                            height: 60,
                            width: MediaQuery.of(context).size.width,
                            decoration: BoxDecoration(
                              image: const DecorationImage(
                                image: AssetImage("assets/images/background.png"), fit: BoxFit.cover),
                              borderRadius: BorderRadius.circular(30),
                            ),
                            child: Center(
                              child: _isLoading
                                  ? const CircularProgressIndicator(color: Colors.white)
                                  : const Text("Log In", style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold)),
                            ),
                          ),
                        ),
                        const SizedBox(height: 5.0),
                        TextButton(
                          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (context) => ForgotPassword())),
                          child: const Text("Forgot Password?", style: TextStyle(color: Color.fromARGB(255, 35, 23, 206), fontSize: 15, fontWeight: FontWeight.bold)),
                        ),
                        SizedBox(height: MediaQuery.of(context).size.height / 10),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Text("Don't have an account? ", style: TextStyle(fontSize: 18)),
                            GestureDetector(
                              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => const Signup())), 
                              child: const Text("SIGN UP", style: TextStyle(color: Colors.blue, fontSize: 18, fontWeight: FontWeight.bold)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}