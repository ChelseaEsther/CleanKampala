import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../../../shared/widgets/step_progress.dart';
import '../providers/connectivity_provider.dart';
import '../providers/report_draft_provider.dart';
import '../services/place_name_service.dart';

enum _LocStatus { loading, found, denied, deniedForever, serviceOff, error }

enum _NameState { idle, loading, found, unavailable }

class ConfirmLocationPage extends ConsumerStatefulWidget {
  const ConfirmLocationPage({super.key});

  @override
  ConsumerState<ConfirmLocationPage> createState() =>
      _ConfirmLocationPageState();
}

class _ConfirmLocationPageState extends ConsumerState<ConfirmLocationPage> {
  static const _kampala = LatLng(0.3476, 32.5825);

  final _mapController = MapController();
  final _center = ValueNotifier<LatLng>(_kampala);
  late final TextEditingController _landmark;

  _LocStatus _status = _LocStatus.loading;
  double? _accuracy;
  bool _usedLastKnown = false;
  bool _pinPlaced = false; // real GPS fix, or the user moved the map
  bool _adjusted = false; // the user moved the map themselves
  late final bool _hadLocation;

  // Place name (reverse lookup)
  _NameState _nameState = _NameState.idle;
  String? _placeName;
  Timer? _debounce;
  int _lookupId = 0;

  /// True when we have not got a good location yet, so the button should
  /// gently pulse to tell the citizen where to tap.
  bool get _needsLocateHint =>
      _status == _LocStatus.denied ||
          _status == _LocStatus.deniedForever ||
          _status == _LocStatus.serviceOff ||
          _status == _LocStatus.error ||
          (_status == _LocStatus.found && _usedLastKnown && !_adjusted);

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftProvider);
    _landmark = TextEditingController(text: draft.landmark);
    _hadLocation = draft.location != null;
    if (draft.location != null) {
      // Coming back from the Review page: keep what the citizen chose
      _center.value = draft.location!;
      _pinPlaced = true;
      _adjusted = draft.locationSource == 'manual_pin';
      _usedLastKnown = draft.locationSource == 'last_known';
      _accuracy = draft.gpsAccuracy;
      _status = _LocStatus.found;
      if (draft.placeName.isNotEmpty) {
        _placeName = draft.placeName;
        _nameState = _NameState.found;
      }
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _mapController.dispose();
    _center.dispose();
    _landmark.dispose();
    super.dispose();
  }

  // Wait until the map stops moving, then look up the place name
  void _scheduleLookup() {
    _debounce?.cancel();
    _lookupId++; // invalidates any lookup still in flight
    _debounce = Timer(const Duration(milliseconds: 900), _lookupName);
  }

  Future<void> _lookupName() async {
    final id = _lookupId;
    final point = _center.value;
    setState(() => _nameState = _NameState.loading);

    final name = await PlaceNameService.lookup(point);
    if (!mounted || id != _lookupId) return;

    setState(() {
      _placeName = name;
      _nameState = name == null ? _NameState.unavailable : _NameState.found;
    });
  }

  Future<void> _locate() async {
    setState(() => _status = _LocStatus.loading);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        if (!mounted) return;
        setState(() => _status = _LocStatus.serviceOff);
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        if (!mounted) return;
        setState(() => _status = _LocStatus.denied);
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        if (!mounted) return;
        setState(() => _status = _LocStatus.deniedForever);
        return;
      }

      // GPS works without internet, but a first fix can take a while.
      // If the live search times out, fall back to the last known position.
      Position? position;
      var usedLastKnown = false;
      try {
        position = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 25),
          ),
        );
      } catch (_) {
        try {
          position = await Geolocator.getLastKnownPosition();
        } catch (_) {}
        usedLastKnown = position != null;
      }
      if (!mounted) return;

      final fix = position;
      if (fix == null) {
        setState(() => _status = _LocStatus.error);
        return;
      }

      final point = LatLng(fix.latitude, fix.longitude);
      _mapController.move(point, 17);
      setState(() {
        _accuracy = usedLastKnown ? null : fix.accuracy;
        _usedLastKnown = usedLastKnown;
        _pinPlaced = true;
        _adjusted = false;
        _status = _LocStatus.found;
      });
      _scheduleLookup();
    } catch (_) {
      if (!mounted) return;
      setState(() => _status = _LocStatus.error);
    }
  }

  void _onMapMoved(MapCamera camera, bool hasGesture) {
    _center.value = camera.center;
    if (hasGesture) {
      _scheduleLookup();
      // Only rebuild the page the first time the citizen moves the map
      if (!_adjusted) {
        setState(() {
          _adjusted = true;
          _pinPlaced = true;
        });
      }
    }
  }

  void _confirm() {
    final draft = ref.read(reportDraftProvider.notifier);
    final source = _adjusted
        ? 'manual_pin'
        : (_usedLastKnown ? 'last_known' : 'gps');
    draft.setLocation(
      _center.value,
      accuracy: source == 'gps' ? _accuracy : null,
      source: source,
    );

    // Only save the place name if it is up to date for the current pin
    final nameIsFresh =
        !(_debounce?.isActive ?? false) && _nameState == _NameState.found;
    draft.setPlaceName(nameIsFresh ? (_placeName ?? '') : '');
    draft.setLandmark(_landmark.text.trim());

    Navigator.pushNamed(context, AppRoutes.review);
  }

  @override
  Widget build(BuildContext context) {
    final online = ref.watch(connectivityProvider).maybeWhen(
      data: (value) => value,
      orElse: () => true,
    );

    // When internet comes back, look up the place name if we are missing it
    ref.listen<AsyncValue<bool>>(connectivityProvider, (previous, next) {
      final isOnline = next.maybeWhen(data: (v) => v, orElse: () => true);
      if (isOnline && _pinPlaced && _placeName == null) _scheduleLookup();
    });

    final needsLandmark = !online || _nameState == _NameState.unavailable;

    return Scaffold(
      appBar: AppBar(title: const Text('Report Waste')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                keyboardDismissBehavior:
                ScrollViewKeyboardDismissBehavior.onDrag,
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StepProgress(current: 2, total: 3, label: 'Location'),
                    const SizedBox(height: 22),
                    const Text(
                      'Confirm the location',
                      style:
                      TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Move the map so the pin sits right on the waste.',
                      style:
                      TextStyle(fontSize: 14.5, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 16),
                    _StatusBanner(
                      status: _status,
                      adjusted: _adjusted,
                      accuracy: _accuracy,
                      lastKnown: _usedLastKnown,
                      onRetry: _locate,
                      onOpenAppSettings: Geolocator.openAppSettings,
                      onOpenLocationSettings: Geolocator.openLocationSettings,
                    ),
                    if (!online) ...[
                      const SizedBox(height: 12),
                      const _OfflineNote(),
                    ],
                    const SizedBox(height: 16),
                    _buildMap(online),
                    const SizedBox(height: 10),
                    const _LocateHint(),
                    const SizedBox(height: 14),
                    _PlaceCard(
                      state: _nameState,
                      name: _placeName,
                      center: _center,
                    ),
                    const SizedBox(height: 22),
                    const Text('Landmark (recommended)',
                        style:
                        TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _landmark,
                      maxLength: 120,
                      minLines: 1,
                      maxLines: 2,
                      textInputAction: TextInputAction.done,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: InputDecoration(
                        hintText:
                        'e.g. Opposite Nakasero Market gate, next to the blue kiosk',
                        helperText: needsLandmark
                            ? 'No road name found here. A landmark helps the team find the waste.'
                            : 'Helps the team find the exact spot, especially on unnamed roads.',
                        helperMaxLines: 2,
                        helperStyle: TextStyle(
                          color: needsLandmark
                              ? const Color(0xFFB45F06)
                              : AppColors.textMuted,
                          fontWeight:
                          needsLandmark ? FontWeight.w700 : FontWeight.w400,
                        ),
                        counterText: '',
                        prefixIcon: const Icon(Icons.flag_outlined,
                            color: AppColors.forest),
                        filled: true,
                        fillColor: Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 16),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide.none,
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: const BorderSide(
                              color: AppColors.forest, width: 1.8),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (!_pinPlaced)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Move the map to place the pin where the waste is.',
                        textAlign: TextAlign.center,
                        style:
                        TextStyle(fontSize: 13, color: AppColors.textMuted),
                      ),
                    ),
                  ElevatedButton(
                    onPressed: _pinPlaced ? _confirm : null,
                    child: const Text('Confirm Location & Review'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMap(bool online) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(24),
      child: SizedBox(
        height: 340,
        child: Stack(
          children: [
            FlutterMap(
              mapController: _mapController,
              options: MapOptions(
                initialCenter: _center.value,
                initialZoom: _hadLocation ? 17 : 14,
                minZoom: 5,
                maxZoom: 19,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.drag |
                  InteractiveFlag.pinchZoom |
                  InteractiveFlag.doubleTapZoom |
                  InteractiveFlag.flingAnimation,
                ),
                onMapReady: () {
                  if (!_hadLocation) {
                    _locate();
                  } else if (_placeName == null) {
                    _scheduleLookup();
                  }
                },
                onPositionChanged: _onMapMoved,
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'com.smartwaste.smart_waste_app',
                ),
                RichAttributionWidget(
                  attributions: [
                    TextSourceAttribution('OpenStreetMap contributors'),
                  ],
                ),
              ],
            ),
            // Small dot marking the exact spot under the pin tip
            IgnorePointer(
              child: Center(
                child: Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.3),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
            // The pin stays fixed; the map moves beneath it
            const IgnorePointer(
              child: Center(
                child: Padding(
                  padding: EdgeInsets.only(bottom: 48),
                  child: Icon(Icons.location_on,
                      size: 48, color: AppColors.forest),
                ),
              ),
            ),
            if (!online)
              Positioned(
                left: 12,
                top: 12,
                child: Container(
                  padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.wifi_off_rounded,
                          size: 14, color: Color(0xFFB45F06)),
                      SizedBox(width: 6),
                      Text('Offline · map pictures unavailable',
                          style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFB45F06))),
                    ],
                  ),
                ),
              ),
            // "Use my location" button (labelled, and pulses if we need it)
            Positioned(
              right: 16,
              bottom: 36,
              child: _LocateButton(
                onTap: _locate,
                pulse: _needsLocateHint,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The labelled "Use my location" button. Gently pulses to draw attention
/// when we do not have a good location yet.
class _LocateButton extends StatefulWidget {
  final VoidCallback onTap;
  final bool pulse;
  const _LocateButton({required this.onTap, required this.pulse});

  @override
  State<_LocateButton> createState() => _LocateButtonState();
}

class _LocateButtonState extends State<_LocateButton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1500),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant _LocateButton oldWidget) {
    super.didUpdateWidget(oldWidget);
    _sync();
  }

  void _sync() {
    if (widget.pulse) {
      if (!_controller.isAnimating) _controller.repeat();
    } else {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: Material(
        color: Colors.white,
        elevation: 4,
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: widget.onTap,
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.gps_fixed_rounded,
                    size: 20, color: AppColors.forest),
                SizedBox(width: 8),
                Text(
                  'Use my location',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      builder: (context, child) {
        final t = _controller.value;
        return Stack(
          alignment: Alignment.center,
          clipBehavior: Clip.none,
          children: [
            if (widget.pulse)
              Positioned.fill(
                child: Transform.scale(
                  scale: 1 + 0.25 * t,
                  child: Opacity(
                    opacity: (1 - t) * 0.5,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.forest,
                        borderRadius: BorderRadius.circular(30),
                      ),
                    ),
                  ),
                ),
              ),
            child!,
          ],
        );
      },
    );
  }
}

/// Small line under the map telling the citizen how to find their location.
class _LocateHint extends StatelessWidget {
  const _LocateHint();

  @override
  Widget build(BuildContext context) {
    return const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: EdgeInsets.only(top: 1),
          child: Icon(Icons.touch_app_outlined,
              size: 18, color: AppColors.forest),
        ),
        SizedBox(width: 8),
        Expanded(
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(text: 'Tap '),
                TextSpan(
                  text: 'Use my location',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
                TextSpan(
                  text:
                  ' on the map to jump to where you are. Then move the map to fine-tune the pin.',
                ),
              ],
            ),
            style: TextStyle(
              fontSize: 13,
              height: 1.4,
              color: AppColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}

class _OfflineNote extends StatelessWidget {
  const _OfflineNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF1DC),
        borderRadius: BorderRadius.circular(16),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.wifi_off_rounded, color: Color(0xFFB45F06), size: 22),
          SizedBox(width: 10),
          Expanded(
            child: Text(
              'You are offline. The map picture may stay blank, but your GPS pin still works. Please add a landmark below so the team can find the spot.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                fontWeight: FontWeight.w600,
                color: Color(0xFFB45F06),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceCard extends StatelessWidget {
  final _NameState state;
  final String? name;
  final ValueNotifier<LatLng> center;

  const _PlaceCard({
    required this.state,
    required this.name,
    required this.center,
  });

  Widget _nameLine() {
    switch (state) {
      case _NameState.idle:
        return const Text('Move the map to set the pin',
            style: TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w600,
                color: AppColors.textMuted));
      case _NameState.loading:
        return const Row(
          children: [
            SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.forest),
            ),
            SizedBox(width: 10),
            Text('Finding the place name…',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textMuted)),
          ],
        );
      case _NameState.found:
        return Text(name ?? '',
            style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w800));
      case _NameState.unavailable:
        return const Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Place name not available',
                style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textMuted)),
            SizedBox(height: 2),
            Text('Your pin location is still saved.',
                style: TextStyle(fontSize: 12.5, color: AppColors.textMuted)),
          ],
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(Icons.place_rounded, color: AppColors.forest),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Place',
                    style:
                    TextStyle(fontSize: 12, color: AppColors.textMuted)),
                const SizedBox(height: 2),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 250),
                  child: KeyedSubtree(
                    key: ValueKey('$state-$name'),
                    child: _nameLine(),
                  ),
                ),
                const SizedBox(height: 8),
                ValueListenableBuilder<LatLng>(
                  valueListenable: center,
                  builder: (_, point, _) => Row(
                    children: [
                      const Icon(Icons.my_location_rounded,
                          size: 14, color: AppColors.textMuted),
                      const SizedBox(width: 6),
                      Text(
                        '${point.latitude.toStringAsFixed(5)}, ${point.longitude.toStringAsFixed(5)}',
                        style: const TextStyle(
                            fontSize: 12.5, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatusBanner extends StatelessWidget {
  final _LocStatus status;
  final bool adjusted;
  final double? accuracy;
  final bool lastKnown;
  final VoidCallback onRetry;
  final VoidCallback onOpenAppSettings;
  final VoidCallback onOpenLocationSettings;

  const _StatusBanner({
    required this.status,
    required this.adjusted,
    required this.accuracy,
    required this.lastKnown,
    required this.onRetry,
    required this.onOpenAppSettings,
    required this.onOpenLocationSettings,
  });

  static const _warnBg = Color(0xFFFFF1DC);
  static const _warnFg = Color(0xFFB45F06);

  @override
  Widget build(BuildContext context) {
    late final IconData icon;
    late final String text;
    String? actionLabel;
    VoidCallback? action;
    var warning = false;

    switch (status) {
      case _LocStatus.loading:
        icon = Icons.gps_not_fixed_rounded;
        text = 'Finding your location…';
      case _LocStatus.found:
        icon = Icons.check_circle_rounded;
        if (adjusted) {
          text = 'Pin set. Move the map to fine-tune it.';
        } else if (lastKnown) {
          text =
          'Using your phone\'s last known location. Tap "Use my location" to refresh it, or move the map to the right spot.';
          warning = true;
        } else if (accuracy != null && accuracy! > 50) {
          text =
          'GPS signal is weak. Move the map to put the pin exactly on the waste.';
          warning = true;
        } else {
          text =
          'Location found${accuracy != null ? ' (about ${accuracy!.round()} m accuracy)' : ''}. Move the map if the pin is off.';
        }
      case _LocStatus.denied:
        icon = Icons.location_off_rounded;
        text =
        'Location permission is off. Tap "Use my location" and allow it, or place the pin yourself.';
        actionLabel = 'Allow location';
        action = onRetry;
        warning = true;
      case _LocStatus.deniedForever:
        icon = Icons.location_off_rounded;
        text =
        'Location is blocked for this app. Place the pin yourself, or turn it on in Settings.';
        actionLabel = 'Open Settings';
        action = onOpenAppSettings;
        warning = true;
      case _LocStatus.serviceOff:
        icon = Icons.location_disabled_rounded;
        text =
        'Your phone\'s GPS is switched off. Turn it on, then tap "Use my location", or place the pin yourself.';
        actionLabel = 'Turn on GPS';
        action = onOpenLocationSettings;
        warning = true;
      case _LocStatus.error:
        icon = Icons.error_outline_rounded;
        text =
        'We could not get your location. Tap "Use my location" to try again, or place the pin yourself.';
        actionLabel = 'Try again';
        action = onRetry;
        warning = true;
    }

    final fg = warning ? _warnFg : AppColors.forest;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: warning ? _warnBg : AppColors.mint,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              status == _LocStatus.loading
                  ? SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(
                    strokeWidth: 2.4, color: fg),
              )
                  : Icon(icon, color: fg, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text,
                    style: TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        fontWeight: FontWeight.w600,
                        color: fg)),
              ),
            ],
          ),
          if (actionLabel != null) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: action,
                style: TextButton.styleFrom(foregroundColor: fg),
                child: Text(actionLabel,
                    style: const TextStyle(fontWeight: FontWeight.w800)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
