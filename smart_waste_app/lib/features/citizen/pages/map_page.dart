// The Map Page

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../models/my_report.dart';
import '../providers/my_reports_provider.dart';
import 'my_reports_page.dart';

class MapPage extends ConsumerStatefulWidget {
  const MapPage({super.key});

  @override
  ConsumerState<MapPage> createState() => _MapPageState();
}

class _MapPageState extends ConsumerState<MapPage> {
  static const _kampala = LatLng(0.3476, 32.5825);
  final _controller = MapController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  CameraFit? _fitFor(List<MyReport> reports) {
    if (reports.isEmpty) return null;
    return CameraFit.coordinates(
      coordinates: [for (final r in reports) LatLng(r.latitude, r.longitude)],
      padding: const EdgeInsets.all(72),
      maxZoom: 16.5,
    );
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(myReportsProvider).maybeWhen(
      data: (list) => list,
      orElse: () => null,
    );

    if (reports == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Map')),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.forest),
        ),
      );
    }

    final fit = _fitFor(reports);
    final statuses = reports.map((r) => r.status).toSet().toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Map')),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _controller,
            options: MapOptions(
              initialCenter: _kampala,
              initialZoom: 12,
              initialCameraFit: fit,
              minZoom: 5,
              maxZoom: 19,
            ),
            children: [
              TileLayer(
                urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                userAgentPackageName: 'com.smartwaste.smart_waste_app',
              ),
              MarkerLayer(
                markers: [
                  for (final r in reports)
                    Marker(
                      point: LatLng(r.latitude, r.longitude),
                      width: 48,
                      height: 48,
                      alignment: Alignment.topCenter, // pin tip sits on the point
                      child: GestureDetector(
                        onTap: () => showReportDetails(context, r),
                        child: Icon(
                          Icons.location_on,
                          size: 48,
                          color: r.status.color,
                          shadows: const [
                            Shadow(color: Colors.black26, blurRadius: 6),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
              RichAttributionWidget(
                attributions: [
                  TextSourceAttribution('OpenStreetMap contributors'),
                ],
              ),
            ],
          ),

          // Count chip
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(22),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.12),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.location_on,
                      size: 18, color: AppColors.forest),
                  const SizedBox(width: 6),
                  Text(
                    reports.length == 1
                        ? '1 report on the map'
                        : '${reports.length} reports on the map',
                    style: const TextStyle(
                        fontSize: 13, fontWeight: FontWeight.w700),
                  ),
                ],
              ),
            ),
          ),

          // "Show all" button
          if (fit != null)
            Positioned(
              right: 12,
              bottom: 44,
              child: Material(
                color: Colors.white,
                elevation: 3,
                shape: const CircleBorder(),
                child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: () => _controller.fitCamera(fit),
                  child: const Padding(
                    padding: EdgeInsets.all(12),
                    child: Icon(Icons.zoom_out_map_rounded,
                        color: AppColors.forest),
                  ),
                ),
              ),
            ),

          // Legend (only the statuses that are on the map)
          if (statuses.isNotEmpty)
            Positioned(
              left: 12,
              bottom: 40,
              right: 70,
              child: Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Wrap(
                  spacing: 14,
                  runSpacing: 6,
                  children: [
                    for (final s in statuses)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(s.icon, size: 14, color: s.color),
                          const SizedBox(width: 5),
                          Text(s.label,
                              style: const TextStyle(
                                  fontSize: 12, fontWeight: FontWeight.w700)),
                        ],
                      ),
                  ],
                ),
              ),
            ),

          // Empty state
          if (reports.isEmpty)
            Positioned(
              left: 20,
              right: 20,
              bottom: 40,
              child: Container(
                padding: const EdgeInsets.all(18),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Your reports will appear on this map after you send one.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 14, height: 1.4),
                    ),
                    const SizedBox(height: 14),
                    ElevatedButton.icon(
                      onPressed: () =>
                          Navigator.pushNamed(context, AppRoutes.capture),
                      icon: const Icon(Icons.photo_camera_rounded),
                      label: const Text('Report Waste'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}