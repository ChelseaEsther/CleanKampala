import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../../../core/date_format.dart';
import '../../../shared/widgets/step_progress.dart';
import '../models/my_report.dart';
import '../providers/my_reports_provider.dart';
import '../providers/citizen_session_provider.dart';
import '../providers/report_draft_provider.dart';
import '../widgets/fade_slide_in.dart';

class ReviewReportPage extends ConsumerStatefulWidget {
  const ReviewReportPage({super.key});

  @override
  ConsumerState<ReviewReportPage> createState() => _ReviewReportPageState();
}

class _ReviewReportPageState extends ConsumerState<ReviewReportPage> {
  final DateTime _reportedAt = DateTime.now();
  final _formKey = GlobalKey<FormState>();
  final _contactKey = GlobalKey();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(reportDraftProvider);
    var name = draft.contactName;
    var phone = draft.contactPhone;

    // Fill in from the citizen's most recent report, so they do not retype
    if (name.isEmpty && phone.isEmpty) {
      final reports = ref
          .read(myReportsProvider)
          .maybeWhen(data: (list) => list, orElse: () => const <MyReport>[]);
      for (final r in reports) {
        if (r.hasContact) {
          name = r.contactName;
          phone = r.contactPhone;
          break;
        }
      }
    }

    _nameController = TextEditingController(text: name);
    _phoneController = TextEditingController(text: phone);
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  String _makeReference(DateTime t) =>
      '#KMP-${t.year}-${1000 + Random().nextInt(9000)}';

  String? _validatePhone(String? value) {
    final text = (value ?? '').trim();
    if (text.isEmpty) return null; // optional
    final digits = text.replaceAll(RegExp(r'[\s\-()]'), '');
    if (!RegExp(r'^\+?\d{9,15}$').hasMatch(digits)) {
      return 'Enter a valid phone number, e.g. 0772 123 456';
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting) return;

    // Check the optional contact fields (only complains about a bad number)
    if (!(_formKey.currentState?.validate() ?? true)) {
      final contactContext = _contactKey.currentContext;
      if (contactContext != null) {
        Scrollable.ensureVisible(
          contactContext,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
      return;
    }

    setState(() => _submitting = true);

    try {
      ref
          .read(reportDraftProvider.notifier)
          .setContact(
            name: _nameController.text.trim(),
            phone: _phoneController.text.trim(),
          );

      final referenceId = _makeReference(_reportedAt);
      final draft = ref.read(reportDraftProvider);

      // Commit locally before starting any network request.
      final savedReport = await ref
          .read(myReportsProvider.notifier)
          .saveSubmitted(
            referenceId: referenceId,
            reportedAt: _reportedAt,
            draft: draft,
          );
      if (!mounted) return;

      ref
          .read(reportDraftProvider.notifier)
          .markSubmitted(referenceId: referenceId, reportedAt: _reportedAt);

      final container = ProviderScope.containerOf(context, listen: false);

      // Clear Photo, Location and Review from the back stack so the citizen
      // cannot go back and submit the same report twice.
      Navigator.pushNamedAndRemoveUntil(
        context,
        AppRoutes.status,
        ModalRoute.withName(AppRoutes.home),
      );
      unawaited(() async {
        try {
          await container
              .read(reportSyncServiceProvider)
              .syncReport(savedReport.id);
        } catch (_) {
          // Local save is already complete. Configuration/network failures
          // leave the durable pending report available for a later retry.
        } finally {
          container.invalidate(myReportsProvider);
        }
      }());
    } catch (_) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('We could not save your report. Please try again.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  InputDecoration _fieldDecoration({
    required String label,
    required IconData icon,
    String? hint,
  }) {
    OutlineInputBorder border(Color color, [double width = 0]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: width == 0
              ? BorderSide.none
              : BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      hintText: hint,
      counterText: '',
      prefixIcon: Icon(icon, color: AppColors.forest),
      filled: true,
      fillColor: AppColors.ivory,
      border: border(Colors.transparent),
      enabledBorder: border(Colors.transparent),
      focusedBorder: border(AppColors.forest, 1.8),
      errorBorder: border(AppColors.high, 1.5),
      focusedErrorBorder: border(AppColors.high, 1.8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final draft = ref.watch(reportDraftProvider);
    final photo = draft.photo;
    final location = draft.location;

    // Safety net: should not happen in the normal flow
    if (photo == null || location == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Report Waste')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(32),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  size: 48,
                  color: AppColors.forest,
                ),
                const SizedBox(height: 16),
                const Text(
                  'Something is missing from your report. Please go back and add the photo and location.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Go back'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return PopScope(
      canPop: !_submitting,
      child: Scaffold(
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
                      const StepProgress(current: 3, total: 3, label: 'Review'),
                      const SizedBox(height: 22),
                      const Text(
                        'Review your report',
                        style: TextStyle(
                          fontSize: 26,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Check everything looks right, then send it.',
                        style: TextStyle(
                          fontSize: 14.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                      const SizedBox(height: 20),

                      // Photo
                      FadeSlideIn(
                        index: 0,
                        child: _CardShell(
                          icon: Icons.photo_camera_rounded,
                          title: 'Photo',
                          onEdit: _submitting
                              ? null
                              : () => Navigator.popUntil(
                                  context,
                                  ModalRoute.withName(AppRoutes.capture),
                                ),
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(16),
                            child: AspectRatio(
                              aspectRatio: 16 / 10,
                              child: Image.file(
                                File(photo.path),
                                fit: BoxFit.cover,
                                cacheWidth: 1000,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Location
                      FadeSlideIn(
                        index: 1,
                        child: _CardShell(
                          icon: Icons.location_on_rounded,
                          title: 'Location',
                          onEdit: _submitting
                              ? null
                              : () => Navigator.pop(context),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              _MiniMap(point: location),
                              const SizedBox(height: 14),
                              _InfoRow(
                                icon: Icons.place_outlined,
                                label: 'Place',
                                value: draft.placeName.isEmpty
                                    ? 'Place name not available'
                                    : draft.placeName,
                                muted: draft.placeName.isEmpty,
                              ),
                              const SizedBox(height: 12),
                              _InfoRow(
                                icon: Icons.flag_outlined,
                                label: 'Landmark',
                                value: draft.landmark.isEmpty
                                    ? 'No landmark added'
                                    : draft.landmark,
                                muted: draft.landmark.isEmpty,
                              ),
                              const SizedBox(height: 12),
                              _InfoRow(
                                icon: Icons.my_location_rounded,
                                label: 'Coordinates',
                                value:
                                    '${location.latitude.toStringAsFixed(5)}, ${location.longitude.toStringAsFixed(5)}',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Details
                      FadeSlideIn(
                        index: 2,
                        child: _CardShell(
                          icon: Icons.event_note_rounded,
                          title: 'Details',
                          child: Column(
                            children: [
                              _InfoRow(
                                icon: Icons.schedule_rounded,
                                label: 'Reported',
                                value: formatReportDate(_reportedAt),
                              ),
                              const SizedBox(height: 12),
                              const _InfoRow(
                                icon: Icons.map_outlined,
                                label: 'Kampala division',
                                value: 'Worked out automatically from your pin',
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // The one question
                      FadeSlideIn(
                        index: 3,
                        child: _BlockingToggle(
                          value: draft.blocksAccess,
                          enabled: !_submitting,
                          onChanged: (v) => ref
                              .read(reportDraftProvider.notifier)
                              .setBlocksAccess(v),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Contact details (optional)
                      FadeSlideIn(
                        index: 4,
                        child: Container(
                          key: _contactKey,
                          child: _CardShell(
                            icon: Icons.contact_phone_outlined,
                            title: 'Contact details',
                            trailing: const _OptionalChip(),
                            child: Form(
                              key: _formKey,
                              autovalidateMode:
                                  AutovalidateMode.onUserInteraction,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  TextFormField(
                                    controller: _nameController,
                                    enabled: !_submitting,
                                    maxLength: 60,
                                    textCapitalization:
                                        TextCapitalization.words,
                                    textInputAction: TextInputAction.next,
                                    decoration: _fieldDecoration(
                                      label: 'Your name',
                                      icon: Icons.person_outline_rounded,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  TextFormField(
                                    controller: _phoneController,
                                    enabled: !_submitting,
                                    maxLength: 20,
                                    keyboardType: TextInputType.phone,
                                    textInputAction: TextInputAction.done,
                                    inputFormatters: [
                                      FilteringTextInputFormatter.allow(
                                        RegExp(r'[0-9+\s\-()]'),
                                      ),
                                    ],
                                    validator: _validatePhone,
                                    decoration: _fieldDecoration(
                                      label: 'Phone number',
                                      hint: '0772 123 456',
                                      icon: Icons.phone_outlined,
                                    ),
                                  ),
                                  const SizedBox(height: 12),
                                  const Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Icon(
                                        Icons.lock_outline_rounded,
                                        size: 16,
                                        color: AppColors.sage,
                                      ),
                                      SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          'Recommended. If the team cannot find the waste, they may call you. Your details are shared only with the teams handling this report.',
                                          style: TextStyle(
                                            fontSize: 12.5,
                                            height: 1.4,
                                            color: AppColors.textMuted,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // AI note
                      const FadeSlideIn(index: 5, child: _AiNote()),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ElevatedButton(
                      onPressed: _submitting ? null : _submit,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 200),
                        child: _submitting
                            ? const Row(
                                key: ValueKey('sending'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                    ),
                                  ),
                                  SizedBox(width: 12),
                                  Text('Sending…'),
                                ],
                              )
                            : const Row(
                                key: ValueKey('ready'),
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(Icons.send_rounded, size: 20),
                                  SizedBox(width: 10),
                                  Text('Submit Waste Report'),
                                ],
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'Your photo and location are shared only with the teams who handle waste reports.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CardShell extends StatelessWidget {
  final IconData icon;
  final String title;
  final VoidCallback? onEdit;
  final Widget? trailing;
  final Widget child;

  const _CardShell({
    required this.icon,
    required this.title,
    required this.child,
    this.onEdit,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppColors.mint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 19, color: AppColors.forest),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                ?trailing,
                if (onEdit != null)
                  InkWell(
                    onTap: onEdit,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.mint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.edit_rounded,
                            size: 14,
                            color: AppColors.forest,
                          ),
                          SizedBox(width: 5),
                          Text(
                            'Edit',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              color: AppColors.forest,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

class _OptionalChip extends StatelessWidget {
  const _OptionalChip();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(12),
      ),
      child: const Text(
        'Optional',
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w800,
          color: AppColors.forest,
        ),
      ),
    );
  }
}

class _MiniMap extends StatelessWidget {
  final LatLng point;
  const _MiniMap({required this.point});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        height: 150,
        child: RepaintBoundary(
          child: Stack(
            children: [
              IgnorePointer(
                child: FlutterMap(
                  options: MapOptions(
                    initialCenter: point,
                    initialZoom: 16.5,
                    interactionOptions: const InteractionOptions(
                      flags: InteractiveFlag.none,
                    ),
                  ),
                  children: [
                    TileLayer(
                      urlTemplate:
                          'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                      userAgentPackageName: 'com.smartwaste.smart_waste_app',
                    ),
                  ],
                ),
              ),
              const IgnorePointer(
                child: Center(
                  child: Padding(
                    padding: EdgeInsets.only(bottom: 40),
                    child: Icon(
                      Icons.location_on,
                      size: 40,
                      color: AppColors.forest,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool muted;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.muted = false,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: AppColors.sage),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textMuted,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                value,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  color: muted ? AppColors.textMuted : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BlockingToggle extends StatelessWidget {
  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;

  const _BlockingToggle({
    required this.value,
    required this.enabled,
    required this.onChanged,
  });

  static const _amberBg = Color(0xFFFFF1DC);
  static const _amberFg = Color(0xFFB45F06);

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 250),
      padding: const EdgeInsets.fromLTRB(16, 14, 10, 14),
      decoration: BoxDecoration(
        color: value ? _amberBg : Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: value ? _amberFg.withValues(alpha: 0.5) : Colors.transparent,
          width: 1.5,
        ),
      ),
      child: Row(
        children: [
          Icon(
            value ? Icons.warning_amber_rounded : Icons.add_road_rounded,
            color: value ? _amberFg : AppColors.forest,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Is this heap blocking a road, footway or drainage channel?',
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value
                      ? 'Marked as blocking. The team will see this.'
                      : 'Leave off if it is not blocking anything.',
                  style: TextStyle(
                    fontSize: 12.5,
                    color: value ? _amberFg : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Switch(value: value, onChanged: enabled ? onChanged : null),
        ],
      ),
    );
  }
}

class _AiNote extends StatelessWidget {
  const _AiNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.auto_awesome_rounded, color: AppColors.forest),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Our AI checks your photo for waste heaps. A collection team reviews your report and decides what to do next.',
              style: TextStyle(
                fontSize: 13.5,
                height: 1.45,
                color: AppColors.forest,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
