import 'package:geolocator/geolocator.dart';

/// Reads the device's current position. Throws a readable message on failure.
Future<({double lat, double lng})> captureGps() async {
  var permission = await Geolocator.checkPermission();
  if (permission == LocationPermission.denied) {
    permission = await Geolocator.requestPermission();
  }
  if (permission == LocationPermission.denied ||
      permission == LocationPermission.deniedForever) {
    throw 'Location permission was denied. Allow location for this app or site and try again.';
  }
  final p = await Geolocator.getCurrentPosition(
    desiredAccuracy: LocationAccuracy.high,
  );
  return (lat: p.latitude, lng: p.longitude);
}
