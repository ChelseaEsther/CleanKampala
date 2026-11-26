// Shows Real reports
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_colors.dart';
import '../models/my_report.dart';
import '../providers/my_reports_provider.dart';
import '../providers/shell_tab_provider.dart';

class MapPreviewCard extends ConsumerWidget {
  const MapPreviewCard({super.key});

  static const _kampala = LatLng(0.3476, 32.5825);

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(myReportsProvider).maybeWhen(
      data: (list) => list,
      orElse: () => const <MyReport>[],
    );
    final points = [
      for (final r in reports) LatLng(r.latitude, r.longitude),
    ];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.map_rounded, color: AppColors.forest),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Your reports',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                ),
                if (reports.isNotEmpty)
                  Text(
                    reports.length == 1 ? '1 pin' : '${reports.length} pins',
                    style: const TextStyle(
                        fontSize: 12.5, color: AppColors.textMuted),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: SizedBox(
                height: 170,
                child: RepaintBoundary(
                  child: Stack(
                    children: [
                      // Display-only map so it never fights page scrolling.
                      // The key rebuilds the map when the number of reports changes.
                      IgnorePointer(
                        child: FlutterMap(
                          key: ValueKey(reports.length),
                          options: MapOptions(
                            initialCenter: _kampala,
                            initialZoom: 12.5,
                            initialCameraFit: points.isEmpty
                                ? null
                                : CameraFit.coordinates(
                              coordinates: points,
                              padding: const EdgeInsets.all(44),
                              maxZoom: 15.5,
                            ),
                            interactionOptions: const InteractionOptions(
                                flags: InteractiveFlag.none),
                          ),
                          children: [
                            TileLayer(
                              urlTemplate:
                              'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                              userAgentPackageName:
                              'com.smartwaste.smart_waste_app',
                            ),
                            MarkerLayer(
                              markers: [
                                for (final r in reports)
                                  Marker(
                                    point: LatLng(r.latitude, r.longitude),
                                    width: 34,
                                    height: 34,
                                    alignment: Alignment.topCenter,
                                    child: Icon(Icons.location_on,
                                        color: r.status.color, size: 34),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                      if (reports.isEmpty)
                        Align(
                          alignment: Alignment.bottomCenter,
                          child: Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Text(
                              'Your reports will show here',
                              style: TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700),
                            ),
                          ),
                        ),
                      // Tap area: opens the Map tab
                      Positioned.fill(
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: () =>
                                ref.read(shellTabProvider.notifier).select(2),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            const Row(
              children: [
                Icon(Icons.touch_app_outlined,
                    size: 16, color: AppColors.textMuted),
                SizedBox(width: 6),
                Text('Tap the map to open it full screen',
                    style:
                    TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}