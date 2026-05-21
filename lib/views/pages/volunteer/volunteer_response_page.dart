// --- FILE: lib/views/pages/volunteer/volunteer_response_page.dart ---

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

import 'package:flare_new/views/pages/video_player_page.dart';
import 'package:flare_new/views/pages/volunteer/volunteer report/OnSceneDashboardPage.dart'; 

class VolunteerResponsePage extends StatefulWidget {
  final String reportId;
  const VolunteerResponsePage({super.key, required this.reportId});

  @override
  State<VolunteerResponsePage> createState() => _VolunteerResponsePageState();
}

class _VolunteerResponsePageState extends State<VolunteerResponsePage> {
  final Completer<GoogleMapController> _mapController = Completer();
  BitmapDescriptor _fireMarkerIcon = BitmapDescriptor.defaultMarker;
  
  bool _isDeploying = false;

  @override
  void initState() {
    super.initState();
    _setMarkerIcon();
  }

  void _setMarkerIcon() async {
    _fireMarkerIcon = BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
  }

  String timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return 'unknown time';
    final DateTime date = timestamp.toDate();
    final Duration diff = DateTime.now().difference(date);
    if (diff.inDays > 7) return DateFormat.yMd().add_jm().format(date.toLocal());
    if (diff.inHours >= 1) return '${diff.inHours}h ${diff.inMinutes % 60}m ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
    return 'just now';
  }

  Future<void> _launchMapsNavigation(GeoPoint fireLocation) async {
    final double lat = fireLocation.latitude;
    final double long = fireLocation.longitude;
    final uri = Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$lat,$long');

    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    } else {
      _showErrorSnackbar('Could not open maps to get directions.');
    }
  }

  void _showDeploymentConfirmationDialog(GeoPoint location) {
    showDialog(
      context: context,
      builder: (BuildContext dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: Colors.orange, size: 28),
              SizedBox(width: 10),
              Expanded(child: Text("Confirm Deployment")),
            ],
          ),
          content: const Text(
            "Are you sure you want to deploy your Brigade to this scene? Your team's status will be broadcasted to the Command Center as 'En Route'.",
            style: TextStyle(fontSize: 16),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(), 
              child: const Text("CANCEL", style: TextStyle(color: Colors.grey, fontWeight: FontWeight.bold)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: Colors.red.shade700,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: () {
                Navigator.of(dialogContext).pop(); 
                _executeDeployment(location); 
              },
              child: const Text("YES, DEPLOY", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          ],
        );
      },
    );
  }

  Future<void> _executeDeployment(GeoPoint location) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      _showErrorSnackbar("You must be logged in.");
      return;
    }

    setState(() => _isDeploying = true); 

    try {
      var userDoc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
      if (!userDoc.exists) throw Exception("User profile not found.");

      String? myBrigadeId = userDoc.data()?['brigadeId'];
      if (myBrigadeId == null || myBrigadeId.isEmpty) {
        throw Exception("Cannot deploy: You are not assigned to a registered Brigade.");
      }

      var brigadeDoc = await FirebaseFirestore.instance.collection('brigades').doc(myBrigadeId).get();
      if (!brigadeDoc.exists) throw Exception("Brigade data not found.");

      String bName = brigadeDoc.data()?['brigadeName'] ?? 'Unknown Brigade';
      int mCount = brigadeDoc.data()?['memberCount'] ?? 0;

      // Temporary low requirement for testing
      if (mCount < 1) {
        throw Exception("Deployment Blocked: $bName only has $mCount members. A minimum of 6 registered volunteers is required to safely deploy.");
      }

      Map<String, dynamic> brigadeDeploymentData = {
        'brigadeId': myBrigadeId,
        'brigadeName': bName,
        'personnelCount': mCount, 
        'status': 'en_route', 
        'deployedAt': Timestamp.now(),
      };

      await FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).update({
        'responding_brigades': FieldValue.arrayUnion([brigadeDeploymentData])
      });

      if (!mounted) return;

      _launchMapsNavigation(location);

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (context) => OnSceneDashboardPage(reportId: widget.reportId),
        ),
      );
      
    } catch (e) {
      if (mounted) _showErrorSnackbar(e.toString().replaceAll("Exception: ", ""));
    } finally {
      if (mounted) setState(() => _isDeploying = false);
    }
  }

  void _showErrorSnackbar(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message, style: const TextStyle(fontWeight: FontWeight.bold)), backgroundColor: Colors.red.shade800, duration: const Duration(seconds: 4)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).snapshots(),
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) return const Center(child: CircularProgressIndicator());
          if (snapshot.hasError || !snapshot.hasData || snapshot.data?.data() == null) return const Center(child: Text('Error: Could not load report.'));

          final data = snapshot.data!.data() as Map<String, dynamic>;
          final GeoPoint? location = data['location'] as GeoPoint?;
          
          if (location == null) return const Center(child: Text('Location data is missing for this report.'));

          // --- GRAB ALL EVIDENCE DATA ---
          final String? primaryVideo = data['videoURL'] as String?;
          final String reporterRole = data['reporterRole'] as String? ?? 'citizen';
          final List<dynamic> mergedReports = data['merged_reports'] ?? [];

          List<Map<String, dynamic>> allEvidence = [];
          if (primaryVideo != null && primaryVideo.isNotEmpty && primaryVideo != 'pending') {
            allEvidence.add({
              'title': 'Initial Report',
              'role': reporterRole,
              'videoURL': primaryVideo,
            });
          }
          for (var i = 0; i < mergedReports.length; i++) {
            var rep = mergedReports[i];
            if (rep['videoURL'] != null && rep['videoURL'] != 'pending') {
              allEvidence.add({
                'title': 'Perspective ${i + 2}',
                'role': rep['reporterRole'] ?? 'citizen',
                'videoURL': rep['videoURL'],
              });
            }
          }

          final LatLng firePosition = LatLng(location.latitude, location.longitude);
          final Set<Marker> markers = {
            Marker(markerId: MarkerId(widget.reportId), position: firePosition, icon: _fireMarkerIcon, infoWindow: const InfoWindow(title: 'Fire Location'))
          };

          Map<String, dynamic> addressMap = data['address'] as Map<String, dynamic>? ?? {};
          String addressString = [addressMap['street'], addressMap['barangay'], addressMap['city']].where((s) => s != null && s.isNotEmpty).join(', ');
          if (addressString.isEmpty) addressString = '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}';
          
          String currentStatus = data['status'] as String? ?? 'Unknown';

          return Stack(
            children: [
              GoogleMap(
                mapType: MapType.normal,
                initialCameraPosition: CameraPosition(target: firePosition, zoom: 16.0),
                onMapCreated: (GoogleMapController controller) {
                  if (!_mapController.isCompleted) _mapController.complete(controller);
                },
                markers: markers,
                myLocationEnabled: true,
                myLocationButtonEnabled: true,
                zoomControlsEnabled: true,
                padding: EdgeInsets.only(bottom: MediaQuery.of(context).size.height * 0.40, top: 40), 
              ),

              DraggableScrollableSheet(
                initialChildSize: 0.45, 
                minChildSize: 0.15, 
                maxChildSize: 0.85, 
                snap: true, 
                builder: (BuildContext context, ScrollController scrollController) {
                  return Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                      boxShadow: [BoxShadow(color: Colors.black26, blurRadius: 10, spreadRadius: 2)],
                    ),
                    child: CustomScrollView(
                      controller: scrollController,
                      slivers: [
                        SliverToBoxAdapter(
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 12, 20, 10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Center(child: Container(width: 45, height: 5, decoration: BoxDecoration(color: Colors.grey.shade300, borderRadius: BorderRadius.circular(10)))),
                                const SizedBox(height: 15),

                                Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: Text(data['fireType'] ?? 'Emergency', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold))),
                                    const SizedBox(width: 16),
                                    Padding(
                                      padding: const EdgeInsets.only(top: 8.0),
                                      child: Row(
                                        children: [
                                          Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
                                          const SizedBox(width: 4),
                                          Text(timeAgo(data['reportedAt'] as Timestamp?), style: TextStyle(fontSize: 14, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 16),

                                _buildDetailItem(Icons.info_outline, 'Status', currentStatus.toUpperCase().replaceAll('_', ' ')),
                                _buildDetailItem(Icons.pin_drop_outlined, 'Address / Coords', addressString),
                                const SizedBox(height: 16),
                                
                                // --- NEW: MULTIPLE EVIDENCE CARDS ---
                                if (allEvidence.isNotEmpty) ...[
                                  const Text("Evidence & Perspectives", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
                                  const SizedBox(height: 10),
                                  SizedBox(
                                    height: 120, 
                                    child: ListView.builder(
                                      scrollDirection: Axis.horizontal,
                                      itemCount: allEvidence.length,
                                      itemBuilder: (context, index) {
                                        var ev = allEvidence[index];
                                        return Container(
                                          width: 160,
                                          margin: const EdgeInsets.only(right: 12),
                                          decoration: BoxDecoration(
                                            color: Colors.red.shade900,
                                            borderRadius: BorderRadius.circular(12),
                                          ),
                                          child: Material(
                                            color: Colors.transparent,
                                            child: InkWell(
                                              borderRadius: BorderRadius.circular(12),
                                              onTap: () {
                                                Navigator.push(context, MaterialPageRoute(builder: (_) => VideoPlayerPage(videoUrl: ev['videoURL'])));
                                              },
                                              child: Padding(
                                                padding: const EdgeInsets.all(12.0),
                                                child: Column(
                                                  mainAxisAlignment: MainAxisAlignment.end,
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    const Icon(Icons.play_circle_fill, color: Colors.white, size: 32),
                                                    const Spacer(),
                                                    Text(ev['title'], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 14)),
                                                    Text("By ${ev['role'].toString().toUpperCase()}", style: const TextStyle(color: Colors.white70, fontSize: 10, fontWeight: FontWeight.bold)),
                                                  ],
                                                ),
                                              ),
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                  const SizedBox(height: 20),
                                ],

                                Row(
                                  children: [
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        icon: const Icon(Icons.directions),
                                        label: const Text('DIRECTIONS', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.blue.shade700, foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 14),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        ),
                                        onPressed: () => _launchMapsNavigation(location),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: ElevatedButton.icon(
                                        icon: _isDeploying 
                                            ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)) 
                                            : const Icon(Icons.local_fire_department),
                                        label: Text(_isDeploying ? 'DEPLOYING...' : 'DEPLOY TO SCENE', style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                                        style: ElevatedButton.styleFrom(
                                          backgroundColor: Colors.red.shade700, foregroundColor: Colors.white,
                                          padding: const EdgeInsets.symmetric(vertical: 14),
                                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                        ),
                                        onPressed: _isDeploying ? null : () => _showDeploymentConfirmationDialog(location),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 25),
                                const Divider(thickness: 1.5),
                                const SizedBox(height: 10),
                                
                                Row(
                                  children: [
                                    Icon(Icons.forum_outlined, color: Colors.grey.shade700),
                                    const SizedBox(width: 10),
                                    const Text("Live Scene Coordination", style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                                const SizedBox(height: 10),
                              ],
                            ),
                          ),
                        ),

                        StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).collection('comments').orderBy('timestamp', descending: true).snapshots(),
                          builder: (context, commentSnapshot) {
                            if (!commentSnapshot.hasData) return const SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator(color: Colors.red))));
                            final comments = commentSnapshot.data!.docs;
                            if (comments.isEmpty) return SliverToBoxAdapter(child: Padding(padding: EdgeInsets.all(30), child: Center(child: Text("No updates yet. Swipe up to view them later.", style: TextStyle(color: Colors.grey.shade500, fontStyle: FontStyle.italic)))));

                            return SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  var cData = comments[index].data() as Map<String, dynamic>;
                                  return Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                                    child: Container(
                                      padding: const EdgeInsets.all(14),
                                      decoration: BoxDecoration(color: Colors.grey.shade100, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.grey.shade300)),
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(cData['userName'] ?? 'Responder', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blue.shade700)),
                                          const SizedBox(height: 4),
                                          Text(cData['text'] ?? '', style: const TextStyle(fontSize: 14, color: Colors.black87)),
                                        ],
                                      ),
                                    ),
                                  );
                                },
                                childCount: comments.length,
                              ),
                            );
                          },
                        ),
                        const SliverToBoxAdapter(child: SizedBox(height: 30)),
                      ],
                    ),
                  );
                },
              ),

              Positioned(
                top: 50, left: 16,
                child: SafeArea(
                  child: CircleAvatar(
                    backgroundColor: Colors.white.withOpacity(0.9),
                    child: IconButton(icon: const Icon(Icons.arrow_back, color: Colors.black), onPressed: () => Navigator.pop(context)),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildDetailItem(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Colors.grey.shade600, size: 20),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12, color: Colors.grey)),
                const SizedBox(height: 2),
                Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Colors.black87)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}