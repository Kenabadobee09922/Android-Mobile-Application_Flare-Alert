// --- FILE: lib/views/pages/volunteer_page.dart ---

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:intl/intl.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:video_player/video_player.dart';

import 'package:flare_new/views/pages/volunteer/volunteer_response_page.dart';
import 'package:flare_new/views/pages/volunteer/notification/notification.dart';
import 'package:flare_new/views/pages/volunteer/volunteer report/OnSceneDashboardPage.dart'; 

class VolunteerPage extends StatefulWidget {
  const VolunteerPage({super.key});

  @override
  State<VolunteerPage> createState() => _VolunteerPageState();
}

class _VolunteerPageState extends State<VolunteerPage> {
  Position? _currentPosition;
  bool _isLoadingLocation = true;
  String _locationError = '';

  // Stream uses our clean statuses (No Alarms)
  final Stream<QuerySnapshot> _allActiveEmergenciesStream = FirebaseFirestore
      .instance
      .collection('fire_events')
      .where('status', whereIn: [
        'pending',
        'verification',
        'reported',
        'verified', 
        'responding',
        'on_scene',
        'under_control',
        'fire_out'
      ])
      .where('reportedAt',
          isGreaterThan: DateTime.now().subtract(const Duration(days: 2)))
      .orderBy('reportedAt', descending: true)
      .snapshots();

  @override
  void initState() {
    super.initState();
    _determinePosition();
  }

  Future<void> _determinePosition() async {
    if (!mounted) return;
    setState(() {
      _isLoadingLocation = true;
      _locationError = '';
    });
    try {
      bool serviceEnabled;
      LocationPermission permission;
      serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        throw Exception('Location services disabled. Please enable GPS.');
      }
      permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          throw Exception('Location permissions denied.');
        }
      }
      if (permission == LocationPermission.deniedForever) {
        throw Exception('Location permissions permanently denied.');
      }
      _currentPosition = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _isLoadingLocation = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingLocation = false;
        _locationError = e.toString();
      });
      _showErrorSnackbar(e.toString());
    }
  }

  double _getDistanceInKm(GeoPoint eventLocation) {
    if (_currentPosition == null) {
      return double.infinity;
    }
    double distanceInMeters = Geolocator.distanceBetween(
      _currentPosition!.latitude,
      _currentPosition!.longitude,
      eventLocation.latitude,
      eventLocation.longitude,
    );
    return distanceInMeters / 1000;
  }

  String _formatDistance(double distanceKm) {
    if (distanceKm == double.infinity) {
      return '-- km';
    }
    return '${distanceKm.toStringAsFixed(1)} km';
  }

  // ====================================================================
  // SMART ROUTING LOGIC 
  // ====================================================================
  Future<void> _reviewReport(String eventId, Map<String, dynamic> fireData) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showErrorSnackbar("You must be logged in to respond.");
      return;
    }

    try {
      var userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      String? myBrigadeId = userDoc.data()?['brigadeId'];

      // Check 1: Is my Brigade deployed?
      List<dynamic> respondingBrigades = fireData['responding_brigades'] ?? [];
      bool isMyBrigadeDeployed = false;
      if (myBrigadeId != null) {
        isMyBrigadeDeployed = respondingBrigades.any((b) => b['brigadeId'] == myBrigadeId);
      }

      // Check 2: Am I listed as an Individual Responder?
      List<dynamic> individualResponders = fireData['individual_responders'] ?? [];
      bool amIIndividualResponder = individualResponders.any((r) => r['userId'] == user.uid);

      if (!mounted) return;

      // Smart Route: If I am in EITHER list, send me to the Dashboard!
      if (isMyBrigadeDeployed || amIIndividualResponder) {
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => OnSceneDashboardPage(reportId: eventId)),
        );
      } else {
        // Otherwise, send to the Response page so they can deploy their brigade
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => VolunteerResponsePage(reportId: eventId)),
        );
      }
    } catch (e) {
      if (mounted) {
        _showErrorSnackbar("Failed to route: ${e.toString()}");
      }
    }
  }

  void _showErrorSnackbar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text(message), backgroundColor: Colors.red.shade700),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      // --- UI UPDATE: Solid White Background ---
      backgroundColor: Colors.white, 
      appBar: AppBar(
        title: const Text('Active Emergencies', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black87)),
        backgroundColor: Colors.white,
        elevation: 0, // Flat look
        iconTheme: const IconThemeData(color: Colors.black87),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1.0),
          child: Container(color: Colors.grey.shade200, height: 1.0),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.notifications_none_rounded, size: 28),
            tooltip: "Notifications",
            onPressed: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (context) => const NotificationPage()),
              );
            },
          ),
          IconButton(
            icon: const Icon(Icons.my_location),
            tooltip: "Refresh My Location",
            onPressed: _determinePosition,
          )
        ],
      ),
      body: Column(
        children: [
          if (_isLoadingLocation) const LinearProgressIndicator(color: Colors.orange),
          if (_locationError.isNotEmpty)
            Padding(
              padding: const EdgeInsets.all(8.0),
              child: Text(_locationError,
                  style: const TextStyle(color: Colors.red)),
            ),
          Expanded(
            child: StreamBuilder<QuerySnapshot>(
              stream: _allActiveEmergenciesStream,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting ||
                    _isLoadingLocation) {
                  return const Center(child: CircularProgressIndicator(color: Colors.orange));
                }
                if (snapshot.hasError) {
                  return Center(
                      child: Text('Error loading emergencies: ${snapshot.error}', style: const TextStyle(color: Colors.grey)));
                }
                if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
                  return const Center(
                      child: Text('No active emergencies found within your radius.', style: TextStyle(color: Colors.grey, fontSize: 15)));
                }

                final List<QueryDocumentSnapshot> reportsToShow =
                    snapshot.data!.docs.where((doc) {
                  final data = doc.data() as Map<String, dynamic>;
                  final GeoPoint? location = data['location'] as GeoPoint?;
                  final String status =
                      data['status'] as String? ?? 'pending';

                  if (location == null) {
                    return false;
                  }

                  double distance = _getDistanceInKm(location);

                  if ((status == 'pending' ||
                          status == 'verification' ||
                          status == 'reported') &&
                      distance <= 1.0) {
                    return true;
                  }

                  if ((status == 'verified' || 
                          status == 'responding' ||
                          status == 'on_scene' ||
                          status == 'under_control' ||
                          status == 'fire_out') &&
                      distance <= 10.0) {
                    return true;
                  }

                  return false;
                }).toList();

                if (reportsToShow.isEmpty) {
                  return const Center(
                      child: Text('No active emergencies within your radius.', style: TextStyle(color: Colors.grey, fontSize: 15)));
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16), 
                  itemCount: reportsToShow.length,
                  itemBuilder: (context, index) {
                    var doc = reportsToShow[index];
                    var data = doc.data() as Map<String, dynamic>? ?? {};
                    return _buildEmergencyCard(doc.id, data);
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  // --- UI UPDATE: Redesigned Card based on Image ---
  Widget _buildEmergencyCard(String eventId, Map<String, dynamic> data) {
    String fireType = data['fireType'] as String? ?? 'other';
    GeoPoint? location = data['location'] as GeoPoint?;
    String status = data['status'] as String? ?? 'pending';
    String? photoURL = data['photoURL'] as String?;
    String? videoURL = data['videoURL'] as String?;
    Timestamp? reportedAt = data['reportedAt'] as Timestamp?;
    String reporterRole = data['reporterRole'] as String? ?? 'citizen';

    bool isVideo = videoURL != null && videoURL.isNotEmpty && videoURL != 'pending';

    Map<String, dynamic> addressMap =
        data['address'] as Map<String, dynamic>? ?? {};
    String addressString = [
      addressMap['street'],
      addressMap['barangay'],
      addressMap['city']
    ].where((s) => s != null && s.isNotEmpty).join(', ');

    if (addressString.isEmpty && location != null) {
      addressString =
          "${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}";
    }

    double distanceKm = location != null ? _getDistanceInKm(location) : -1;
    String distanceString = _formatDistance(distanceKm);

    List<dynamic> respondingBrigades = data['responding_brigades'] ?? [];
    List<dynamic> individualResponders = data['individual_responders'] ?? [];
    
    int respondingCount = respondingBrigades.where((b) => b['status'] == 'en_route').length;
    int onSceneCount = respondingBrigades.where((b) => b['status'] == 'on_scene').length + individualResponders.length;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFFCF9F9), // Very slight warm tint to match the clean design
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.grey.shade200),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // --- MEDIA SECTION ---
          ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
            child: Stack(
              alignment: Alignment.center,
              children: [
                isVideo
                    ? VideoThumbnail(videoUrl: videoURL)
                    : CachedNetworkImage(
                        imageUrl: photoURL ??
                            "https://via.placeholder.com/400x300.png?text=No+Media",
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                if (isVideo)
                  Container(
                    width: 50,
                    height: 50,
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.5),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.play_arrow,
                        color: Colors.white, size: 30),
                  ),
                // Dark Verification Pill (Top Right)
                Positioned(
                  top: 12,
                  right: 12,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.7),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      status.toUpperCase().replaceAll('_', ' '),
                      style: const TextStyle(color: Colors.white, fontSize: 10, fontWeight: FontWeight.bold, letterSpacing: 0.5),
                    ),
                  ),
                )
              ],
            ),
          ),
          
          // --- DETAILS SECTION ---
          Padding(
            padding: const EdgeInsets.all(16.0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Title & Distance Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Icon(_getIconForFireType(fireType),
                              color: Colors.deepOrange.shade600, size: 22),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              _formatTitle(fireType),
                              style: const TextStyle(
                                  fontWeight: FontWeight.w900, fontSize: 18, color: Colors.black87),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    // Light Blue Distance Pill
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.blue.shade50,
                        borderRadius: BorderRadius.circular(6)
                      ),
                      child: Text(
                        distanceString,
                        style: TextStyle(
                            color: Colors.blue.shade700,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                
                // Time Row
                Row(
                  children: [
                    Icon(Icons.access_time_rounded, color: Colors.grey.shade500, size: 16),
                    const SizedBox(width: 8),
                    Text(
                      "Reported ${timeAgo(reportedAt)}",
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                
                // Reporter Row
                Row(
                  children: [
                    Icon(
                      reporterRole == 'volunteer' ? Icons.verified : Icons.person_outline, 
                      color: reporterRole == 'volunteer' ? Colors.blue.shade600 : Colors.grey.shade500, 
                      size: 16
                    ),
                    const SizedBox(width: 8),
                    Text(
                      reporterRole == 'volunteer' ? 'Verified Responder Report' : 'Citizen Report (Needs Verification)',
                      style: TextStyle(
                        color: reporterRole == 'volunteer' ? Colors.blue.shade700 : Colors.grey.shade600, 
                        fontSize: 13,
                        fontWeight: reporterRole == 'volunteer' ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                
                // Location Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.location_on_outlined,
                        color: Colors.grey.shade500, size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        addressString,
                        style: TextStyle(
                            color: Colors.grey.shade600, fontSize: 13),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                
                // Responding & On Scene Badges
                Row(
                   children: [
                     _buildStatBadge("${respondingCount} Responding", Colors.orange.shade700, Colors.orange.shade50, Colors.orange.shade200),
                     const SizedBox(width: 10),
                     _buildStatBadge("${onSceneCount} On Scene", Colors.green.shade700, Colors.green.shade50, Colors.green.shade200),
                   ],
                ),
                const SizedBox(height: 16),
                
                // Main Button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFFEF6C00), // Clean dark orange
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () {
                      _reviewReport(eventId, data);
                    },
                    child: const Text('RESPOND / REVIEW',
                        style: TextStyle(
                            fontSize: 14, fontWeight: FontWeight.bold, letterSpacing: 0.5)),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // Custom Stat Badge Builder
  Widget _buildStatBadge(String text, Color textColor, Color bgColor, Color borderColor) {
    // Splits "0 Responding" so we can bold the number
    List<String> parts = text.split(' ');
    String number = parts.isNotEmpty ? parts[0] : '';
    String label = parts.length > 1 ? parts.sublist(1).join(' ') : '';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: borderColor)
      ),
      child: Row(
        children: [
          Text(number, style: TextStyle(fontWeight: FontWeight.bold, color: textColor, fontSize: 13)),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontSize: 12, color: textColor)),
        ],
      ),
    );
  }

  String timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return 'unknown time';
    final DateTime date = timestamp.toDate();
    final Duration diff = DateTime.now().difference(date);
    if (diff.inDays > 7) {
      return DateFormat.yMd().add_jm().format(date.toLocal());
    } else if (diff.inDays >= 1) {
      return '${diff.inDays}d ago';
    } else if (diff.inHours >= 1) {
      return '${diff.inHours}h ago';
    } else if (diff.inMinutes >= 1) {
      return '${diff.inMinutes}m ago';
    } else {
      return 'just now';
    }
  }

  IconData _getIconForFireType(String? fireType) {
    switch (fireType?.toLowerCase()) {
      case 'structure':
        return Icons.home_rounded;
      case 'vehicle':
        return Icons.directions_car_rounded;
      case 'wildland':
        return Icons.forest; 
      case 'other':
        return Icons.warning_amber_rounded;
      default:
        return Icons.local_fire_department;
    }
  }

  String _formatTitle(String fireType) {
    return _formatFireType(fireType);
  }

  String _formatFireType(String? fireType) {
    if (fireType == null) return 'Emergency';
    switch (fireType.toLowerCase()) {
      case 'structure':
        return 'Structure Fire';
      case 'vehicle':
        return 'Vehicle Fire';
      case 'wildland':
        return 'Wildland Fire';
      case 'other':
        return 'Other Emergency';
      default:
        return fireType;
    }
  }
}

class VideoThumbnail extends StatefulWidget {
  final String videoUrl;
  const VideoThumbnail({super.key, required this.videoUrl});

  @override
  State<VideoThumbnail> createState() => _VideoThumbnailState();
}

class _VideoThumbnailState extends State<VideoThumbnail> {
  late VideoPlayerController _controller;
  bool _isInitialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.videoUrl))
      ..initialize().then((_) {
        if (mounted) {
          setState(() {
            _isInitialized = true;
          });
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isInitialized) {
      return SizedBox(
        width: double.infinity,
        height: 180,
        child: FittedBox(
          fit: BoxFit.cover,
          child: SizedBox(
            width: _controller.value.size.width,
            height: _controller.value.size.height,
            child: VideoPlayer(_controller),
          ),
        ),
      );
    } else {
      return Container(
        height: 180,
        width: double.infinity,
        color: Colors.grey.shade200, 
        child: const Center(child: CircularProgressIndicator()),
      );
    }
  }
}