import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_colors.dart';
import '../models/collection_task.dart';
import '../models/collector.dart';
import '../providers/collector_providers.dart';
import '../widgets/task_priority_badge.dart';

enum _PriorityFilter { all, high, medium, low }

class CollectorMapPage extends ConsumerStatefulWidget {
  const CollectorMapPage({
    super.key,
    required this.collector,
    required this.onOpenTask,
  });

  final Collector collector;
  final ValueChanged<CollectionTask> onOpenTask;

  @override
  ConsumerState<CollectorMapPage> createState() => _CollectorMapPageState();
}

class _CollectorMapPageState extends ConsumerState<CollectorMapPage> {
  static const _kampala = LatLng(.3476, 32.5825);
  final MapController _controller = MapController();
  _PriorityFilter _filter = _PriorityFilter.all;
  LatLng? _currentLocation;
  bool _locating = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tasksAsync = ref.watch(mapTasksProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Waste Location Map'),
        actions: [
          tasksAsync.maybeWhen(
            data: (tasks) => Padding(
              padding: const EdgeInsets.only(right: 14),
              child: Center(
                child: _TaskCount(count: _validTeamTasks(tasks).length),
              ),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      body: tasksAsync.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.forest),
        ),
        error: (error, stack) =>
            _MapError(onRetry: () => ref.invalidate(mapTasksProvider)),
        data: _buildMap,
      ),
    );
  }

  List<CollectionTask> _validTeamTasks(List<CollectionTask> tasks) => [
    for (final task in tasks)
      if (task.assignedTeamId == widget.collector.teamId &&
          _hasValidCoordinates(task))
        task,
  ];

  bool _hasValidCoordinates(CollectionTask task) =>
      task.latitude.isFinite &&
      task.longitude.isFinite &&
      task.latitude >= -90 &&
      task.latitude <= 90 &&
      task.longitude >= -180 &&
      task.longitude <= 180;

  Widget _buildMap(List<CollectionTask> tasks) {
    final ownedTasks = tasks
        .where((task) => task.assignedTeamId == widget.collector.teamId)
        .toList(growable: false);
    final teamTasks = ownedTasks
        .where(_hasValidCoordinates)
        .toList(growable: false);
    final invalidCoordinateCount = ownedTasks.length - teamTasks.length;
    final visibleTasks = teamTasks
        .where(_matchesFilter)
        .toList(growable: false);
    final fit = _fitFor(teamTasks);

    return Stack(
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
              maxNativeZoom: 19,
            ),
            MarkerLayer(
              markers: [
                for (final task in visibleTasks) _taskMarker(task),
                if (_currentLocation case final point?) _currentMarker(point),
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
          top: 12,
          left: 12,
          right: 12,
          child: _PriorityFilters(
            selected: _filter,
            counts: {
              _PriorityFilter.all: teamTasks.length,
              _PriorityFilter.high: _count(teamTasks, PriorityLevel.high),
              _PriorityFilter.medium: _count(teamTasks, PriorityLevel.medium),
              _PriorityFilter.low: _count(teamTasks, PriorityLevel.low),
            },
            onSelected: (filter) => setState(() => _filter = filter),
          ),
        ),
        if (ownedTasks.isEmpty)
          Positioned(
            top: 78,
            left: 18,
            right: 18,
            child: _InfoBanner(
              icon: Icons.location_off_outlined,
              message: 'No assigned task locations are available to show.',
            ),
          )
        else if (teamTasks.isEmpty)
          Positioned(
            top: 78,
            left: 18,
            right: 18,
            child: _InfoBanner(
              icon: Icons.warning_amber_rounded,
              message: 'Assigned tasks have no usable coordinates, so no markers can be placed.',
            ),
          )
        else if (visibleTasks.isEmpty)
          Positioned(
            top: 78,
            left: 18,
            right: 18,
            child: _InfoBanner(
              icon: Icons.filter_alt_off_rounded,
              message: 'No ${_filter.name} priority task locations.',
            ),
          )
        else if (invalidCoordinateCount > 0)
          Positioned(
            top: 78,
            left: 18,
            right: 18,
            child: _InfoBanner(
              icon: Icons.warning_amber_rounded,
              message:
                  '$invalidCoordinateCount task location${invalidCoordinateCount == 1 ? '' : 's'} could not be shown because coordinates are missing or invalid.',
            ),
          ),
        Positioned(
          right: 12,
          bottom: 132,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _MapActionButton(
                tooltip: 'Zoom to team tasks',
                icon: Icons.zoom_out_map_rounded,
                onPressed: fit == null
                    ? null
                    : () => _controller.fitCamera(fit),
              ),
              const SizedBox(height: 10),
              _MapActionButton(
                tooltip: 'Show my location',
                onPressed: _locating ? null : _showCurrentLocation,
                child: _locating
                    ? const SizedBox(
                        width: 21,
                        height: 21,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.2,
                          color: AppColors.forest,
                        ),
                      )
                    : const Icon(Icons.my_location_rounded),
              ),
            ],
          ),
        ),
        Positioned(left: 12, bottom: 12, child: _MapLegend()),
      ],
    );
  }

  CameraFit? _fitFor(List<CollectionTask> tasks) {
    if (tasks.isEmpty) return null;
    return CameraFit.coordinates(
      coordinates: [
        for (final task in tasks) LatLng(task.latitude, task.longitude),
      ],
      padding: const EdgeInsets.fromLTRB(72, 108, 72, 150),
      maxZoom: 16.5,
    );
  }

  bool _matchesFilter(CollectionTask task) => switch (_filter) {
    _PriorityFilter.all => true,
    _PriorityFilter.high => task.priorityLevel == PriorityLevel.high,
    _PriorityFilter.medium => task.priorityLevel == PriorityLevel.medium,
    _PriorityFilter.low => task.priorityLevel == PriorityLevel.low,
  };

  int _count(List<CollectionTask> tasks, PriorityLevel priority) =>
      tasks.where((task) => task.priorityLevel == priority).length;

  Marker _taskMarker(CollectionTask task) {
    final color = _priorityColor(task.priorityLevel);
    final inProgress = task.assignmentStatus == AssignmentStatus.inProgress;
    return Marker(
      point: LatLng(task.latitude, task.longitude),
      width: 54,
      height: 58,
      alignment: Alignment.topCenter,
      child: Semantics(
        button: true,
        label:
            '${task.referenceCode}, ${task.placeName}, ${task.priorityLevel.name} priority, ${_statusLabel(task)}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showTaskSummary(task),
          child: SizedBox(
            width: 54,
            height: 58,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                Icon(Icons.location_on_rounded, size: 48, color: color),
                Positioned(
                  top: 8,
                  child: Icon(
                    inProgress
                        ? Icons.autorenew_rounded
                        : Icons.assignment_outlined,
                    size: 17,
                    color: Colors.white,
                  ),
                ),
                Positioned(
                  right: 1,
                  top: 1,
                  child: Container(
                    width: 17,
                    height: 17,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      shape: inProgress ? BoxShape.circle : BoxShape.rectangle,
                      borderRadius: inProgress
                          ? null
                          : BorderRadius.circular(4),
                      border: Border.all(color: color, width: 1.5),
                    ),
                    child: Icon(
                      inProgress
                          ? Icons.play_arrow_rounded
                          : Icons.assignment_turned_in_outlined,
                      size: 11,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Marker _currentMarker(LatLng point) => Marker(
    point: point,
    width: 48,
    height: 48,
    child: const Icon(
      Icons.my_location_rounded,
      size: 34,
      color: Color(0xFF1976D2),
      shadows: [Shadow(color: Colors.white, blurRadius: 8)],
    ),
  );

  Future<void> _showTaskSummary(CollectionTask task) async {
    final shouldOpen = await showModalBottomSheet<bool>(
      context: context,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 6, 20, 22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      task.referenceCode,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                  TaskPriorityBadge(level: task.priorityLevel),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(
                    Icons.location_on_outlined,
                    color: AppColors.forest,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${task.placeName} · ${task.landmark}',
                      style: const TextStyle(
                        color: AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _TaskStatusPill(task: task),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                height: 52,
                child: ElevatedButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.open_in_new_rounded),
                  label: const Text('Open Task Details'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (shouldOpen == true && mounted) widget.onOpenTask(task);
  }

  Future<void> _showCurrentLocation() async {
    setState(() => _locating = true);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        _showLocationMessage(
          'Location services are off. The team map is still available.',
          actionLabel: 'Settings',
          action: Geolocator.openLocationSettings,
        );
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        _showLocationMessage(
          'Location permission was denied. You can still browse team tasks.',
        );
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        _showLocationMessage(
          'Allow location access in app settings to show your position.',
          actionLabel: 'Settings',
          action: Geolocator.openAppSettings,
        );
        return;
      }

      final position = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 15),
        ),
      );
      if (!mounted) return;
      final point = LatLng(position.latitude, position.longitude);
      setState(() => _currentLocation = point);
      _controller.move(point, 15);
    } on TimeoutException {
      _showLocationMessage(
        'Your location is taking too long to respond. Try again when GPS is available.',
      );
    } catch (_) {
      _showLocationMessage(
        'Could not get your location. The team task map remains available.',
      );
    } finally {
      if (mounted) setState(() => _locating = false);
    }
  }

  void _showLocationMessage(
    String message, {
    String? actionLabel,
    Future<bool> Function()? action,
  }) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: actionLabel == null || action == null
              ? null
              : SnackBarAction(label: actionLabel, onPressed: () => action()),
        ),
      );
  }
}

class _PriorityFilters extends StatelessWidget {
  const _PriorityFilters({
    required this.selected,
    required this.counts,
    required this.onSelected,
  });

  final _PriorityFilter selected;
  final Map<_PriorityFilter, int> counts;
  final ValueChanged<_PriorityFilter> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    primary: false,
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final filter in _PriorityFilter.values)
          Padding(
            padding: const EdgeInsets.only(right: 7),
            child: ChoiceChip(
              label: Text('${_filterLabel(filter)}  ${counts[filter] ?? 0}'),
              selected: selected == filter,
              onSelected: (_) => onSelected(filter),
              selectedColor: AppColors.mint,
              backgroundColor: Colors.white,
              showCheckmark: false,
              labelStyle: TextStyle(
                color: selected == filter
                    ? AppColors.forest
                    : AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
              side: BorderSide(
                color: selected == filter
                    ? AppColors.sage
                    : const Color(0xFFDDE3DE),
              ),
            ),
          ),
      ],
    ),
  );

  String _filterLabel(_PriorityFilter filter) => switch (filter) {
    _PriorityFilter.all => 'All',
    _PriorityFilter.high => 'High',
    _PriorityFilter.medium => 'Medium',
    _PriorityFilter.low => 'Low',
  };
}

class _TaskCount extends StatelessWidget {
  const _TaskCount({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
    decoration: BoxDecoration(
      color: AppColors.mint,
      borderRadius: BorderRadius.circular(20),
    ),
    child: Text(
      '$count locations',
      style: const TextStyle(
        color: AppColors.forest,
        fontSize: 12,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _MapLegend extends StatelessWidget {
  const _MapLegend();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(16),
      boxShadow: const [
        BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    child: const Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Priority',
          style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
        ),
        SizedBox(height: 6),
        Wrap(
          spacing: 10,
          children: [
            _LegendDot(color: AppColors.high, label: 'High'),
            _LegendDot(color: AppColors.medium, label: 'Medium'),
            _LegendDot(color: AppColors.resolved, label: 'Low'),
          ],
        ),
        SizedBox(height: 7),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.assignment_outlined, size: 13, color: AppColors.forest),
            SizedBox(width: 4),
            Text('Assigned', style: TextStyle(fontSize: 10)),
            SizedBox(width: 9),
            Icon(Icons.autorenew_rounded, size: 13, color: AppColors.forest),
            SizedBox(width: 4),
            Text('In progress', style: TextStyle(fontSize: 10)),
          ],
        ),
        SizedBox(height: 5),
        Text(
          'Map imagery needs internet access.',
          style: TextStyle(fontSize: 9.5, color: AppColors.textMuted),
        ),
      ],
    ),
  );
}

class _LegendDot extends StatelessWidget {
  const _LegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Container(
        width: 9,
        height: 9,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
      const SizedBox(width: 4),
      Text(label, style: const TextStyle(fontSize: 10)),
    ],
  );
}

class _MapActionButton extends StatelessWidget {
  const _MapActionButton({this.tooltip, this.icon, this.child, this.onPressed});

  final String? tooltip;
  final IconData? icon;
  final Widget? child;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    elevation: 3,
    shape: const CircleBorder(),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onPressed,
      color: AppColors.forest,
      icon: child ?? Icon(icon),
      constraints: const BoxConstraints.tightFor(width: 50, height: 50),
    ),
  );
}

class _InfoBanner extends StatelessWidget {
  const _InfoBanner({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 11),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .96),
      borderRadius: BorderRadius.circular(15),
      boxShadow: const [
        BoxShadow(color: Colors.black12, blurRadius: 8, offset: Offset(0, 2)),
      ],
    ),
    child: Row(
      children: [
        Icon(icon, size: 19, color: AppColors.forest),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            message,
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textPrimary,
              height: 1.35,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class _TaskStatusPill extends StatelessWidget {
  const _TaskStatusPill({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) {
    final inProgress = task.assignmentStatus == AssignmentStatus.inProgress;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            inProgress ? Icons.autorenew_rounded : Icons.assignment_outlined,
            size: 15,
            color: AppColors.forest,
          ),
          const SizedBox(width: 5),
          Text(
            _statusLabel(task),
            style: const TextStyle(
              color: AppColors.forest,
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
  }
}

class _MapError extends StatelessWidget {
  const _MapError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.cloud_off_rounded,
            size: 44,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          const Text(
            'Could not load your team’s map locations.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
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

Color _priorityColor(PriorityLevel level) => switch (level) {
  PriorityLevel.high => AppColors.high,
  PriorityLevel.medium => AppColors.medium,
  PriorityLevel.low => AppColors.resolved,
  PriorityLevel.unavailable => AppColors.textMuted,
};

String _statusLabel(CollectionTask task) => switch (task.reportStatus) {
  ReportStatus.reported => 'Reported',
  ReportStatus.verified => 'Verified',
  ReportStatus.assigned => 'Assigned',
  ReportStatus.inProgress => 'In Progress',
  ReportStatus.collected => 'Collected',
  ReportStatus.resolved => 'Resolved',
  ReportStatus.rejected => 'Rejected',
};
