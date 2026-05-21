import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';

class VolunteerArrivedPage extends StatefulWidget {
  final String reportId;
  const VolunteerArrivedPage({super.key, required this.reportId});

  @override
  State<VolunteerArrivedPage> createState() => _VolunteerArrivedPageState();
}

class _VolunteerArrivedPageState extends State<VolunteerArrivedPage> {
  final String _currentUserId = FirebaseAuth.instance.currentUser?.uid ?? '';
  bool _isSubmitting = false;
  
  // Chat Controller
  final TextEditingController _commentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _markAsArrived();
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  // --- 1. HEADCOUNT LOGIC ---
  Future<void> _markAsArrived() async {
    if (_currentUserId.isEmpty) return;
    
    // Add user to the on-scene arrays
    await FirebaseFirestore.instance
        .collection('fire_events')
        .doc(widget.reportId)
        .update({
      'arrived_volunteers': FieldValue.arrayUnion([_currentUserId]),
      'onSceneVolunteerIds': FieldValue.arrayUnion([_currentUserId]) 
    });
  }

  // --- 2. INSTANT AUTHORITY LOGIC (No more voting!) ---
  Future<void> _updateStatus(String newStatus) async {
    setState(() => _isSubmitting = true);
    try {
      await FirebaseFirestore.instance
          .collection('fire_events')
          .doc(widget.reportId)
          .update({
        'status': newStatus,
        'lastStatusUpdateAt': FieldValue.serverTimestamp(),
        'lastUpdatedBy': _currentUserId, // Track who made the call
      });
    } catch (e) {
      _showErrorSnackbar("Failed to update status.");
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  // --- 3. LIVE CHAT LOGIC ---
  Future<void> _submitComment() async {
    if (_commentController.text.trim().isEmpty || _currentUserId.isEmpty) return;

    final String commentText = _commentController.text.trim();
    _commentController.clear(); 

    try {
      await FirebaseFirestore.instance
          .collection('fire_events')
          .doc(widget.reportId)
          .collection('comments')
          .add({
        'text': commentText,
        'userId': _currentUserId,
        'userName': 'Responder ${_currentUserId.substring(0, 4)}', // Placeholder name
        'timestamp': FieldValue.serverTimestamp(),
      });
    } catch (e) {
      _showErrorSnackbar("Failed to send message.");
    }
  }

  void _showErrorSnackbar(String message) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message), backgroundColor: Colors.red.shade700)
      );
    }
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
          if (!snapshot.hasData || !snapshot.data!.exists) {
            return const Center(child: CircularProgressIndicator());
          }

          var data = snapshot.data!.data() as Map<String, dynamic>;
          String liveStatus = data['status'] ?? 'pending';
          
          // Calculate Counters
          List<dynamic> responding = data['respondingVolunteerIds'] ?? [];
          List<dynamic> onScene = data['onSceneVolunteerIds'] ?? [];
          int onSceneCount = onScene.length;
          int incomingCount = (responding.length - onScene.length).clamp(0, 999); 

          return Column(
            children: [
              // --- SECTION 1: LIVE COUNTERS ---
              Padding(
                padding: const EdgeInsets.all(16.0),
                child: Row(
                  children: [
                    Expanded(child: _buildCounterCard("INCOMING VOLUNTEERS", incomingCount)),
                    const SizedBox(width: 16),
                    Expanded(child: _buildCounterCard("ON SCENE VOLUNTEERS", onSceneCount)),
                  ],
                ),
              ),

              // --- SECTION 2: DYNAMIC AUTHORITY CONTROLS ---
              _buildDynamicControls(liveStatus),

              // --- SECTION 3: LIVE CHAT FEED ---
              Expanded(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: Colors.grey.shade300, width: 2),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Padding(
                        padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                        child: Text("Live Comments of Responders", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                      ),
                      const Divider(height: 1, thickness: 1),
                      Expanded(
                        child: StreamBuilder<QuerySnapshot>(
                          stream: FirebaseFirestore.instance
                              .collection('fire_events')
                              .doc(widget.reportId)
                              .collection('comments')
                              .orderBy('timestamp', descending: false)
                              .snapshots(),
                          builder: (context, commentSnapshot) {
                            if (!commentSnapshot.hasData) return const Center(child: SizedBox());
                            final comments = commentSnapshot.data!.docs;
                            
                            return ListView.builder(
                              padding: const EdgeInsets.all(8),
                              itemCount: comments.length,
                              itemBuilder: (context, index) {
                                var cData = comments[index].data() as Map<String, dynamic>;
                                return ListTile(
                                  leading: CircleAvatar(backgroundColor: Colors.grey.shade300, child: const Icon(Icons.person, color: Colors.white)),
                                  title: Text(cData['userName'] ?? 'Unknown', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                  subtitle: Text(cData['text'] ?? '', style: const TextStyle(color: Colors.black87, fontSize: 14)),
                                  dense: true,
                                );
                              },
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // --- SECTION 4: CHAT INPUT BAR ---
              Container(
                margin: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: Colors.grey.shade300, width: 2),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _commentController,
                        decoration: InputDecoration(
                          hintText: "Add live comment...",
                          hintStyle: TextStyle(color: Colors.grey.shade500),
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(30), borderSide: BorderSide(color: Colors.grey.shade300)),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 20),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.white,
                        foregroundColor: Colors.black,
                        side: const BorderSide(color: Colors.black, width: 2),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(30)),
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                      ),
                      onPressed: _submitComment,
                      child: const Text("Submit", style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- WIDGET BUILDERS ---

  Widget _buildCounterCard(String title, int count) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.grey.shade300, width: 2),
        boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(2, 2))],
      ),
      child: Column(
        children: [
          Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold)),
          const SizedBox(height: 10),
          Text(count.toString(), style: const TextStyle(fontSize: 48, fontWeight: FontWeight.w900)),
        ],
      ),
    );
  }

  // --- THE BRAIN: Showing correct buttons based on status ---
  Widget _buildDynamicControls(String status) {
    
    // SCENARIO 1: Citizen report needs verification
    if (status == 'pending' || status == 'verification' || status == 'reported') {
      return Container(
        margin: const EdgeInsets.symmetric(horizontal: 16),
        child: Column(
          children: [
            const Text("Action Required: Verify Scene", style: TextStyle(color: Colors.red, fontWeight: FontWeight.bold, fontSize: 16)),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.green, padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: _isSubmitting ? null : () => _updateStatus('1st_alarm'), // Instantly verifies!
                    child: const Text("VERIFY ALARM", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(backgroundColor: Colors.red, padding: const EdgeInsets.symmetric(vertical: 16)),
                    onPressed: _isSubmitting ? null : () => _updateStatus('false_alarm'), // Instantly dismisses!
                    child: const Text("FALSE ALARM", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16)),
                  ),
                ),
              ],
            ),
          ],
        ),
      );
    } 
    
    // SCENARIO 2: It is already verified (or reported by Volunteer)
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: Colors.blue.shade50, borderRadius: BorderRadius.circular(12), border: Border.all(color: Colors.blue.shade200, width: 2)),
      child: Column(
        children: [
          Text("Official Status: ${status.toUpperCase().replaceAll('_', ' ')}", style: TextStyle(color: Colors.blue.shade800, fontWeight: FontWeight.w900, fontSize: 16)),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(child: _buildSmallActionButton("2nd Alarm", Colors.orange.shade700, '2nd_alarm')),
              const SizedBox(width: 8),
              Expanded(child: _buildSmallActionButton("3rd Alarm", Colors.red.shade700, '3rd_alarm')),
              const SizedBox(width: 8),
              Expanded(child: _buildSmallActionButton("Under Control", Colors.blue, 'under_control')),
              const SizedBox(width: 8),
              Expanded(child: _buildSmallActionButton("Fire Out", Colors.green, 'fire_out')),
            ],
          )
        ],
      ),
    );
  }

  Widget _buildSmallActionButton(String label, Color color, String backendValue) {
    return ElevatedButton(
      style: ElevatedButton.styleFrom(
        backgroundColor: color, 
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
      onPressed: _isSubmitting ? null : () => _updateStatus(backendValue),
      child: Text(label, style: const TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold), textAlign: TextAlign.center),
    );
  }
}