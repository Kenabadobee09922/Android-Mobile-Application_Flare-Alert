import 'package:flare_new/data/notifiers.dart';
import 'package:flare_new/views/pages/home/home_page.dart';
import 'package:flare_new/views/pages/location/location_page.dart';
import 'package:flare_new/views/pages/profile/profile_page.dart';
import 'package:flare_new/views/pages/report/report.dart';
import 'package:flare_new/views/pages/volunteer/volunteer_page.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

import '../widgets/navbar_widgets.dart';

class MainWidget extends StatefulWidget {
  const MainWidget({super.key});

  @override
  State<MainWidget> createState() => _MainWidgetState();
}

class _MainWidgetState extends State<MainWidget> with WidgetsBindingObserver {
  String _userRole = 'citizen';
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _fetchUserRole();
    WidgetsBinding.instance.addObserver(this);
    _updateUserStatus(true);
  }

  Future<void> _updateUserStatus(bool isOnline) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        await FirebaseFirestore.instance
            .collection('users')
            .doc(user.uid)
            .set(
          {'isOnline': isOnline},
          SetOptions(merge: true),
        );
      } catch (e) {
        print("Error updating user status: $e");
      }
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    super.didChangeAppLifecycleState(state);
    if (state == AppLifecycleState.resumed) {
      _updateUserStatus(true);
    } else {
      _updateUserStatus(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _updateUserStatus(false);
    super.dispose();
  }

  Future<void> _fetchUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      setState(() {
        _userRole = 'citizen';
        _isLoading = false;
      });
      return;
    }

    try {
      final doc = await FirebaseFirestore.instance
          .collection('users')
          .doc(user.uid)
          .get();

      if (doc.exists) {
        setState(() {
          _userRole = doc.data()?['role'] ?? 'citizen';
        });
      }
    } catch (e) {
      print("Error fetching user role: $e");
    } finally {
      setState(() {
        _isLoading = false;
      });
    }
  }

  static const List<NavigationDestination> _citizenTabs = [
    NavigationDestination(icon: Icon(Icons.location_city), selectedIcon: Icon(Icons.location_city, color: Colors.deepOrangeAccent), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.map), selectedIcon: Icon(Icons.map, color: Colors.deepOrangeAccent), label: 'Map'),
    NavigationDestination(icon: Icon(Icons.add_alarm), selectedIcon: Icon(Icons.add_alarm, color: Colors.deepOrangeAccent), label: 'Report'),
    NavigationDestination(icon: Icon(Icons.person), selectedIcon: Icon(Icons.person, color: Colors.deepOrangeAccent), label: 'Profile'),
  ];

  static const List<NavigationDestination> _volunteerTabs = [
    NavigationDestination(icon: Icon(Icons.location_city), selectedIcon: Icon(Icons.location_city, color: Colors.deepOrangeAccent), label: 'Home'),
    NavigationDestination(icon: Icon(Icons.map), selectedIcon: Icon(Icons.map, color: Colors.deepOrangeAccent), label: 'Map'),
    NavigationDestination(icon: Icon(Icons.add_alarm), selectedIcon: Icon(Icons.add_alarm, color: Colors.deepOrangeAccent), label: 'Report'),
    NavigationDestination(icon: Icon(Icons.people), selectedIcon: Icon(Icons.people, color: Colors.deepOrangeAccent), label: 'Volunteers'),
    NavigationDestination(icon: Icon(Icons.person), selectedIcon: Icon(Icons.person, color: Colors.deepOrangeAccent), label: 'Profile'),
  ];

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    final List<Widget> citizenPages = [
      const HomePage(),
      const LocationPage(),
      const ReportPage(),
      const ProfilePage(),
    ];

    final List<Widget> volunteerPages = [
      const HomePage(),
      const LocationPage(),
      const ReportPage(),
      const VolunteerPage(),
      const ProfilePage(),
    ];

    final bool isVolunteer = _userRole == 'volunteer';
    final List<Widget> pages = isVolunteer ? volunteerPages : citizenPages;
    final List<NavigationDestination> destinations = isVolunteer ? _volunteerTabs : _citizenTabs;

    return ValueListenableBuilder<int>(
      valueListenable: selectedPageNotifier,
      builder: (context, value, child) {
        int currentIndex = value;
        if (currentIndex >= pages.length) {
          currentIndex = 0;
          selectedPageNotifier.value = 0;
        }

        return Scaffold(
          body: pages.elementAt(currentIndex),
          bottomNavigationBar: NavbarWidget(destinations: destinations),
        );
      },
    );
  }
}