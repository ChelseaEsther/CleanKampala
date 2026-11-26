import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/app_colors.dart';
import '../models/collection_task.dart';
import '../providers/collector_providers.dart';
import '../widgets/task_priority_badge.dart';

enum _LocationState {
  loading,
  available,
  servicesOff,
  permissionDenied,
  permissionDeniedForever,
  unavailable,
  timedOut,
}

class NavigationPage extends ConsumerStatefulWidget {
  const NavigationPage({super.key, required this.task});

  final CollectionTask task;

  @override
  ConsumerState<NavigationPage> createState() => _NavigationPageState();
}

class _NavigationPageState extends ConsumerState<NavigationPage> {
  final MapController _mapController = MapController();
  CollectionTask? _task;
  Position? _position;
  _LocationState _locationState = _LocationState.loading;
  bool _loadingTask = true;
  bool _locating = false;
  bool _mapReady = false;
  bool _openingMaps = false;
  bool _copyingCoordinates = false;
  String? _taskError;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadTask);
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  Future<void> _loadTask() async {
    if (mounted) {
      setState(() {
        _loadingTask = true;
        _taskError = null;
      });
    }
    try {
      final repository = ref.read(taskRepositoryProvider);
      final collector = await repository.getCurrentCollector();
      if (collector == null || collector.teamId != widget.task.assignedTeamId) {
        throw StateError('This destination is unavailable to your team.');
      }
      final task = await repository.getTaskById(widget.task.id);
      if (task == null || task.assignedTeamId != collector.teamId) {
        throw StateError('This destination is unavailable to your team.');
      }
      if (!mounted) return;
      setState(() {
        _task = task;
        _loadingTask = false;
        _locationState = _LocationState.loading;
      });
      unawaited(_requestCurrentLocation());
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _task = null;
        _taskError =
            'This task is unavailable to your team or could not be loaded.';
        _loadingTask = false;
      });
    }
  }

  Future<void> _requestCurrentLocation() async {
    if (_locating) return;
    setState(() {
      _locating = true;
      _locationState = _LocationState.loading;
    });
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _setLocationState(_LocationState.servicesOff);
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        _setLocationState(_LocationState.permissionDenied);
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        _setLocationState(_LocationState.permissionDeniedForever);
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!_validCoordinates(position.latitude, position.longitude)) {
        _setLocationState(_LocationState.unavailable);
        return;
      }
      if (!mounted) return;
      setState(() {
        _position = position;
        _locationState = _LocationState.available;
      });
      _fitWhenReady();
    } on TimeoutException {
      _setLocationState(_LocationState.timedOut);
    } catch (_) {
      _setLocationState(_LocationState.unavailable);
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _setLocationState(_LocationState state) {
    if (mounted) setState(() => _locationState = state);
  }

  @override
  Widget build(BuildContext context) {
    if (_loadingTask) {
      return Scaffold(
        appBar: AppBar(title: const Text('Navigation')),
        body: const Center(
          child: CircularProgressIndicator(color: AppColors.forest),
        ),
      );
    }
    final task = _task;
    if (task == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Navigation')),
        body: _TaskLoadError(
          message: _taskError ?? 'Task unavailable.',
          onRetry: _loadTask,
        ),
      );
    }

    final hasDestination = _validCoordinates(task.latitude, task.longitude);
    final distanceMeters = hasDestination && _position != null
        ? Geolocator.distanceBetween(
            _position!.latitude,
            _position!.longitude,
            task.latitude,
            task.longitude,
          )
        : null;

    return Scaffold(
      appBar: AppBar(title: const Text('Navigation')),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          _DestinationCard(task: task, hasCoordinates: hasDestination),
          const SizedBox(height: 14),
          _buildMap(task, hasDestination),
          const SizedBox(height: 14),
          _CurrentLocationCard(
            state: _locationState,
            position: _position,
            locating: _locating,
            onRetry: _requestCurrentLocation,
            onOpenSettings: _openSettings,
          ),
          if (distanceMeters != null && distanceMeters.isFinite) ...[
            const SizedBox(height: 14),
            _DistanceCard(distanceMeters: distanceMeters),
          ],
          const SizedBox(height: 14),
          _NavigationActions(
            hasCoordinates: hasDestination,
            openingMaps: _openingMaps,
            copyingCoordinates: _copyingCoordinates,
            onOpenMaps: _openExternalMaps,
            onCopyCoordinates: _copyCoordinates,
          ),
          const SizedBox(height: 12),
          const Text(
            'This screen does not calculate routes or travel times. Open a maps app for route guidance.',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: AppColors.textMuted,
              fontSize: 12,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMap(CollectionTask task, bool hasDestination) {
    if (!hasDestination) {
      return Container(
        height: 190,
        decoration: _cardDecoration(color: AppColors.mint),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.location_off_outlined,
                  size: 36,
                  color: AppColors.forest,
                ),
                SizedBox(height: 10),
                Text(
                  'Destination coordinates are unavailable, so the map cannot place this task.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.forest, height: 1.4),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final destination = LatLng(task.latitude, task.longitude);
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: SizedBox(
        height: 270,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: destination,
                initialZoom: 14,
                initialCameraFit: _fitFor(task),
                minZoom: 5,
                maxZoom: 19,
                onMapReady: _onMapReady,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.smartwaste.smart_waste_app',
                  maxNativeZoom: 19,
                ),
                MarkerLayer(
                  markers: [
                    Marker(
                      point: destination,
                      width: 46,
                      height: 52,
                      alignment: Alignment.topCenter,
                      child: const Icon(
                        Icons.location_on_rounded,
                        size: 46,
                        color: AppColors.high,
                      ),
                    ),
                    if (_position != null)
                      Marker(
                        point: LatLng(
                          _position!.latitude,
                          _position!.longitude,
                        ),
                        width: 42,
                        height: 42,
                        child: const Icon(
                          Icons.my_location_rounded,
                          size: 32,
                          color: Color(0xFF1976D2),
                          shadows: [Shadow(color: Colors.white, blurRadius: 8)],
                        ),
                      ),
                  ],
                ),
                RichAttributionWidget(
                  alignment: AttributionAlignment.bottomRight,
                  attributions: const [
                    TextSourceAttribution('© OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
            Positioned(
              top: 10,
              right: 10,
              child: Material(
                color: Colors.white,
                elevation: 2,
                shape: const CircleBorder(),
                child: IconButton(
                  tooltip: 'Fit destination and current location',
                  onPressed: _fitMap,
                  icon: const Icon(Icons.zoom_out_map_rounded),
                  color: AppColors.forest,
                  constraints: const BoxConstraints.tightFor(
                    width: 48,
                    height: 48,
                  ),
                ),
              ),
            ),
            Positioned(
              left: 10,
              right: 64,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: .94),
                  borderRadius: BorderRadius.circular(13),
                ),
                child: const Text(
                  'Map imagery requires internet access.',
                  style: TextStyle(color: AppColors.textMuted, fontSize: 11),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  CameraFit _fitFor(CollectionTask task) {
    final points = <LatLng>[
      LatLng(task.latitude, task.longitude),
      if (_position != null) LatLng(_position!.latitude, _position!.longitude),
    ];
    return CameraFit.coordinates(
      coordinates: points,
      padding: const EdgeInsets.all(64),
      maxZoom: 16.5,
    );
  }

  void _onMapReady() {
    _mapReady = true;
    if (_position != null) _fitWhenReady();
  }

  void _fitWhenReady() {
    if (!_mapReady || !mounted) return;
    final task = _task;
    if (task == null || !_validCoordinates(task.latitude, task.longitude)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mapController.fitCamera(_fitFor(task));
    });
  }

  void _fitMap() {
    final task = _task;
    if (task != null && _validCoordinates(task.latitude, task.longitude)) {
      _mapController.fitCamera(_fitFor(task));
    }
  }

  Future<void> _openLocationSettings() async {
    try {
      await Geolocator.openLocationSettings();
    } catch (_) {
      _showMessage('Could not open location settings on this device.');
    }
  }

  Future<void> _openSettings() async {
    if (_locationState == _LocationState.permissionDeniedForever) {
      await _openAppSettings();
    } else {
      await _openLocationSettings();
    }
  }

  Future<void> _openAppSettings() async {
    try {
      await Geolocator.openAppSettings();
    } catch (_) {
      _showMessage('Could not open app settings on this device.');
    }
  }

  Future<void> _openExternalMaps() async {
    final task = _task;
    if (task == null || !_validCoordinates(task.latitude, task.longitude)) {
      _showMessage('Destination coordinates are unavailable.');
      return;
    }
    setState(() => _openingMaps = true);
    final uri = Uri.https('www.google.com', '/maps/search/', {
      'api': '1',
      'query': '${task.latitude},${task.longitude}',
    });
    var opened = false;
    try {
      opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      // Some devices do not expose an app that accepts external launches.
    }
    if (!opened) {
      try {
        opened = await launchUrl(uri, mode: LaunchMode.platformDefault);
      } catch (_) {
        opened = false;
      }
    }
    if (mounted) {
      setState(() => _openingMaps = false);
      if (!opened) {
        _showMessage(
          'Could not open a maps app or browser. Copy the coordinates instead.',
        );
      }
    }
  }

  Future<void> _copyCoordinates() async {
    final task = _task;
    if (task == null || !_validCoordinates(task.latitude, task.longitude)) {
      _showMessage('Destination coordinates are unavailable.');
      return;
    }
    setState(() => _copyingCoordinates = true);
    try {
      await Clipboard.setData(
        ClipboardData(text: '${task.latitude}, ${task.longitude}'),
      );
      if (mounted) _showMessage('Destination coordinates copied.');
    } catch (_) {
      if (mounted) _showMessage('Could not copy the destination coordinates.');
    } finally {
      if (mounted) setState(() => _copyingCoordinates = false);
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }
}

class _DestinationCard extends StatelessWidget {
  const _DestinationCard({required this.task, required this.hasCoordinates});

  final CollectionTask task;
  final bool hasCoordinates;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.flag_outlined, color: AppColors.forest, size: 21),
            const SizedBox(width: 8),
            const Expanded(
              child: Text(
                'Destination',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
            ),
            TaskPriorityBadge(level: task.priorityLevel),
          ],
        ),
        const SizedBox(height: 14),
        Text(
          task.referenceCode,
          style: const TextStyle(
            color: AppColors.forest,
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 7),
        Text(
          task.placeName.trim().isEmpty
              ? 'Destination location unavailable'
              : task.placeName,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
          ),
        ),
        if (task.landmark.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            task.landmark,
            style: const TextStyle(color: AppColors.textMuted),
          ),
        ],
        if (task.division.trim().isNotEmpty) ...[
          const SizedBox(height: 4),
          Text(
            task.division,
            style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
          ),
        ],
        const SizedBox(height: 12),
        _NavigationStatus(status: task.reportStatus),
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(
              Icons.my_location_outlined,
              color: AppColors.forest,
              size: 17,
            ),
            const SizedBox(width: 7),
            Expanded(
              child: Text(
                hasCoordinates
                    ? '${task.latitude.toStringAsFixed(5)}, ${task.longitude.toStringAsFixed(5)}'
                    : 'Destination coordinates unavailable',
                style: const TextStyle(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                  fontSize: 13,
                ),
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _NavigationStatus extends StatelessWidget {
  const _NavigationStatus({required this.status});

  final ReportStatus status;

  @override
  Widget build(BuildContext context) {
    final (label, icon, color) = switch (status) {
      ReportStatus.reported => (
        'Reported',
        Icons.assignment_outlined,
        AppColors.textMuted,
      ),
      ReportStatus.verified => (
        'Verified',
        Icons.verified_outlined,
        AppColors.forest,
      ),
      ReportStatus.assigned => (
        'Assigned',
        Icons.assignment_outlined,
        AppColors.forest,
      ),
      ReportStatus.inProgress => (
        'In progress',
        Icons.pending_actions_rounded,
        AppColors.medium,
      ),
      ReportStatus.collected => (
        'Collected',
        Icons.inventory_2_outlined,
        AppColors.resolved,
      ),
      ReportStatus.resolved => (
        'Resolved',
        Icons.check_circle_outline_rounded,
        AppColors.resolved,
      ),
      ReportStatus.rejected => (
        'Rejected',
        Icons.cancel_outlined,
        AppColors.high,
      ),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .10),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: color),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _CurrentLocationCard extends StatelessWidget {
  const _CurrentLocationCard({
    required this.state,
    required this.position,
    required this.locating,
    required this.onRetry,
    required this.onOpenSettings,
  });

  final _LocationState state;
  final Position? position;
  final bool locating;
  final Future<void> Function() onRetry;
  final Future<void> Function() onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final description = switch (state) {
      _LocationState.loading => 'Getting a single current-location fix…',
      _LocationState.available =>
        position == null
            ? 'Current location unavailable.'
            : '${position!.latitude.toStringAsFixed(5)}, ${position!.longitude.toStringAsFixed(5)}',
      _LocationState.servicesOff =>
        'Turn on Location services. Destination details remain available.',
      _LocationState.permissionDenied => 'Location permission was denied. You can still use the destination information.',
      _LocationState.permissionDeniedForever =>
        'Allow location access in app settings to show your position.',
      _LocationState.unavailable =>
        'Current location is unavailable. Check GPS and try again.',
      _LocationState.timedOut =>
        'GPS took too long to respond. Try again when location is available.',
    };
    final showSettings =
        state == _LocationState.servicesOff ||
        state == _LocationState.permissionDeniedForever;
    final canRetry = state != _LocationState.loading;
    return Container(
      padding: const EdgeInsets.all(17),
      decoration: _cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.my_location_rounded,
                color: AppColors.forest,
                size: 20,
              ),
              SizedBox(width: 8),
              Text(
                'Current location',
                style: TextStyle(
                  color: AppColors.textPrimary,
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 11),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (locating) ...[
                const SizedBox(
                  width: 17,
                  height: 17,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.forest,
                  ),
                ),
                const SizedBox(width: 9),
              ],
              Expanded(
                child: Text(
                  description,
                  style: TextStyle(
                    color: state == _LocationState.available
                        ? AppColors.textPrimary
                        : AppColors.textMuted,
                    fontWeight: state == _LocationState.available
                        ? FontWeight.w700
                        : FontWeight.w500,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (state == _LocationState.permissionDeniedForever ||
              state == _LocationState.servicesOff ||
              state == _LocationState.permissionDenied ||
              state == _LocationState.timedOut ||
              state == _LocationState.unavailable) ...[
            const SizedBox(height: 10),
            Text(
              state == _LocationState.permissionDeniedForever
                  ? 'Open app settings and allow location while using the app.'
                  : state == _LocationState.servicesOff
                  ? 'Enable device Location, then return here and retry.'
                  : 'You can continue with the destination and copy its coordinates.',
              style: const TextStyle(
                color: AppColors.textMuted,
                fontSize: 12,
                height: 1.4,
              ),
            ),
          ],
          if (canRetry && state != _LocationState.available) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (showSettings)
                  OutlinedButton.icon(
                    onPressed: onOpenSettings,
                    icon: const Icon(Icons.settings_outlined),
                    label: const Text('Open settings'),
                  ),
                OutlinedButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh_rounded),
                  label: const Text('Try again'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _DistanceCard extends StatelessWidget {
  const _DistanceCard({required this.distanceMeters});

  final double distanceMeters;

  @override
  Widget build(BuildContext context) {
    final distance = distanceMeters < 1000
        ? '${distanceMeters.round()} m'
        : '${(distanceMeters / 1000).toStringAsFixed(distanceMeters < 10000 ? 1 : 0)} km';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.sage),
      ),
      child: Row(
        children: [
          const Icon(Icons.straighten_rounded, color: AppColors.forest),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'Approximate straight-line distance',
              style: TextStyle(
                color: AppColors.forest,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          Text(
            distance,
            style: const TextStyle(
              color: AppColors.forest,
              fontSize: 17,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}

class _NavigationActions extends StatelessWidget {
  const _NavigationActions({
    required this.hasCoordinates,
    required this.openingMaps,
    required this.copyingCoordinates,
    required this.onOpenMaps,
    required this.onCopyCoordinates,
  });

  final bool hasCoordinates;
  final bool openingMaps;
  final bool copyingCoordinates;
  final Future<void> Function() onOpenMaps;
  final Future<void> Function() onCopyCoordinates;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      SizedBox(
        height: 54,
        child: ElevatedButton.icon(
          onPressed: !hasCoordinates || openingMaps ? null : onOpenMaps,
          icon: openingMaps
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.open_in_new_rounded),
          label: Text(openingMaps ? 'Opening maps…' : 'Open in Maps'),
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        height: 52,
        child: OutlinedButton.icon(
          onPressed: !hasCoordinates || copyingCoordinates
              ? null
              : onCopyCoordinates,
          icon: copyingCoordinates
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppColors.forest,
                  ),
                )
              : const Icon(Icons.copy_rounded),
          label: const Text('Copy destination coordinates'),
        ),
      ),
      if (!hasCoordinates) ...[
        const SizedBox(height: 8),
        const Text(
          'Maps and coordinate copying are unavailable without valid destination coordinates.',
          textAlign: TextAlign.center,
          style: TextStyle(color: AppColors.textMuted, fontSize: 12),
        ),
      ],
    ],
  );
}

class _TaskLoadError extends StatelessWidget {
  const _TaskLoadError({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(26),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.location_off_outlined,
            size: 46,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 14),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Try again'),
          ),
        ],
      ),
    ),
  );
}

bool _validCoordinates(double latitude, double longitude) =>
    latitude.isFinite &&
    longitude.isFinite &&
    latitude >= -90 &&
    latitude <= 90 &&
    longitude >= -180 &&
    longitude <= 180;

BoxDecoration _cardDecoration({Color color = Colors.white}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(21),
  border: Border.all(color: const Color(0xFFE5EAE6)),
  boxShadow: [
    BoxShadow(
      color: AppColors.forest.withValues(alpha: .05),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ],
);
