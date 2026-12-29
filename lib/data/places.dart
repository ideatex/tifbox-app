import 'dart:async';

import 'package:geocoding/geocoding.dart';
import 'package:geolocator/geolocator.dart' hide ActivityType;

import '../core/errors.dart';
import 'models.dart';

/// Why the phone's location could not be read.
enum LocationProblem { serviceOff, denied, blocked, unavailable }

class LocationException implements Exception {
  const LocationException(this.problem);
  final LocationProblem problem;

  @override
  String toString() => switch (problem) {
        LocationProblem.serviceOff => 'Location is turned off on this phone.',
        LocationProblem.denied => 'Location permission was not given. You can type your area instead.',
        LocationProblem.blocked => 'Location is blocked for TIFBOX. Allow it in Settings, or type your area.',
        LocationProblem.unavailable => "We couldn't find your position. Move near a window, or type your area.",
      };
}

/// Finds places. A found place is an [Address] without an id: the customer
/// still adds the flat number and saves it.
abstract class Places {
  Future<Address> current();
  Future<List<Address>> search(String query);
  Future<void> openSettings(LocationProblem p) async {}

  /// Names the spot under the map pin.
  Future<Address> describe(double lat, double lng) async => Address(id: '', label: 'Home', line: 'Pinned location', lat: lat, lng: lng);
}

/// Uses the phone's own GPS and geocoder; no map key is needed.
class DevicePlaces extends Places {
  final _geo = Geocoding();

  @override
  Future<Address> current() async {
    if (!await Geolocator.isLocationServiceEnabled()) throw const LocationException(LocationProblem.serviceOff);
    var p = await Geolocator.checkPermission();
    if (p == LocationPermission.denied) p = await Geolocator.requestPermission();
    if (p == LocationPermission.denied) throw const LocationException(LocationProblem.denied);
    if (p == LocationPermission.deniedForever) throw const LocationException(LocationProblem.blocked);
    try {
      final pos = await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high, timeLimit: Duration(seconds: 15)));
      return _describe(pos.latitude, pos.longitude);
    } on Exception {
      throw const LocationException(LocationProblem.unavailable);
    }
  }

  @override
  Future<List<Address>> search(String query) async {
    try {
      final hits = await _geo.locationFromAddress('$query, India').timeout(const Duration(seconds: 12));
      return [for (final h in hits.take(4)) await _describe(h.latitude, h.longitude, fallback: query)];
    } on TimeoutException {
      throw const ApiException('The search took too long.', kind: ApiFailure.timeout);
    } on Exception catch (e) {
      // The geocoder reports "nothing found" as an exception it does not export.
      if ('${e.runtimeType}'.contains('NoResult') || '$e'.toLowerCase().contains('no result')) return const [];
      throw const ApiException("We couldn't search for that place. Check your connection and try again.", kind: ApiFailure.offline);
    }
  }

  @override
  Future<Address> describe(double lat, double lng) => _describe(lat, lng, fallback: 'Pinned location');

  /// The place name is a nicety: coordinates alone are enough to go on.
  Future<Address> _describe(double lat, double lng, {String? fallback}) async {
    Placemark? m;
    try {
      m = (await _geo.placemarkFromCoordinates(lat, lng).timeout(const Duration(seconds: 8))).firstOrNull;
    } on Exception {
      m = null;
    }
    String? clean(String? s) => (s == null || s.trim().isEmpty || s.contains('+')) ? null : s.trim();
    final area = clean(m?.subLocality) ?? clean(m?.locality);
    final street = clean(m?.thoroughfare) ?? clean(m?.street);
    return Address(
      id: '',
      label: 'Home',
      line: {?street, ?area}.join(', ').isEmpty ? (fallback ?? 'Current location') : {?street, ?area}.join(', '),
      locality: area,
      city: clean(m?.locality),
      pincode: clean(m?.postalCode),
      lat: lat,
      lng: lng,
    );
  }

  @override
  Future<void> openSettings(LocationProblem p) async {
    p == LocationProblem.serviceOff ? await Geolocator.openLocationSettings() : await Geolocator.openAppSettings();
  }
}

/// Fixed answers for tests, previews and demo builds.
class DemoPlaces extends Places {
  LocationProblem? problem;
  static const _all = [
    Address(id: '', label: 'Home', line: 'Gaurav Path, Malviya Nagar', locality: 'Malviya Nagar', city: 'Jaipur', pincode: '302017', lat: 26.8530, lng: 75.8050),
    Address(id: '', label: 'Home', line: 'Amrapali Marg, Vaishali Nagar', locality: 'Vaishali Nagar', city: 'Jaipur', pincode: '302021', lat: 26.7927, lng: 75.8112),
    Address(id: '', label: 'Home', line: 'Sardar Patel Marg, C-Scheme', locality: 'C-Scheme', city: 'Jaipur', pincode: '302001', lat: 26.8163, lng: 75.7883),
  ];

  @override
  Future<Address> current() async {
    await Future<void>.delayed(const Duration(milliseconds: 400));
    if (problem != null) throw LocationException(problem!);
    return _all.first;
  }

  @override
  Future<List<Address>> search(String query) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final q = query.toLowerCase();
    return _all.where((a) => a.full.toLowerCase().contains(q)).toList();
  }

  @override
  Future<Address> describe(double lat, double lng) async {
    double off(Address a) => (a.lat! - lat).abs() + (a.lng! - lng).abs();
    return _all.reduce((a, b) => off(b) < off(a) ? b : a).copyWith(lat: lat, lng: lng);
  }
}
