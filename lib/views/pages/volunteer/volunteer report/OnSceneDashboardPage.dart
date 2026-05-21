// --- FILE: lib/views/pages/volunteer/volunteer report/OnSceneDashboardPage.dart ---

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:intl/intl.dart';

// Import your Video Player Page
import 'package:flare_new/views/pages/video_player_page.dart';

class OnSceneDashboardPage extends StatefulWidget {
  final String reportId;
  const OnSceneDashboardPage({super.key, required this.reportId});

  @override
  State<OnSceneDashboardPage> createState() => _OnSceneDashboardPageState();
}

class _OnSceneDashboardPageState extends State<OnSceneDashboardPage> {
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  bool _isSubmitting = false;
  final TextEditingController _commentController = TextEditingController();
  
  String? _myBrigadeId;

  @override
  void initState() {
    super.initState();
    _fetchMyBrigadeId();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _fetchMyBrigadeId() async {
    if (_currentUserId.isEmpty) return;
    try {
      var userDoc = await FirebaseFirestore.instance.collection('users').doc(_currentUserId).get();
      if (userDoc.exists && mounted) {
        setState(() {
          _myBrigadeId = userDoc.data()?['brigadeId'];
        });
      }
    } catch (e) {
      debugPrint("Error fetching brigade ID: $e");
    }
  }

  Future<void> _updateVerification(String newStatus) async {
    setState(() => _isSubmitting = true);
    try {
      await FirebaseFunctions.instance.httpsCallable('updateEmergencyStatus').call({
        'reportId': widget.reportId,
        'newStatus': newStatus,
      });
      if (newStatus == 'false_alarm' && mounted) Navigator.pop(context); 
    } catch (e) {
      _showErrorSnackbar("Error updating verification.");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _confirmArrival(List<dynamic> allRespondingBrigades) async {
    if (_myBrigadeId == null) return;
    setState(() => _isSubmitting = true);

    try {
      List<dynamic> updatedBrigades = List.from(allRespondingBrigades);
      int myIndex = updatedBrigades.indexWhere((b) => b['brigadeId'] == _myBrigadeId);
      
      if (myIndex != -1) {
        updatedBrigades[myIndex]['status'] = 'on_scene';
        updatedBrigades[myIndex]['arrivedAt'] = Timestamp.now(); 

        await FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).update({
          'responding_brigades': updatedBrigades,
        });

        _showSuccessSnackbar("Arrival confirmed! Stay safe out there.");
      }
    } catch (e) {
      _showErrorSnackbar("Error confirming arrival.");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  Future<void> _submitComment() async {
    if (_commentController.text.trim().isEmpty) return;
    final String commentText = _commentController.text.trim();
    _commentController.clear(); 
    await _sendQuickComment(commentText);
  }

  Future<void> _sendQuickComment(String text) async {
    if (_currentUserId.isEmpty) return;

    try {
      var userDoc = await FirebaseFirestore.instance.collection('users').doc(_currentUserId).get();
      String realName = "Volunteer";
      String brigadeDisplay = "";

      if (userDoc.exists) {
        var uData = userDoc.data() as Map<String, dynamic>;
        realName = uData['username'] ?? uData['firstName'] ?? "Volunteer";
        
        if (uData['brigadeId'] != null) {
          var bDoc = await FirebaseFirestore.instance.collection('brigades').doc(uData['brigadeId']).get();
          brigadeDisplay = bDoc.data()?['brigadeName'] ?? "";
        }
      }

      String finalNameTag = brigadeDisplay.isNotEmpty ? "$realName ($brigadeDisplay)" : realName;

      await FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).collection('comments').add({
        'text': text,
        'userId': _currentUserId,
        'userName': finalNameTag, 
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      _showErrorSnackbar("Error submitting comment.");
    }
  }

  void _showErrorSnackbar(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message), backgroundColor: Colors.red));
  }

  void _showSuccessSnackbar(String message) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message, style: const TextStyle(fontWeight: FontWeight.bold)), backgroundColor: Colors.green.shade700));
  }

  // --- Helper to format time ---
  String timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return 'unknown time';
    final DateTime date = timestamp.toDate();
    final Duration diff = DateTime.now().difference(date);
    if (diff.inDays > 7) return DateFormat.yMd().add_jm().format(date.toLocal());
    if (diff.inHours >= 1) return '${diff.inHours}h ${diff.inMinutes % 60}m ago';
    if (diff.inMinutes >= 1) return '${diff.inMinutes}m ago';
    return 'just now';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        title: const Text("Command Center", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.black)),
        backgroundColor: Colors.white,
        elevation: 1,
        iconTheme: const IconThemeData(color: Colors.black),
      ),
      body: StreamBuilder<DocumentSnapshot>(
        stream: FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).snapshots(),
        builder: (context, snapshot) {
          if (!snapshot.hasData || !snapshot.data!.exists) return const Center(child: CircularProgressIndicator());

          var data = snapshot.data!.data() as Map<String, dynamic>;
          String liveStatus = data['status'] ?? 'pending';
          String reporterRole = data['reporterRole'] ?? 'citizen';
          String? primaryVideo = data['videoURL'];
          
          List<dynamic> allBrigades = data['responding_brigades'] ?? [];
          List<dynamic> individualResponders = data['individual_responders'] ?? [];
          List<dynamic> mergedReports = data['merged_reports'] ?? []; // The multiple POVs!
          
          List<dynamic> enRouteBrigades = allBrigades.where((b) => b['status'] == 'en_route').toList();
          List<dynamic> onSceneBrigades = allBrigades.where((b) => b['status'] == 'on_scene').toList();

          bool amIEnRoute = false;
          if (_myBrigadeId != null) {
            amIEnRoute = enRouteBrigades.any((b) => b['brigadeId'] == _myBrigadeId);
          }

          // --- COMPILE ALL EVIDENCE (Primary + Merged) ---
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

          // Format Address
          Map<String, dynamic> addressMap = data['address'] as Map<String, dynamic>? ?? {};
          String addressString = [addressMap['street'], addressMap['barangay'], addressMap['city']]
              .where((s) => s != null && s.toString().isNotEmpty).join(', ');

          return Column(
            children: [
              // --- Verification Bar ---
              if (liveStatus == 'verified' || reporterRole == 'volunteer')
                Container(
                  margin: const EdgeInsets.all(16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Colors.green.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.green.shade200)),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.verified, color: Colors.green, size: 24),
                      SizedBox(width: 10),
                      Text("VERIFIED EMERGENCY", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold)),
                    ],
                  ),
                )
              else if (liveStatus == 'pending' || liveStatus == 'reported' || liveStatus == 'verification')
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      const Text("UNVERIFIED CITIZEN REPORT", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 12)),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(child: ElevatedButton.icon(icon: const Icon(Icons.check_circle, color: Colors.white), label: const Text("VERIFY", style: TextStyle(color: Colors.white)), style: ElevatedButton.styleFrom(backgroundColor: Colors.green), onPressed: _isSubmitting ? null : () => _updateVerification('verified'))),
                          const SizedBox(width: 12),
                          Expanded(child: ElevatedButton.icon(icon: const Icon(Icons.report, color: Colors.white), label: const Text("FALSE ALARM", style: TextStyle(color: Colors.white)), style: ElevatedButton.styleFrom(backgroundColor: Colors.red), onPressed: _isSubmitting ? null : () => _updateVerification('false_alarm'))),
                        ],
                      ),
                    ],
                  ),
                ),

              if (amIEnRoute)
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: ElevatedButton.icon(
                    icon: _isSubmitting 
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                        : const Icon(Icons.location_on, color: Colors.white, size: 28),
                    label: Text(_isSubmitting ? "UPDATING..." : "CONFIRM ARRIVAL ON SCENE", style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.white)),
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.blue.shade700, padding: const EdgeInsets.symmetric(vertical: 16), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12))),
                    onPressed: _isSubmitting ? null : () => _confirmArrival(allBrigades),
                  ),
                ),

              // --- TOP SECTION: Details & Evidence ---
              Expanded(
                flex: 4,
                child: ListView(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    // Title & Time
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: Text(data['fireType'] ?? 'Emergency', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.bold))),
                        Row(
                          children: [
                            Icon(Icons.access_time, size: 16, color: Colors.grey.shade600),
                            const SizedBox(width: 4),
                            Text(timeAgo(data['reportedAt'] as Timestamp?), style: TextStyle(fontSize: 14, color: Colors.grey.shade600, fontWeight: FontWeight.w500)),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Status & Address
                    _buildDetailItem(Icons.info_outline, 'Status', liveStatus.toUpperCase().replaceAll('_', ' ')),
                    _buildDetailItem(Icons.pin_drop_outlined, 'Address', addressString.isNotEmpty ? addressString : 'Coordinates only'),
                    const SizedBox(height: 16),

                    // --- NEW: MULTIPLE EVIDENCE CARDS ---
                    if (allEvidence.isNotEmpty) ...[
                      const Text("Evidence & Perspectives", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Colors.black87)),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 120, // Height of the video cards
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
                                // Optional: You can put a background image here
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
                      const SizedBox(height: 24),
                    ],

                    // Responders Lists
                    const Text("En Route", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.orange)),
                    const Divider(),
                    if (enRouteBrigades.isEmpty) const Text("No brigades in transit.", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
                    ...enRouteBrigades.map((b) {
                      Timestamp? depTime = b['deployedAt'];
                      String timeStr = depTime != null ? DateFormat.jm().format(depTime.toDate()) : "Unknown";
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.fire_truck, color: Colors.orange),
                          title: Text(b['brigadeName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text("Deployed at: $timeStr\nETA: Live Tracking active", style: const TextStyle(fontSize: 12)),
                          trailing: Text("${b['personnelCount']} Pax", style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      );
                    }),
                    const SizedBox(height: 16),

                    const Text("On Scene (Brigades)", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.green)),
                    const Divider(),
                    if (onSceneBrigades.isEmpty) const Text("No brigades on scene yet.", style: TextStyle(color: Colors.grey, fontStyle: FontStyle.italic)),
                    ...onSceneBrigades.map((b) {
                      Timestamp? arrTime = b['arrivedAt'];
                      String arrStr = arrTime != null ? DateFormat.jm().format(arrTime.toDate()) : "Active";
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.location_on, color: Colors.green),
                          title: Text(b['brigadeName'], style: const TextStyle(fontWeight: FontWeight.bold)),
                          subtitle: Text("Arrived at: $arrStr"),
                          trailing: Text("${b['personnelCount']} Pax", style: const TextStyle(fontWeight: FontWeight.bold)),
                        ),
                      );
                    }),

                    if (individualResponders.isNotEmpty) ...[
                      const SizedBox(height: 16),
                      const Text("First Responders (Individuals)", style: TextStyle(fontWeight: FontWeight.bold, color: Colors.blue)),
                      const Divider(),
                      ...individualResponders.map((r) {
                        Timestamp? arrTime = r['arrivedAt'];
                        String arrStr = arrTime != null ? DateFormat.jm().format(arrTime.toDate()) : "Active";
                        return Card(
                          child: ListTile(
                            leading: const Icon(Icons.person, color: Colors.blue),
                            title: Text(r['userName'] ?? 'First Responder', style: const TextStyle(fontWeight: FontWeight.bold)),
                            subtitle: Text("Reported at: $arrStr"),
                            trailing: const Text("1 Pax", style: const TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        );
                      }),
                    ]
                  ],
                ),
              ),

              // --- BOTTOM SECTION: Live Chat & Quick Actions ---
              Expanded(
                flex: 5,
                child: Container(
                  margin: const EdgeInsets.all(16),
                  decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade300)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(padding: EdgeInsets.all(12), child: Text("Live Scene Coordination", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
                      const Divider(height: 1),
                      Expanded(
                        child: StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance.collection('fire_events').doc(widget.reportId).collection('comments').orderBy('timestamp', descending: false).snapshots(),
                          builder: (context, commentSnapshot) {
                            if (!commentSnapshot.hasData) return const SizedBox();
                            final comments = commentSnapshot.data!.docs;
                            return ListView.builder(
                              padding: const EdgeInsets.all(12),
                              itemCount: comments.length,
                              itemBuilder: (context, index) {
                                var cData = comments[index].data() as Map<String, dynamic>;
                                bool isMe = cData['userId'] == _currentUserId;
                                return Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 4.0),
                                  child: Column(
                                    crossAxisAlignment: isMe ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                                    children: [
                                      if (!isMe) Text(cData['userName'] ?? '', style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.grey)),
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                                        decoration: BoxDecoration(color: isMe ? Colors.blue.shade600 : Colors.grey.shade200, borderRadius: BorderRadius.circular(12)),
                                        child: Text(cData['text'] ?? '', style: TextStyle(color: isMe ? Colors.white : Colors.black87, fontSize: 13)),
                                      ),
                                    ],
                                  ),
                                );
                              },
                            );
                          },
                        ),
                      ),
                      
                      // Suggestion Chips
                      SizedBox(
                        height: 40,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          padding: const EdgeInsets.symmetric(horizontal: 16),
                          children: [
                            if (amIEnRoute)
                              Padding(
                                padding: const EdgeInsets.only(right: 8.0),
                                child: ActionChip(
                                  backgroundColor: Colors.blue.shade100, side: BorderSide(color: Colors.blue.shade300),
                                  label: const Text("📍 My Brigade has Arrived", style: TextStyle(fontWeight: FontWeight.bold)),
                                  labelStyle: TextStyle(color: Colors.blue.shade800, fontSize: 12),
                                  onPressed: () {
                                    _confirmArrival(allBrigades);
                                    _sendQuickComment("Our brigade has safely arrived on scene.");
                                  },
                                ),
                              ),
                            Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: ActionChip(
                                backgroundColor: Colors.grey.shade200, side: BorderSide.none,
                                label: const Text("🚒 Request Pumper"),
                                labelStyle: const TextStyle(color: Colors.black87, fontSize: 12),
                                onPressed: () => _sendQuickComment("Requesting additional pumper trucks to this location."),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.only(right: 8.0),
                              child: ActionChip(
                                backgroundColor: Colors.grey.shade200, side: BorderSide.none,
                                label: const Text("💧 Request Tankers"),
                                labelStyle: const TextStyle(color: Colors.black87, fontSize: 12),
                                onPressed: () => _sendQuickComment("Requesting water tankers immediately."),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),

                      // Input Bar
                      Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _commentController,
                                decoration: InputDecoration(hintText: "Add update...", border: OutlineInputBorder(borderRadius: BorderRadius.circular(30)), contentPadding: const EdgeInsets.symmetric(horizontal: 20), filled: true, fillColor: Colors.white),
                              ),
                            ),
                            const SizedBox(width: 10),
                            CircleAvatar(
                              radius: 24,
                              backgroundColor: Colors.blue.shade700,
                              child: IconButton(icon: const Icon(Icons.send, color: Colors.white), onPressed: _submitComment),
                            ),
                          ],
                        ),
                      ),
                    ],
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