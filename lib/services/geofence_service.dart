import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:geolocator/geolocator.dart';
import '../config/app_config.dart';

class GeofenceService {
  final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// Request Location Permission & Verify 100m College Geofence + Anti-Mock GPS
  Future<void> verifyCampusGeofence() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception(
        "Location / GPS is turned OFF. Please enable GPS to mark attendance.",
      );
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        throw Exception(
          "Location permission denied! Please allow GPS access to verify you are in college.",
        );
      }
    }

    if (permission == LocationPermission.deniedForever) {
      throw Exception(
        "Location permissions are permanently denied. Enable them in App Settings.",
      );
    }

    // Fetch High-Accuracy GPS Position
    final Position position = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.best,
    );

    // ANTI-SPOOF CHECK: Block Fake GPS / Mock Location Apps
    if (position.isMocked) {
      throw Exception(
        "Fake GPS / Mock Location detected! Disable mock locations to mark attendance.",
      );
    }

    // Fetch College Geofence Coordinates from Firestore config/cr_settings
    final configSnap = await _db.collection('config').doc('cr_settings').get();
    final configData = configSnap.data() ?? {};

    final double collegeLat =
        (configData['collegeLat'] ?? AppConfig.defaultCollegeLat).toDouble();
    final double collegeLng =
        (configData['collegeLng'] ?? AppConfig.defaultCollegeLng).toDouble();
    final double maxRadius = (configData['geofenceRadiusMeters'] ??
            AppConfig.defaultGeofenceRadiusMeters)
        .toDouble();

    final double distanceMeters = Geolocator.distanceBetween(
      position.latitude,
      position.longitude,
      collegeLat,
      collegeLng,
    );

    if (distanceMeters > maxRadius) {
      throw Exception(
        "Outside College Geofence! You are ${distanceMeters.toInt()}m away (Max allowed: ${maxRadius.toInt()}m).",
      );
    }
  }

  /// CR Utility: Recalibrate College GPS Point to current standing location
  Future<Position> recalibrateCollegeGpsPoint() async {
    bool serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      throw Exception("Please turn on GPS first.");
    }

    LocationPermission permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      throw Exception("Location permission is required to recalibrate GPS.");
    }

    final Position pos = await Geolocator.getCurrentPosition(
      desiredAccuracy: LocationAccuracy.best,
    );

    await _db.collection('config').doc('cr_settings').set({
      'collegeLat': pos.latitude,
      'collegeLng': pos.longitude,
    }, SetOptions(merge: true));

    return pos;
  }
}
