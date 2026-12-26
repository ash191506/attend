import 'package:geolocator/geolocator.dart';
import '../config/app_config.dart';

class GeofenceService {
  /// Request Location Permission & Verify 250m College Geofence + Anti-Mock GPS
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
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.best),
    );

    // ANTI-SPOOF CHECK: Block Fake GPS / Mock Location Apps
    if (position.isMocked) {
      throw Exception(
        "Fake GPS / Mock Location detected! Disable mock locations to mark attendance.",
      );
    }

    // Strictly hardcoded College Geofence Coordinates & 250m radius (Never from Firestore)
    const double collegeLat = AppConfig.collegeLat;
    const double collegeLng = AppConfig.collegeLng;
    const double maxRadius = AppConfig.defaultGeofenceRadiusMeters; // 250.0m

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
}
