// --- FILE: lib/views/pages/report_page.dart ---

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:cloudinary_public/cloudinary_public.dart';
import 'package:geocoding/geocoding.dart';
import 'package:video_compress/video_compress.dart';

import 'package:flare_new/views/pages/report/location_pin.dart';
import 'package:flare_new/views/pages/volunteer/volunteer report/OnSceneDashboardPage.dart';

class ReportPage extends StatefulWidget {
  const ReportPage({super.key});

  @override
  State<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends State<ReportPage> {
  String? _selectedFireType;
  bool _isLoading = false;
  String _loadingMessage = ""; 
  
  bool _isVolunteer = false;
  bool _isLoadingRole = true;
  
  final _addressController = TextEditingController();
  LatLng? _selectedLocation;
  String? _street, _barangay, _city;
  XFile? _videoFile;

  final ImagePicker _picker = ImagePicker();
  final cloudinary = CloudinaryPublic('df3rca64q', 'ImageVideo_reports', cache: false);

  @override
  void initState() {
    super.initState();
    _checkUserRole(); 
  }

  @override
  void dispose() {
    _addressController.dispose();
    super.dispose();
  }

  Future<void> _checkUserRole() async {
    final user = FirebaseAuth.instance.currentUser;
    if (user != null) {
      try {
        final doc = await FirebaseFirestore.instance.collection('users').doc(user.uid).get();
        if (doc.exists && mounted) {
          setState(() {
            _isVolunteer = doc.data()?['role'] == 'volunteer';
            _isLoadingRole = false;
          });
        }
      } catch (e) {
        if (mounted) setState(() => _isLoadingRole = false);
      }
    } else {
      if (mounted) setState(() => _isLoadingRole = false);
    }
  }

  Future<void> _openMapToSetLocation() async {
    final result = await Navigator.push(
      context,
      MaterialPageRoute(builder: (context) => const LocationPin()),
    );

    if (result != null && result is Map<String, dynamic>) {
      setState(() {
        _selectedLocation = result['latLng'];
        List<Placemark> marks = result['placemarks'];

        if (marks.isNotEmpty) {
          _street = marks[0].street;
          _barangay = marks[0].subLocality;
          _city = marks[0].locality;

          List<String> addressParts = [];
          if (_street != null && _street!.isNotEmpty) addressParts.add(_street!);
          if (_barangay != null && _barangay!.isNotEmpty) addressParts.add(_barangay!);
          if (_city != null && _city!.isNotEmpty) addressParts.add(_city!);

          _addressController.text = addressParts.join(', ');
        } else {
          _addressController.text = "${_selectedLocation!.latitude.toStringAsFixed(4)}, ${_selectedLocation!.longitude.toStringAsFixed(4)}";
        }
      });
    }
  }

  Future<void> _recordVideo() async {
    final XFile? v = await _picker.pickVideo(source: ImageSource.camera, maxDuration: const Duration(seconds: 30));
    if (v != null) setState(() => _videoFile = v);
  }

  void _showResultDialog(bool isSuccess, String title, String message) {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (BuildContext context) {
        return AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(15)),
          title: Column(
            children: [
              Icon(isSuccess ? Icons.check_circle : Icons.error, color: isSuccess ? Colors.green : Colors.red, size: 60),
              const SizedBox(height: 10),
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold), textAlign: TextAlign.center),
            ],
          ),
          content: Text(message, textAlign: TextAlign.center),
          actions: [
            Center(
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: isSuccess ? Colors.green : Colors.blue, shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8))),
                onPressed: () {
                  Navigator.of(context).pop(); 
                  if (isSuccess) {
                    setState(() {
                      _videoFile = null;
                      _selectedFireType = null;
                      _addressController.clear();
                      _selectedLocation = null;
                      _street = null;
                      _barangay = null;
                      _city = null;
                    });
                  }
                },
                child: const Text("OK", style: TextStyle(color: Colors.white)),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _submitReport() async {
    if (_videoFile == null || _selectedLocation == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text("Location and Video are required.")));
      return;
    }
    setState(() { _isLoading = true; _loadingMessage = "Checking surrounding area..."; });

    try {
      final user = FirebaseAuth.instance.currentUser;
      final GeoPoint myLoc = GeoPoint(_selectedLocation!.latitude, _selectedLocation!.longitude);

      // 1. SMART DUPLICATE CHECK
      final QuerySnapshot recentFires = await FirebaseFirestore.instance
          .collection('fire_events')
          .where('status', whereIn: ['pending', 'verification', 'reported', 'verified', 'responding', 'on_scene', 'under_control'])
          .where('reportedAt', isGreaterThan: DateTime.now().subtract(const Duration(days: 2)))
          .get();

      bool isMyDuplicate = false;
      bool isNearbyDuplicate = false;
      String? matchedIncidentId; 
      String? matchedIncidentStatus;

      for (var doc in recentFires.docs) {
        final data = doc.data() as Map<String, dynamic>;
        final GeoPoint? existingLoc = data['location'] as GeoPoint?;
        
        if (existingLoc != null) {
          double distanceInMeters = Geolocator.distanceBetween(
            myLoc.latitude, myLoc.longitude, existingLoc.latitude, existingLoc.longitude
          );
          
          if (distanceInMeters <= 500) {
            matchedIncidentId = doc.id;
            matchedIncidentStatus = data['status'];
            if (data['reportedBy'] == user?.uid) {
              isMyDuplicate = true;
            } else {
              isNearbyDuplicate = true;
            }
            break; 
          }
        }
      }

      if (isMyDuplicate) {
        if (mounted) {
          setState(() => _isLoading = false);
          _showResultDialog(false, "Already Reported", "You have already reported an emergency at this location. Responders are on it!");
        }
        return; 
      }

      // 2. COMPRESS & UPLOAD VIDEO (Happens for BOTH new and merged reports)
      setState(() { _loadingMessage = "Compressing video..."; });
      final MediaInfo? mediaInfo = await VideoCompress.compressVideo(
        _videoFile!.path, quality: VideoQuality.MediumQuality, deleteOrigin: false,
      );
      if (mediaInfo == null || mediaInfo.file == null) throw Exception("Video compression failed.");

      setState(() { _loadingMessage = "Uploading evidence..."; });
      final res = await cloudinary.uploadFile(
        CloudinaryFile.fromFile(mediaInfo.file!.path, resourceType: CloudinaryResourceType.Video)
      ).timeout(const Duration(seconds: 120));
      
      String finalVideoUrl = res.secureUrl;
      await VideoCompress.deleteAllCache();

      // 3. SCENARIO B: MERGE AND ESCALATE
      if (isNearbyDuplicate && matchedIncidentId != null) {
        setState(() { _loadingMessage = "Merging with existing incident..."; });
        
        // Push the new video perspective into the array
        Map<String, dynamic> updateData = {
          'merged_reports': FieldValue.arrayUnion([{
            'reportedBy': user?.uid,
            'reporterRole': _isVolunteer ? 'volunteer' : 'citizen',
            'videoURL': finalVideoUrl,
            'reportedAt': Timestamp.now(),
          }])
        };

        // Escalate status if Volunteer confirms it
        if (_isVolunteer && matchedIncidentStatus == 'verification') {
          updateData['status'] = 'verified';
          updateData['lastUpdatedBy'] = user?.uid;
        }

        // Add Volunteer to responders list
        if (_isVolunteer) {
          updateData['individual_responders'] = FieldValue.arrayUnion([{
            'userId': user?.uid,
            'userName': 'First Responder (On-Scene)',
            'status': 'on_scene',
            'arrivedAt': Timestamp.now(), 
          }]);
        }

        await FirebaseFirestore.instance.collection('fire_events').doc(matchedIncidentId).update(updateData);

        if (mounted) {
          setState(() => _isLoading = false);
          if (_isVolunteer) {
             Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => OnSceneDashboardPage(reportId: matchedIncidentId!)));
          } else {
            _showResultDialog(true, "Added to Nearby Report", "Someone else just reported an emergency near this location. Your video has been added as additional evidence. Thank you!");
          }
        }
        return; 
      }

      // 4. SCENARIO C: COMPLETELY NEW INCIDENT
      setState(() { _loadingMessage = "Saving new incident..."; });

      DocumentReference reportRef = await FirebaseFirestore.instance.collection("fire_events").add({
        "reportedBy": user?.uid,
        "reportedAt": FieldValue.serverTimestamp(),
        "fireType": _selectedFireType ?? 'other',
        "status": _isVolunteer ? "verified" : "verification", 
        "reporterRole": _isVolunteer ? "volunteer" : "citizen", 
        "videoURL": finalVideoUrl, 
        "location": myLoc,
        "address": {
          "street": _street ?? "", 
          "barangay": _barangay ?? "", 
          "city": _city ?? ""
        },
        "merged_reports": [], // Initialize empty array for future POVs
      });

      if (_isVolunteer) {
        await reportRef.update({
          'individual_responders': FieldValue.arrayUnion([{
            'userId': user?.uid,
            'userName': 'First Responder (On-Scene)',
            'status': 'on_scene',
            'arrivedAt': Timestamp.now(), 
          }])
        });
      }

      if(mounted) {
        setState(() => _isLoading = false);
        if (_isVolunteer) {
          Navigator.pushReplacement(context, MaterialPageRoute(builder: (context) => OnSceneDashboardPage(reportId: reportRef.id)));
        } else {
          _showResultDialog(true, "Report Submitted", "Your emergency report has been successfully recorded. Responders have been alerted.");
        }
      }

    } catch (e) {
      if(mounted) {
        setState(() => _isLoading = false);
        _showResultDialog(false, "Submission Failed", "An error occurred. The network connection might have dropped.\n\nError details: $e");
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFEF7F7),
      appBar: AppBar(
        automaticallyImplyLeading: false, 
        title: const Text('Report Emergency', style: TextStyle(color: Colors.black87, fontWeight: FontWeight.bold)),
        centerTitle: true, 
        backgroundColor: Colors.transparent, 
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 10.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (_isVolunteer && !_isLoadingRole)
              Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 20),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(color: Colors.red.shade50, border: Border.all(color: Colors.red.shade300), borderRadius: BorderRadius.circular(8)),
                child: Row(
                  children: [
                    Icon(Icons.verified_user, color: Colors.red.shade700),
                    const SizedBox(width: 10),
                    Expanded(child: Text("Verified Responder Mode: Reporting will put you directly on-scene.", style: TextStyle(color: Colors.red.shade900, fontWeight: FontWeight.bold, fontSize: 13))),
                  ],
                ),
              ),

            Row(children: const [Text("🔥 ", style: TextStyle(fontSize: 22)), Text("Fire Type", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87))]),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2, shrinkWrap: true, physics: const NeverScrollableScrollPhysics(), mainAxisSpacing: 12, crossAxisSpacing: 12, childAspectRatio: 2.3, 
              children: [
                _buildTypeButton('Structure Fire', 'structure', Icons.home),
                _buildTypeButton('Vehicle Fire', 'vehicle', Icons.directions_car),
                _buildTypeButton('Wildland Fire', 'wildland', Icons.forest), 
                _buildTypeButton('Other Emergency', 'other', Icons.warning_amber),
              ],
            ),
            
            const SizedBox(height: 30),
            
            Row(children: const [Text("📍 ", style: TextStyle(fontSize: 22)), Text("Location Details", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87))]),
            const SizedBox(height: 12),
            const Text("Emergency Location", style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.black87)),
            const SizedBox(height: 6),
            TextField(
              controller: _addressController, readOnly: true, 
              decoration: InputDecoration(
                hintText: "Enter address or press button below", hintStyle: TextStyle(color: Colors.grey.shade500, fontSize: 14), filled: true, fillColor: Colors.white, 
                contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
                enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(8), borderSide: BorderSide(color: Colors.grey.shade300)),
              )
            ),
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity, height: 48, 
              child: ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2196F3), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)), elevation: 0), 
                onPressed: _openMapToSetLocation, icon: const Icon(Icons.map, color: Colors.white, size: 20), 
                label: const Text("Pin the location", style: TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600))
              )
            ),
            const SizedBox(height: 6),
            Text("Opens map to pinpoint exact location", style: TextStyle(fontSize: 12, color: Colors.grey.shade500)),
            
            const SizedBox(height: 30),
            
            Row(children: const [Text("📹 ", style: TextStyle(fontSize: 22)), Text("Record Video (Required)", style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Colors.black87))]),
            const SizedBox(height: 12),
            GestureDetector(
              onTap: _recordVideo,
              child: Container(
                width: double.infinity, height: 140,
                decoration: BoxDecoration(color: const Color(0xFFE3F2FD), borderRadius: BorderRadius.circular(12), border: Border.all(color: const Color(0xFF42A5F5), width: 1.5)),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center, 
                  children: [
                    if (_videoFile != null) ...[
                      const Icon(Icons.check_circle, color: Colors.green, size: 40), const SizedBox(height: 8), const Text("Video Captured", style: TextStyle(color: Colors.green, fontWeight: FontWeight.bold, fontSize: 16))
                    ] else ...[
                      const Icon(Icons.videocam, color: Color(0xFF2196F3), size: 40), const SizedBox(height: 8), const Text("Tap to Record Video", style: TextStyle(color: Color(0xFF2196F3), fontWeight: FontWeight.bold, fontSize: 16)), const SizedBox(height: 4), const Text("A 15-30 second video is required", style: TextStyle(color: Colors.grey, fontSize: 12)),
                    ]
                  ]
                ),
              ),
            ),
            
            const SizedBox(height: 40),
            
            SizedBox(
              width: double.infinity, height: 55,
              child: ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF44336), shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)), elevation: 0),
                onPressed: (_isLoading || _selectedFireType == null || _videoFile == null || _selectedLocation == null) ? null : _submitReport,
                child: _isLoading 
                  ? Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2)), const SizedBox(width: 15),
                        Text(_loadingMessage, style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.bold)),
                      ],
                    )
                  : const Text("Submit Report", style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 20),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeButton(String label, String value, IconData icon) {
    bool isSelected = _selectedFireType == value;
    return GestureDetector(
      onTap: () => setState(() => _selectedFireType = value),
      child: Container(
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(10), border: isSelected ? Border.all(color: Colors.red, width: 2) : Border.all(color: Colors.grey.shade300)),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center, 
          children: [
            Icon(icon, color: isSelected ? Colors.red : Colors.black87, size: 28), const SizedBox(height: 6),
            Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: isSelected ? Colors.red : Colors.black87))
          ]
        ),
      ),
    );
  }
}