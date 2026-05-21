import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:intl/intl.dart';
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flare_new/views/pages/video_player_page.dart';
import 'package:video_player/video_player.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  late Stream<QuerySnapshot> _activeReportsStream;

  @override
  void initState() {
    super.initState();
    _refreshFeed();
  }

  // Updated to return Future<void> for the RefreshIndicator
  Future<void> _refreshFeed() async {
    setState(() {
      _activeReportsStream = FirebaseFirestore.instance
          .collection('fire_events')
          .where('status', whereIn: [
            'verification',
            'reported',
            'verified',
            'responding',
            'on_scene', 
            'under_control',
            'fire_out',
            'false_alarm'
          ])
          .where('reportedAt',
              isGreaterThan: DateTime.now().subtract(const Duration(days: 2)))
          .orderBy('reportedAt', descending: true)
          .snapshots();
    });
    
    // Optional: Adds a tiny delay so the refresh animation shows smoothly
    await Future.delayed(const Duration(milliseconds: 500));
  }

  // --- Helper functions ---
  Timestamp getStartOfDay() {
    final now = DateTime.now();
    final startOfDay = DateTime(now.year, now.month, now.day);
    return Timestamp.fromDate(startOfDay);
  }

  Timestamp getEndOfDay() {
    final now = DateTime.now();
    final endOfDay = DateTime(now.year, now.month, now.day + 1);
    return Timestamp.fromDate(endOfDay);
  }

  String timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return 'unknown time';
    final DateTime date = timestamp.toDate();
    final Duration diff = DateTime.now().difference(date);
    if (diff.inDays > 7) {
      return DateFormat.yMd().add_jm().format(date.toLocal());
    } else if (diff.inDays >= 1) {
      return '${diff.inDays} day${diff.inDays == 1 ? '' : 's'} ago';
    } else if (diff.inHours >= 1) {
      return '${diff.inHours} hour${diff.inHours == 1 ? '' : 's'} ago';
    } else if (diff.inMinutes >= 1) {
      return '${diff.inMinutes} minute${diff.inMinutes == 1 ? '' : 's'} ago';
    } else {
      return 'just now';
    }
  }

  @override
  Widget build(BuildContext context) {
    final Timestamp startOfToday = getStartOfDay();
    final Timestamp endOfToday = getEndOfDay();

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leading: Padding(
          padding: const EdgeInsets.all(8.0),
          child: Image.asset(
            'assets/images/SplashScreen.png',
            fit: BoxFit.contain,
          ),
        ),
        title: const Text(
          'Flare Alert',
          style: TextStyle(
            fontSize: 28,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: StreamBuilder<QuerySnapshot>(
        stream: _activeReportsStream,
        builder: (context, activeSnapshot) {
          int activeCount = 0;
          if (activeSnapshot.hasData) {
            activeCount = activeSnapshot.data!.docs
                .where((doc) => doc['status'] != 'false_alarm')
                .length;
          }

          // Added RefreshIndicator wrapping the scrollable view
          return RefreshIndicator(
            onRefresh: _refreshFeed,
            color: Colors.red, // Sets the loading spinner color
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(), // Ensures pull-to-refresh works even if feed is empty/short
              child: Padding(
                padding: const EdgeInsets.all(16.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- Active Emergencies Card ---
                    Card(
                      elevation: 4,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      color: Colors.red.shade50,
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16.0, vertical: 16.0),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            const Text(
                              'Active Emergencies',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: Colors.red,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              activeSnapshot.connectionState ==
                                      ConnectionState.waiting
                                  ? '...'
                                  : activeCount.toString(),
                              style: TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w900,
                                color: Colors.red.shade700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'Reported in the last 48 hours',
                              style: TextStyle(
                                fontSize: 13,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // --- Row for Stats Cards ---
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Card(
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 16.0, horizontal: 12.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  const Icon(Icons.people_alt_rounded,
                                      color: Colors.blue, size: 30),
                                  const SizedBox(height: 8),
                                  StreamBuilder<QuerySnapshot>(
                                    stream: FirebaseFirestore.instance
                                        .collection('users')
                                        .where('role', isEqualTo: 'volunteer')
                                        .where('isOnline', isEqualTo: true)
                                        .snapshots(),
                                    builder: (context, snapshot) {
                                      int count = 0;
                                      if (snapshot.hasData) {
                                        count = snapshot.data!.docs.length;
                                      }
                                      return Text(
                                        snapshot.connectionState ==
                                                ConnectionState.waiting
                                            ? '...'
                                            : count.toString(),
                                        style: TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.blue.shade700,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Volunteers Online',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12.0),
                        Expanded(
                          child: Card(
                            elevation: 4,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                  vertical: 16.0, horizontal: 12.0),
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: <Widget>[
                                  const Icon(Icons.check_circle_outline_rounded,
                                      color: Colors.green, size: 30),
                                  const SizedBox(height: 8),
                                  StreamBuilder<QuerySnapshot>(
                                    stream: FirebaseFirestore.instance
                                        .collection('fire_events')
                                        .where('status', isEqualTo: 'resolved')
                                        .where('resolvedAt',
                                            isGreaterThanOrEqualTo: startOfToday)
                                        .where('resolvedAt',
                                            isLessThan: endOfToday)
                                        .snapshots(),
                                    builder: (context, snapshot) {
                                      int count = 0;
                                      if (snapshot.hasData) {
                                        count = snapshot.data!.docs.length;
                                      }
                                      return Text(
                                        snapshot.connectionState ==
                                                ConnectionState.waiting
                                            ? '...'
                                            : count.toString(),
                                        style: TextStyle(
                                          fontSize: 24,
                                          fontWeight: FontWeight.w900,
                                          color: Colors.green.shade700,
                                        ),
                                      );
                                    },
                                  ),
                                  const SizedBox(height: 4),
                                  const Text(
                                    'Resolved Today',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: Colors.black87,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),

                    // --- Emergency Feed Section Header ---
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: const [
                            Text(
                              'Emergency Feed',
                              style: TextStyle(
                                fontSize: 20,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            SizedBox(height: 2),
                            Text(
                              'Updates from the last 48 hours',
                              style: TextStyle(fontSize: 14, color: Colors.grey),
                            ),
                          ],
                        ),
                        // Removed the manual OutlinedButton.icon Refresh button here
                      ],
                    ),
                    const SizedBox(height: 16),

                    // --- Emergency Feed List ---
                    _buildEmergencyFeed(activeSnapshot),
                    const SizedBox(height: 20),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildEmergencyFeed(AsyncSnapshot<QuerySnapshot> snapshot) {
    if (snapshot.connectionState == ConnectionState.waiting) {
      return const Center(
          child: Padding(
        padding: EdgeInsets.all(20.0),
        child: CircularProgressIndicator(),
      ));
    }
    if (snapshot.hasError) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 20.0),
          child: Text(
            'Error loading emergency feed.\n${snapshot.error}',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.red.shade700),
          ),
        ),
      );
    }
    if (!snapshot.hasData || snapshot.data!.docs.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 40),
        child: Center(
          child: Column(
            children: [
              Icon(Icons.check_circle_outline,
                  color: Colors.green[700], size: 50),
              const SizedBox(height: 10),
              const Text(
                'No Active Emergencies',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const Text(
                'All clear for now.',
                style: TextStyle(fontSize: 14, color: Colors.grey),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(), // Scroll handled by the parent SingleChildScrollView
      itemCount: snapshot.data!.docs.length,
      itemBuilder: (context, index) {
        var doc = snapshot.data!.docs[index];
        var data = doc.data() as Map<String, dynamic>? ?? {};

        String fireType = data['fireType'] as String? ?? 'other';
        Timestamp? timestamp = data['reportedAt'] as Timestamp?;
        GeoPoint? location = data['location'] as GeoPoint?;
        String status = data['status'] as String? ?? 'unknown';
        String? videoURL = data['videoURL'] as String?;
        String? photoURL = data['photoURL'] as String?;
        
        String reporterRole = data['reporterRole'] as String? ?? 'citizen';

        // --- Counters ---
        int onSceneCount =
            (data['onSceneVolunteerIds'] as List<dynamic>?)?.length ?? 0;

        Map<String, dynamic> addressMap =
            data['address'] as Map<String, dynamic>? ?? {};
        String street = addressMap['street'] ?? '';
        String barangay = addressMap['barangay'] ?? '';
        String city = addressMap['city'] ?? '';
        String fullAddress =
            [street, barangay, city].where((s) => s.isNotEmpty).join(', ');

        String locationStr = "Location not available";
        if (fullAddress.isNotEmpty) {
          locationStr = fullAddress;
        } else if (location != null) {
          locationStr =
              "${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}";
        }

        bool isVideo = videoURL != null && videoURL.isNotEmpty;
        
        // Ensure first letter of role is capitalized safely
        String displayRole = reporterRole.isNotEmpty 
            ? '${reporterRole[0].toUpperCase()}${reporterRole.substring(1)}' 
            : 'Citizen';

        return Card(
          elevation: 2,
          margin: const EdgeInsets.only(bottom: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16), 
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Video/Image Thumbnail ---
              GestureDetector(
                onTap: () {
                  if (isVideo) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) =>
                            VideoPlayerPage(videoUrl: videoURL),
                      ),
                    );
                  }
                },
                child: isVideo
                    ? Stack(
                        alignment: Alignment.center,
                        children: [
                          VideoThumbnail(videoUrl: videoURL),
                          Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.5),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.play_arrow,
                                color: Colors.white, size: 40),
                          ),
                        ],
                      )
                    : CachedNetworkImage(
                        imageUrl: photoURL ??
                            "https://via.placeholder.com/400x300.png?text=No+Media",
                        height: 180,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Container(
                          height: 180,
                          color: Colors.grey[200],
                          child: const Center(
                              child: CircularProgressIndicator()),
                        ),
                        errorWidget: (context, url, error) => Container(
                          height: 180,
                          color: Colors.grey[200],
                          child: const Icon(Icons.broken_image,
                              color: Colors.grey, size: 40),
                        ),
                      ),
              ),

              // --- NEW DETAILS SECTION DESIGN ---
              Container(
                color: Colors.grey.shade300, 
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // --- Left Icon (Big Fire Type Icon) ---
                    Padding(
                      padding: const EdgeInsets.only(top: 4.0),
                      child: Icon(
                        _getFireTypeIcon(fireType),
                        color: Colors.black87, 
                        size: 36, 
                      ),
                    ),
                    const SizedBox(width: 14),
                    
                    // --- Right Details Column ---
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Top Row: Title & Badge
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: Text(
                                  _formatTitle(fireType),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold, 
                                    fontSize: 24, 
                                    color: Colors.black87,
                                    height: 1.1,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              _buildTag(status, _getStatusColor(status)),
                            ],
                          ),
                          const SizedBox(height: 10),
                          
                          // Row: Location (Uses Location Pin)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(Icons.location_on_outlined, size: 18, color: Colors.black87),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  locationStr,
                                  style: const TextStyle(color: Colors.black87, fontSize: 14, fontWeight: FontWeight.w500),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 2,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          
                          // Row: Reporter (Uses dynamic User Icon)
                          Row(
                            children: [
                              Icon(
                                reporterRole.toLowerCase() == 'volunteer' 
                                    ? Icons.verified_user_outlined 
                                    : Icons.person_outline,
                                size: 18, 
                                color: Colors.black87
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  'Reported by $displayRole',
                                  style: const TextStyle(
                                    fontSize: 14, 
                                    fontWeight: FontWeight.bold,
                                    color: Colors.black87
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          
                          // Row: Time & On Scene Count
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  const Icon(Icons.access_time, size: 18, color: Colors.black87),
                                  const SizedBox(width: 6),
                                  Text(timeAgo(timestamp),
                                      style: const TextStyle(color: Colors.black87, fontSize: 14)),
                                ],
                              ),
                              // On Scene Count (Voting removed)
                              Row(
                                children: [
                                  const Icon(Icons.groups_outlined, size: 22, color: Colors.black87), 
                                  const SizedBox(width: 4),
                                  Text(
                                    '$onSceneCount On Scene',
                                    style: const TextStyle(
                                        color: Colors.black87,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  // --- Helper functions ---
  IconData _getFireTypeIcon(String? fireType) {
    if (fireType == null) return Icons.warning_amber;
    switch (fireType.toLowerCase()) {
      case 'structure':
        return Icons.home;
      case 'vehicle':
        return Icons.directions_car;
      case 'wildland':
        return Icons.forest;
      case 'other':
        return Icons.warning_amber;
      default:
        return Icons.warning_amber;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Icons.hourglass_top;
      case 'reported':
        return Icons.error_outline;
      case '1st alarm':
        return Icons.fireplace;
      case '2nd alarm':
        return Icons.fireplace;
      case '3rd alarm':
        return Icons.whatshot;
      case 'responding':
        return Icons.timelapse;
      case 'verification':
        return Icons.shield;
      case 'on_scene':
        return Icons.shield;
      case 'under_control':
        return Icons.check;
      case 'fire_out':
        return Icons.check_circle_outline;
      case 'resolved':
        return Icons.check_circle;
      case 'false_alarm':
        return Icons.notifications_off_outlined;
      default:
        return Icons.help_outline;
    }
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending':
        return Colors.grey.shade600;
      case 'reported':
        return Colors.red;
      case '1st alarm':
        return Colors.red.shade700;
      case '2nd alarm':
        return Colors.red.shade800;
      case '3rd alarm':
        return Colors.red.shade900;
      case 'responding':
        return Colors.orange;
      case 'verification':
        return Colors.blue.shade600;
      case 'on_scene':
        return Colors.blue.shade600;
      case 'under_control':
        return Colors.teal.shade700;
      case 'fire_out':
        return Colors.green.shade600;
      case 'resolved':
        return Colors.green;
      case 'false_alarm':
        return Colors.grey.shade700;
      default:
        return Colors.grey;
    }
  }

  Widget _buildTag(String text, Color color) {
    String displayText = text;
    if (text == 'pending') displayText = 'Verifying';
    if (text == 'reported') displayText = 'new';
    if (text == '1st alarm') displayText = '1st Alarm';
    if (text == '2nd alarm') displayText = '2nd Alarm';
    if (text == '3rd alarm') displayText = '3rd Alarm';
    if (text == 'responding') displayText = 'active';
    if (text == 'on_scene') displayText = 'Verification';
    if (text == 'verification') displayText = 'Verification';
    if (text == 'under_control') displayText = 'Controlled';
    if (text == 'fire_out') displayText = 'Fire Out';
    if (text == 'resolved') displayText = 'cleared';
    if (text == 'false_alarm') displayText = 'False Alarm';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), 
      decoration: BoxDecoration(
          color: color.withOpacity(0.15),
          borderRadius: BorderRadius.circular(6), 
          border: Border.all(color: color.withOpacity(0.3), width: 1)),
      child: Text(
        displayText, 
        style: TextStyle(color: color, fontSize: 13, fontWeight: FontWeight.bold),
      ),
    );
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

// --- NEW HELPER WIDGET FOR VIDEO PREVIEW ---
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
      }).catchError((error) {
        debugPrint("Video initialization failed: $error");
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
        color: Colors.black12,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
  }
}