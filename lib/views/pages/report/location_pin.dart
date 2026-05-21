// --- FILE: lib/views/pages/report/location_pin.dart ---

import 'package:flutter/material.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:geolocator/geolocator.dart';
import 'package:geocoding/geocoding.dart';

class LocationPin extends StatefulWidget {
  const LocationPin({super.key});

  @override
  State<LocationPin> createState() => _LocationPinState();
}

class _LocationPinState extends State<LocationPin> {
  GoogleMapController? _mapController;
  
  // Defaulting to Metro Manila until GPS loads
  LatLng _selectedLocation = const LatLng(14.6500, 120.9800); 
  LatLng? _myActualLocation;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _getUserLocation();
  }

  Future<void> _getUserLocation() async {
    try {
      Position p = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
      if (mounted) {
        setState(() {
          _myActualLocation = LatLng(p.latitude, p.longitude);
          _selectedLocation = _myActualLocation!;
          _isLoading = false;
        });
        _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_myActualLocation!, 17));
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Ensure location services are enabled.")),
        );
      }
    }
  }

  void _recenterToMyGPS() {
    if (_myActualLocation != null) {
      _mapController?.animateCamera(CameraUpdate.newLatLngZoom(_myActualLocation!, 17));
    }
  }

  Future<void> _confirmLocation() async {
    setState(() => _isLoading = true);
    try {
      // Reverse geocode to get the street/barangay immediately
      List<Placemark> marks = await placemarkFromCoordinates(
        _selectedLocation.latitude, 
        _selectedLocation.longitude
      );
      
      if (mounted) {
        // Return the exact coordinates AND the decoded address back to ReportPage
        Navigator.pop(context, {
          'latLng': _selectedLocation,
          'placemarks': marks,
        });
      }
    } catch (e) {
      if (mounted) {
        // Fallback if geocoding fails, just return coordinates
        Navigator.pop(context, {
          'latLng': _selectedLocation,
          'placemarks': <Placemark>[],
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text("Pin Emergency Location", style: TextStyle(color: Colors.black87)),
        backgroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.black87),
        elevation: 1,
      ),
      body: Stack(
        alignment: Alignment.center,
        children: [
          // 1. THE GOOGLE MAP
          GoogleMap(
            initialCameraPosition: CameraPosition(target: _selectedLocation, zoom: 15),
            onMapCreated: (controller) => _mapController = controller,
            myLocationEnabled: true,
            myLocationButtonEnabled: false, 
            onCameraMove: (CameraPosition position) {
              _selectedLocation = position.target; 
            },
          ),

          // 2. THE FLOATING PIN
          const Positioned(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.location_on, size: 50, color: Colors.red),
                Icon(Icons.circle, size: 8, color: Colors.black38),
              ],
            ),
          ),

          // 3. RECENTER TO GPS BUTTON
          Positioned(
            bottom: 120,
            right: 20,
            child: FloatingActionButton(
              heroTag: "gps_btn",
              backgroundColor: Colors.white,
              onPressed: _recenterToMyGPS,
              child: const Icon(Icons.my_location, color: Colors.blue),
            ),
          ),

          // 4. CONFIRM BUTTON
          Positioned(
            bottom: 30,
            left: 20,
            right: 20,
            child: ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF44336),
                padding: const EdgeInsets.symmetric(vertical: 16),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ),
              onPressed: _isLoading ? null : _confirmLocation,
              child: _isLoading 
                  ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: Colors.white))
                  : const Text("Confirm Location", style: TextStyle(fontSize: 18, color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          )
        ],
      ),
    );
  }
}