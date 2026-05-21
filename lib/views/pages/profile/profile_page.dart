import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flare_new/views/pages/profile/become_volunteer_page.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flare_new/data/app_data.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:flare_new/views/pages/profile/edit_profile_page.dart';

// --- NEW IMPORT FOR LOGOUT NAVIGATION ---
import 'package:flare_new/Authentication/onboarding.dart'; // Ensure this matches your actual file path!

class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});
  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  // State variables
  String _userName = "User Name";
  String _userEmail = "user@example.com";
  String _userPhone = "N/A";
  String _userAddress = "Address not provided"; 
  String _userRole = "citizen";
  String _verificationStatus = "not_applied";
  int _reportsMade = 0;
  int _hoursVolunteered = 0;
  String? _profilePhotoUrl;

  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchUserData();
  }

  Future<void> _fetchUserData() async {
    final User? firebaseUser = FirebaseAuth.instance.currentUser;

    if (firebaseUser == null) {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
        Navigator.of(context).pushReplacementNamed('/login');
      }
      return;
    }

    try {
      final userDoc = await FirebaseFirestore.instance
          .collection('users')
          .doc(firebaseUser.uid)
          .get();

      if (userDoc.exists) {
        final data = userDoc.data();
        if (mounted) {
          setState(() {
            _profilePhotoUrl = data?['profilePhotoUrl']; 
            _userName =
                data?['username'] ?? firebaseUser.displayName ?? "User Name";
            _userEmail = firebaseUser.email ?? "N/A";
            _userRole = data?['role'] ?? "citizen";
            _verificationStatus = data?['verificationStatus'] ?? "not_applied";
            _userPhone =
                data?['phoneNumber'] ?? firebaseUser.phoneNumber ?? "N/A";
            _userAddress = data?['address'] ?? "Address not provided";
            _reportsMade = data?['reportsMade'] ?? 0;
            _hoursVolunteered = data?['hoursVolunteered'] ?? 0;
          });
        }
      } else {
        if (mounted) {
          // Fallback, just get from auth
          setState(() {
             _profilePhotoUrl = firebaseUser.photoURL; 
            _userName = firebaseUser.displayName ?? "User Name";
            _userEmail = firebaseUser.email ?? "N/A";
            _userPhone = firebaseUser.phoneNumber ?? "N/A";
          });
        }
      }
    } catch (e) {
      print("Error fetching user data: $e");
    } finally {
      if (mounted) {
        setState(() {
          _isLoading = false;
        });
      }
    }
  }

  // --- SAFE LOGOUT CONFIRMATION DIALOG ---
  void _showLogoutConfirmation(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: const Row(
            children: [
              Icon(Icons.logout, color: Colors.red),
              SizedBox(width: 10),
              Text('Log Out'),
            ],
          ),
          content: const Text('Log Out of your account?'),
          actions: <Widget>[
            TextButton(
              onPressed: () {
                Navigator.of(dialogContext).pop(); // Dismiss dialog
              },
              child: const Text('Cancel', style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(); // 1. Dismiss dialog
                _logout(context); // 2. Trigger actual logout safely
              },
              child: const Text('Log Out'),
            ),
          ],
        );
      },
    );
  }

  // --- CRASH-FREE LOGOUT LOGIC ---
  // --- CRASH-FREE LOGOUT LOGIC ---
  void _logout(BuildContext context) async {
    // Show a quick loading spinner
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator(color: Colors.orange)),
    );

    try {
      // 1. Take the radio away before logging them out!
      await FirebaseMessaging.instance.unsubscribeFromTopic('all_volunteers');
      
      // 2. Sign out. (Your AuthGate will instantly detect this and kick them to Onboarding!)
      await FirebaseAuth.instance.signOut();
      
      AppData.navBarCurrentIndexNotifier.value = 0;
      AppData.onboardingCurrentIndexNotifier.value = 0;
      
      // 3. Just remove the loading spinner. AuthGate handles the rest!
      if (mounted) {
        Navigator.pop(context); 
      }
      
    } catch (e) {
      if (mounted) {
        Navigator.pop(context); 
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error logging out: ${e.toString()}')),
        );
      }
    }
  }

  Future<void> _makePhoneCall(String phoneNumber) async {
    final Uri launchUri = Uri(
      scheme: 'tel',
      path: phoneNumber,
    );
    if (await canLaunchUrl(launchUri)) {
      await launchUrl(launchUri);
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not launch $phoneNumber')),
        );
      }
    }
  }

  String _getInitials(String name) {
    if (name.isEmpty) return 'JD';
    List<String> parts = name.split(' ');
    if (parts.length >= 2) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    } else if (parts.isNotEmpty) {
      return parts[0][0].toUpperCase();
    }
    return 'JD';
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        appBar: AppBar(title: const Text('Profile')),
        body: const Center(child: CircularProgressIndicator(color: Colors.orange)),
      );
    }

    final bool isVolunteer = _userRole == 'volunteer';

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Padding(
          padding: const EdgeInsets.all(5.0),
          child: Image.asset(
            'assets/images/SplashScreen.png',
            height: 40,
            width: 40,
            fit: BoxFit.contain,
          ),
        ),
        title: const Text(
          'Flare Alert',
          style: TextStyle(
            fontSize: 30,
            fontWeight: FontWeight.bold,
            fontFamily: 'roboto',
          ),
        ),
      ),
      endDrawer: Drawer(
        child: ListView(
          padding: EdgeInsets.zero,
          children: <Widget>[
            const DrawerHeader(
              decoration: BoxDecoration(
                color: Colors.orange,
              ),
              child: Text(
                'Menu',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 24,
                ),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.edit),
              title: const Text('Edit Profile'),
              onTap: () {
                Navigator.pop(context); // This closes the drawer
                Navigator.push(
                  context,
                  MaterialPageRoute(
                      builder: (context) => const EditProfilePage()),
                ).then((_) {
                  _fetchUserData();
                });
              },
            ),
            ListTile(
              leading: const Icon(Icons.settings),
              title: const Text('Settings'),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Navigate to Settings Page')),
                );
              },
            ),
            ListTile(
              leading: const Icon(Icons.contact_emergency_outlined),
              title: const Text('Edit Emergency Contact'),
              onTap: () {
                Navigator.pop(context);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                      content: Text('Navigate to Edit Contacts Page')),
                );
              },
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.logout, color: Colors.red),
              title: const Text('Log Out', style: TextStyle(color: Colors.red)),
              onTap: () {
                Navigator.pop(context); // Close the drawer first
                _showLogoutConfirmation(context); // Trigger safe dialog
              },
            ),
          ],
        ),
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: <Widget>[
              // --- Profile Identification Section ---
              const SizedBox(height: 20),
              CircleAvatar(
                radius: 60,
                backgroundColor: Colors.blue.shade700,
                backgroundImage: _profilePhotoUrl != null
                    ? NetworkImage(_profilePhotoUrl!)
                    : null,
                child: _profilePhotoUrl == null
                    ? Text(
                        _getInitials(_userName),
                        style: const TextStyle(
                            color: Colors.white,
                            fontSize: 32,
                            fontWeight: FontWeight.bold),
                      )
                    : null,
              ),
              const SizedBox(height: 10),
              Text(
                _userName,
                style: const TextStyle(
                  fontSize: 24,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _userEmail,
                style: const TextStyle(
                  color: Colors.grey,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 20),

              if (isVolunteer)
                Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 24, vertical: 10),
                      decoration: BoxDecoration(
                        color: Colors.red.shade600,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.local_fire_department,
                              size: 18, color: Colors.white),
                          SizedBox(width: 8),
                          Text(
                            'Volunteer',
                            style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: Colors.white),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 30),
                    Row(
                      children: [
                        _buildStatCard('Reports Made', _reportsMade.toString(),
                            Colors.blue.shade700),
                        const SizedBox(width: 15),
                        _buildStatCard(
                            'Hours Volunteered',
                            _hoursVolunteered.toString(),
                            Colors.green.shade600),
                      ],
                    ),
                  ],
                )
              else
                Column(
                  children: [
                    if (_verificationStatus == 'pending')
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                            color: Colors.blue.shade50,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: Colors.blue.shade300)),
                        child: const Text(
                          'Your volunteer application is under review.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                              color: Colors.blue, fontWeight: FontWeight.w500),
                        ),
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (context) =>
                                    const BecomeVolunteerPage(),
                              ),
                            ).then((_) {
                              _fetchUserData();
                            });
                          },
                          icon:
                              const Icon(Icons.person_add_alt_1, size: 20),
                          label: const Text(
                            'Register as Volunteer',
                            style: TextStyle(fontSize: 16),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: Colors.red,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10)),
                            elevation: 2,
                          ),
                        ),
                      ),
                  ],
                ),

              const SizedBox(height: 30),

              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Padding(
                        padding: EdgeInsets.only(left: 12.0, top: 8.0),
                        child: Text(
                          'Personal Information',
                          style: TextStyle(
                            height: 2.0,
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      _buildProfileTile(
                          icon: Icons.person_outline,
                          title: 'Full Name',
                          subtitle: _userName),
                      _buildProfileTile(
                          icon: Icons.email_outlined,
                          title: 'Email',
                          subtitle: _userEmail),
                      _buildProfileTile(
                          icon: Icons.phone_outlined,
                          title: 'Phone Number',
                          subtitle: _userPhone),
                      _buildProfileTile(
                          icon: Icons.location_on_outlined,
                          title: 'Address',
                          subtitle: _userAddress),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),

              // --- EMERGENCY CONTACTS SECTION ---
              Card(
                elevation: 4,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10)),
                child: Padding(
                  padding: const EdgeInsets.all(8.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildSectionTitle(
                          'Emergency Contacts', Icons.phone_in_talk_outlined),
                      _buildContactTile(
                          'Fire Department', '911', () => _makePhoneCall('911')),
                      _buildContactTile('Police Department', '911',
                          () => _makePhoneCall('911')),
                      _buildContactTile(
                          'Emergency Contact',
                          '(555) 987-6543', 
                          () => _makePhoneCall('5559876543')),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  // --- HELPER WIDGETS ---

  Widget _buildProfileTile({
    required IconData icon,
    required String title,
    String? subtitle,
    VoidCallback? onTap,
    Color? iconColor,
  }) {
    return ListTile(
      leading: Icon(icon, color: iconColor ?? Colors.orange),
      title: Text(title),
      subtitle: subtitle != null ? Text(subtitle) : null,
      onTap: onTap,
    );
  }

  Widget _buildSectionTitle(String title, IconData icon) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10.0, top: 5.0, left: 12.0),
      child: Row(
        children: [
          Icon(icon, color: Colors.grey.shade700, size: 20),
          const SizedBox(width: 10),
          Text(
            title,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: Colors.black87,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactTile(String title, String number, VoidCallback onTap) {
    return ListTile(
      leading: const Icon(Icons.call, color: Colors.green),
      title: Text(title),
      trailing: Text(
        number,
        style: TextStyle(
            color: Colors.blue.shade700, fontWeight: FontWeight.bold),
      ),
      onTap: onTap,
    );
  }

  Widget _buildStatCard(String title, String value, Color valueColor) {
    return Expanded(
      child: Card(
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        child: Padding(
          padding: const EdgeInsets.all(20.0),
          child: Column(
            children: [
              Text(
                value,
                style: TextStyle(
                  fontSize: 32,
                  fontWeight: FontWeight.bold,
                  color: valueColor,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey.shade600, fontSize: 14),
              ),
            ],
          ),
        ),
      ),
    );
  }
}