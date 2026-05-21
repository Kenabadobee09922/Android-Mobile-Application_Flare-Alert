// --- FILE: lib/views/pages/location_page.dart ---

import 'dart:async';
import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

class LocationPage extends StatefulWidget {
  const LocationPage({super.key});

  @override
  State<LocationPage> createState() => _LocationPageState();
}

class _LocationPageState extends State<LocationPage> {
  GoogleMapController? _mapController;
  final Map<MarkerId, Marker> _markers = {};
  List<QueryDocumentSnapshot>? _lastProcessedDocs;
  bool _errorLoadingData = false;
  bool _isInitialLoad = true;

  final DraggableScrollableController _sheetController =
      DraggableScrollableController();

  static const LatLng _initialCenter = LatLng(14.6535, 120.9825);

  @override
  void dispose() {
    _sheetController.dispose();
    super.dispose();
  }

  void _zoomToFitMarkers(Map<MarkerId, Marker> markers) {
    if (_mapController == null || markers.isEmpty) return;
    double minLat = 90.0, maxLat = -90.0, minLng = 180.0, maxLng = -180.0;
    for (final marker in markers.values) {
      if (marker.position.latitude < minLat) minLat = marker.position.latitude;
      if (marker.position.latitude > maxLat) maxLat = marker.position.latitude;
      if (marker.position.longitude < minLng) minLng = marker.position.longitude;
      if (marker.position.longitude > maxLng) maxLng = marker.position.longitude;
    }
    _mapController!.animateCamera(CameraUpdate.newLatLngBounds(
      LatLngBounds(southwest: LatLng(minLat, minLng), northeast: LatLng(maxLat, maxLng)),
      80.0,
    ));
  }

  // --- UPDATED: Stream prioritizes 'verified' status ---
  Stream<QuerySnapshot> _getEmergencyStream() {
    final DateTime twoDaysAgo = DateTime.now().subtract(const Duration(days: 2));
    return FirebaseFirestore.instance
        .collection('fire_events')
        .where('status', whereIn: [
          'verified',       // <-- New prioritized status
          'verification', 
          'reported', 
          'responding', 
          'on_scene', 
          'under_control', 
          'fire_out',
          'false_alarm',
          'pending'
        ])
        .where('reportedAt', isGreaterThan: twoDaysAgo)
        .orderBy('reportedAt', descending: true)
        .limit(50)
        .snapshots();
  }

  void _updateMarkers(List<QueryDocumentSnapshot> docs) {
    if (!mounted) return;
    if (!_haveDocsChanged(_lastProcessedDocs, docs)) {
      if (_errorLoadingData) setState(() => _errorLoadingData = false);
      _lastProcessedDocs = docs;
      return;
    }

    final Map<MarkerId, Marker> newMarkers = {};
    for (var doc in docs) {
      var data = doc.data() as Map<String, dynamic>? ?? {};
      GeoPoint? location = data['location'] as GeoPoint?;
      String fireType = data['fireType'] as String? ?? 'other';
      String status = data['status'] as String? ?? 'unknown';
      if (location != null) {
        final markerId = MarkerId(doc.id);
        newMarkers[markerId] = Marker(
          markerId: markerId,
          position: LatLng(location.latitude, location.longitude),
          icon: _getMarkerIcon(status),
          infoWindow: InfoWindow(title: _formatTitle(fireType)),
          onTap: () {
            _animateMapToLocation(location);
            _sheetController.animateTo(0.3, duration: const Duration(milliseconds: 200), curve: Curves.easeOut);
          },
        );
      }
    }

    setState(() {
      _markers.clear();
      _markers.addAll(newMarkers);
      _errorLoadingData = false;
      _isInitialLoad = false;
    });

    if (newMarkers.isNotEmpty) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) _zoomToFitMarkers(newMarkers);
      });
    }
    _lastProcessedDocs = docs;
  }

  bool _haveDocsChanged(List<QueryDocumentSnapshot>? oldDocs, List<QueryDocumentSnapshot> newDocs) {
    if (oldDocs == null || oldDocs.length != newDocs.length) return true;
    for (int i = 0; i < newDocs.length; i++) {
      if (oldDocs[i].id != newDocs[i].id) return true;
    }
    return false;
  }

  // --- UPDATED: Marker Icons mapped to cleaned statuses ---
  BitmapDescriptor _getMarkerIcon(String status) {
    switch (status.toLowerCase()) {
      case 'pending': 
      case 'verification': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueViolet);
      case 'on_scene': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueBlue);
      case 'reported':
      case 'verified': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueRed);
      case 'responding': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueOrange);
      case 'under_control': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueCyan);
      case 'fire_out':
      case 'resolved': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen);
      case 'false_alarm': return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueYellow); 
      default: return BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure);
    }
  }

  void _animateMapToLocation(GeoPoint location) {
    if (_mapController == null) return;
    _mapController!.animateCamera(CameraUpdate.newLatLngZoom(
        LatLng(location.latitude, location.longitude), 16.0));
  }

  @override
  Widget build(BuildContext context) {
    final screenHeight = MediaQuery.of(context).size.height;
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false, 
        title: const Text("Emergency Map"), 
        centerTitle: true
      ),
      body: Stack(
        children: [
          GoogleMap(
            initialCameraPosition: const CameraPosition(target: _initialCenter, zoom: 12),
            padding: EdgeInsets.only(bottom: screenHeight * 0.35),
            onMapCreated: (controller) {
              _mapController = controller;
              if (_markers.isNotEmpty) _zoomToFitMarkers(_markers);
            },
            markers: Set<Marker>.of(_markers.values),
            myLocationEnabled: true,
            myLocationButtonEnabled: true,
            zoomControlsEnabled: false,
            mapToolbarEnabled: false,
            onTap: (_) => _sheetController.animateTo(0.3, duration: const Duration(milliseconds: 200), curve: Curves.easeOut),
          ),
          _buildEmergencyListSheet(),
          if (_isInitialLoad)
            Container(color: Colors.black12, child: const Center(child: CircularProgressIndicator())),
        ],
      ),
    );
  }

  Widget _buildEmergencyListSheet() {
    return DraggableScrollableSheet(
      controller: _sheetController,
      initialChildSize: 0.3, minChildSize: 0.15, maxChildSize: 0.8,
      snap: true, snapSizes: const [0.15, 0.3, 0.8],
      builder: (context, scrollController) {
        return Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
            boxShadow: [BoxShadow(color: Colors.black12, blurRadius: 8)],
          ),
          child: Column(
            children: [
              Container(
                width: 40, height: 5, margin: const EdgeInsets.symmetric(vertical: 10),
                decoration: BoxDecoration(color: Colors.grey[300], borderRadius: BorderRadius.circular(12)),
              ),
              Expanded(
                child: StreamBuilder<QuerySnapshot>(
                  stream: _getEmergencyStream(),
                  builder: (context, snapshot) {
                    if (snapshot.hasData) {
                      final docs = snapshot.data!.docs;
                      WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _updateMarkers(docs); });
                      if (docs.isEmpty) return const Center(child: Text('No active emergencies.'));
                      
                      return ListView.separated(
                        controller: scrollController,
                        itemCount: docs.length,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        separatorBuilder: (_, __) => const Divider(height: 1),
                        itemBuilder: (context, index) => _buildListItem(docs[index]),
                      );
                    }
                    return const Center(child: CircularProgressIndicator());
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildListItem(QueryDocumentSnapshot doc) {
    var data = doc.data() as Map<String, dynamic>? ?? {};
    String fireType = data['fireType'] as String? ?? 'other';
    Timestamp? timestamp = data['reportedAt'] as Timestamp?;
    GeoPoint? location = data['location'] as GeoPoint?;
    String status = data['status'] as String? ?? 'unknown';

    Map<String, dynamic> addr = data['address'] as Map<String, dynamic>? ?? {};
    String fullAddress = [addr['street'], addr['barangay'], addr['city']]
        .where((s) => s != null && s.toString().isNotEmpty).join(', ');
    if (fullAddress.isEmpty && location != null) {
      fullAddress = "${location.latitude.toStringAsFixed(4)}, ${location.longitude.toStringAsFixed(4)}";
    }

    Color statusColor = _getStatusColor(status);
    IconData statusIcon = _getStatusIcon(status);

    return InkWell(
      onTap: () {
        if (location != null) {
          _animateMapToLocation(location);
          _sheetController.animateTo(0.3, duration: const Duration(milliseconds: 250), curve: Curves.easeOut);
        }
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 4.0),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: statusColor.withOpacity(0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(statusIcon, color: statusColor, size: 24),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _formatTitle(fireType),
                    style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    fullAddress.isNotEmpty ? fullAddress : "No address available",
                    maxLines: 1, overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 13, color: Colors.grey[600]),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                       Icon(Icons.access_time, size: 12, color: Colors.grey[500]),
                       const SizedBox(width: 4),
                       Text(timeAgo(timestamp), 
                         style: TextStyle(fontSize: 12, color: Colors.grey[500])
                       ),
                       const SizedBox(width: 12),
                       if (data['onSceneVotes'] != null) ...[
                          const Icon(Icons.people_outline, size: 14, color: Colors.blueAccent),
                          const SizedBox(width: 4),
                          Text('${(data['onSceneVotes'] as Map).length}', 
                             style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.blueAccent)
                          ),
                       ]
                    ],
                  )
                ],
              ),
            ),
            _buildTag(status, statusColor),
          ],
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending': return Colors.grey;
      case 'verification': 
      case 'on_scene': return Colors.blue.shade600; 
      case 'reported': return Colors.red;
      case 'verified': return Colors.red.shade700;
      case 'responding': return Colors.orange;
      case 'under_control': return Colors.teal;
      case 'fire_out': 
      case 'resolved': return Colors.green;
      case 'false_alarm': return Colors.grey.shade700; 
      default: return Colors.grey;
    }
  }

  IconData _getStatusIcon(String status) {
    switch (status.toLowerCase()) {
      case 'verification': 
      case 'on_scene': return Icons.shield; 
      case 'verified': return Icons.verified;
      case 'fire_out': return Icons.check_circle_outline;
      case 'false_alarm': return Icons.notifications_off_outlined; 
      default: return Icons.warning_amber_rounded;
    }
  }

  // --- UPDATED: Tag display logic cleaned up ---
  Widget _buildTag(String text, Color color) {
    String displayText = text;
    if (text == 'on_scene' || text == 'verification') {
      displayText = 'VERIFICATION';
    } else if (text == 'verified') {
      displayText = 'VERIFIED';
    } else if (text == 'responding') {
      displayText = 'RESPONDING';
    } else if (text == 'fire_out') {
      displayText = 'FIRE OUT';
    } else if (text == 'false_alarm') {
      displayText = 'FALSE ALARM'; 
    }
    
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: color.withOpacity(0.5), width: 1),
      ),
      child: Text(
        displayText.toUpperCase(),
        style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.bold),
      ),
    );
  }

  String _formatTitle(String fireType) {
    if (fireType == 'structure') return 'Structure Fire';
    if (fireType == 'vehicle') return 'Vehicle Fire';
    return 'Emergency';
  }

  String timeAgo(Timestamp? timestamp) {
    if (timestamp == null) return '';
    final diff = DateTime.now().difference(timestamp.toDate());
    if (diff.inMinutes < 60) return '${diff.inMinutes} mins ago';
    if (diff.inHours < 24) return '${diff.inHours} hours ago';
    return '${diff.inDays} days ago';
  }
}