import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

class PlaceNameService {
  /// Returns something like "Along Salaama Road, Nsambya", or null if unknown.
  static Future<String?> lookup(LatLng point) async {
    try {
      final uri = Uri.https('nominatim.openstreetmap.org', '/reverse', {
        'format': 'jsonv2',
        'lat': point.latitude.toString(),
        'lon': point.longitude.toString(),
        'zoom': '18',
        'addressdetails': '1',
      });

      final response = await http.get(uri, headers: {
        // Nominatim requires an identifying User-Agent.
        'User-Agent':
        'CleanKampala/1.0 (student capstone; contact: estherchelsy@gmail.com)',
        'Accept-Language': 'en',
      }).timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) return null;

      final data = jsonDecode(response.body);
      if (data is! Map<String, dynamic>) return null;
      final address = data['address'];
      if (address is! Map<String, dynamic>) return null;

      String? pick(List<String> keys) {
        for (final key in keys) {
          final value = address[key];
          if (value is String && value.trim().isNotEmpty) return value.trim();
        }
        return null;
      }

      final road = pick(['road', 'pedestrian', 'footway', 'path', 'residential']);
      final area = pick([
        'neighbourhood',
        'suburb',
        'quarter',
        'city_district',
        'village',
      ]);

      if (road != null) {
        return area != null ? 'Along $road, $area' : 'Along $road';
      }
      if (area != null) return 'In $area';
      return null;
    } catch (_) {
      return null; // offline, timeout, or any error: fall back to coordinates
    }
  }
}