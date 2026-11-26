import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../../../core/date_format.dart';
import '../models/my_report.dart';
import '../providers/citizen_session_provider.dart';
import '../providers/my_reports_provider.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/ai_analysis_card.dart';
import '../widgets/status_tracker.dart';

bool _isUploading(WidgetRef ref, String? clientReportUuid) {
  try {
    return ref.read(reportSyncServiceProvider).isUploading(clientReportUuid);
  } catch (_) {
    return false;
  }
}

class MyReportsPage extends ConsumerWidget {
  const MyReportsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reports = ref.watch(myReportsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('My Reports')),
      floatingActionButton: reports.maybeWhen(
        data: (list) => list.isEmpty
            ? null
            : FloatingActionButton.extended(
                onPressed: () =>
                    Navigator.pushNamed(context, AppRoutes.capture),
                backgroundColor: AppColors.forest,
                foregroundColor: Colors.white,
                icon: const Icon(Icons.photo_camera_rounded),
                label: const Text(
                  'New report',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
        orElse: () => null,
      ),
      body: reports.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AppColors.forest),
        ),
        error: (_, _) =>
            _ErrorState(onRetry: () => ref.invalidate(myReportsProvider)),
        data: (list) => list.isEmpty
            ? const _EmptyState()
            : ListView.builder(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 100),
                itemCount: list.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: Text(
                        list.length == 1
                            ? '1 report sent · swipe left to remove'
                            : '${list.length} reports sent · swipe left to remove',
                        style: const TextStyle(
                          fontSize: 14.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                    );
                  }
                  final report = list[i - 1];
                  return FadeSlideIn(
                    index: i < 5 ? i : 0,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(20),
                        child: Dismissible(
                          key: ValueKey(report.id),
                          direction: DismissDirection.endToStart,
                          confirmDismiss: (_) async {
                            if (_isUploading(ref, report.clientReportUuid)) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'This report is uploading. Try again shortly.',
                                  ),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                              return false;
                            }
                            return confirmRemoveReport(context);
                          },
                          onDismissed: (_) async {
                            final removed = await ref
                                .read(myReportsProvider.notifier)
                                .deleteReport(
                                  report.id,
                                  isUploading: (uuid) =>
                                      _isUploading(ref, uuid),
                                );
                            if (!removed || !context.mounted) return;
                            ScaffoldMessenger.of(context)
                              ..hideCurrentSnackBar()
                              ..showSnackBar(
                                const SnackBar(
                                  content: Text('Report removed'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                          },
                          background: Container(
                            color: AppColors.high,
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.only(right: 28),
                            child: const Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.delete_outline_rounded,
                                  color: Colors.white,
                                  size: 28,
                                ),
                                SizedBox(height: 4),
                                Text(
                                  'Remove',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          child: _ReportCard(
                            report: report,
                            onTap: () => showReportDetails(context, report),
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

void showReportDetails(BuildContext context, MyReport report) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppColors.ivory,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
    ),
    builder: (_) => _ReportDetails(report: report),
  );
}

Future<bool> confirmRemoveReport(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      icon: const Icon(
        Icons.delete_outline_rounded,
        color: AppColors.high,
        size: 34,
      ),
      title: const Text(
        'Remove this report?',
        textAlign: TextAlign.center,
        style: TextStyle(fontWeight: FontWeight.w800),
      ),
      content: const Text(
        'It will be removed from My Reports on this phone. This cannot be undone.',
        textAlign: TextAlign.center,
      ),
      actionsAlignment: MainAxisAlignment.center,
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx, false),
          child: const Text('Keep it'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(ctx, true),
          style: FilledButton.styleFrom(backgroundColor: AppColors.high),
          child: const Text('Remove'),
        ),
      ],
    ),
  );
  return result ?? false;
}

class _ReportCard extends StatelessWidget {
  final MyReport report;
  final VoidCallback onTap;
  const _ReportCard({required this.report, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _Thumbnail(path: report.photoPath, size: 78),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      report.backendReferenceCode ?? report.id,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w800,
                        color: AppColors.forest,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      report.shortLocation,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      formatReportDate(report.reportedAt),
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    _StatusTag(status: report.presentationStatus),
                    const SizedBox(height: 5),
                    _SyncTag(report: report),
                  ],
                ),
              ),
              const Icon(
                Icons.chevron_right_rounded,
                color: AppColors.textMuted,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Thumbnail extends StatelessWidget {
  final String path;
  final double size;
  const _Thumbnail({required this.path, required this.size});

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: SizedBox(
        width: size,
        height: size,
        child: Image.file(
          File(path),
          fit: BoxFit.cover,
          cacheWidth: 260,
          errorBuilder: (_, _, _) => Container(
            color: AppColors.mint,
            child: const Icon(
              Icons.image_not_supported_outlined,
              color: AppColors.sage,
            ),
          ),
        ),
      ),
    );
  }
}

class _StatusTag extends StatelessWidget {
  final ReportStatus status;
  const _StatusTag({required this.status});

  @override
  Widget build(BuildContext context) {
    final color = status.color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(status.icon, size: 14, color: color),
          const SizedBox(width: 5),
          Text(
            status.label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _SyncTag extends StatelessWidget {
  const _SyncTag({required this.report});

  final MyReport report;

  @override
  Widget build(BuildContext context) {
    final label = switch (report.syncState) {
      ReportSyncState.localOnly => 'On this phone',
      ReportSyncState.pending
          when report.syncErrorCode == 'location_source_unknown' =>
        'Confirm location to upload',
      ReportSyncState.pending => 'Waiting to sync',
      ReportSyncState.synced => 'Synced',
      ReportSyncState.failed => 'Needs attention',
    };
    return Text(
      label,
      style: const TextStyle(
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: AppColors.textMuted,
      ),
    );
  }
}

class _ReportDetails extends ConsumerWidget {
  final MyReport report;
  const _ReportDetails({required this.report});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentReports = ref
        .watch(myReportsProvider)
        .maybeWhen(data: (items) => items, orElse: () => const <MyReport>[]);
    final currentReport = currentReports.where((item) => item.id == report.id);
    final activeReport = currentReport.isEmpty ? report : currentReport.first;
    final backendReportAsync = ref.watch(
      backendReportProvider(
        activeReport.syncState == ReportSyncState.synced
            ? activeReport.backendReferenceCode ?? ''
            : '',
      ),
    );
    final backendReport = backendReportAsync.value;
    final contact = [
      activeReport.contactName,
      activeReport.contactPhone,
    ].where((part) => part.isNotEmpty).join(' · ');

    return SingleChildScrollView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: AppColors.sage.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(3),
              ),
            ),
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              Expanded(
                child: Text(
                  activeReport.backendReferenceCode ?? activeReport.id,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppColors.forest,
                  ),
                ),
              ),
              _StatusTag(status: activeReport.presentationStatus),
            ],
          ),
          const SizedBox(height: 16),
          ClipRRect(
            borderRadius: BorderRadius.circular(22),
            child: AspectRatio(
              aspectRatio: 16 / 10,
              child: Image.file(
                File(activeReport.photoPath),
                fit: BoxFit.cover,
                cacheWidth: 1000,
                errorBuilder: (_, _, _) => Container(
                  color: AppColors.mint,
                  child: const Icon(
                    Icons.image_not_supported_outlined,
                    size: 40,
                    color: AppColors.sage,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              children: [
                _DetailRow(
                  icon: Icons.schedule_rounded,
                  label: 'Reported',
                  value: formatReportDate(activeReport.reportedAt),
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  icon: Icons.place_outlined,
                  label: 'Place',
                  value: activeReport.placeName.isEmpty
                      ? 'Place name not available'
                      : activeReport.placeName,
                  muted: activeReport.placeName.isEmpty,
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  icon: Icons.flag_outlined,
                  label: 'Landmark',
                  value: activeReport.landmark.isEmpty
                      ? 'No landmark added'
                      : activeReport.landmark,
                  muted: activeReport.landmark.isEmpty,
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  icon: Icons.my_location_rounded,
                  label: 'Coordinates',
                  value:
                      '${activeReport.latitude.toStringAsFixed(5)}, ${activeReport.longitude.toStringAsFixed(5)}',
                ),
                const SizedBox(height: 12),
                _DetailRow(
                  icon: Icons.add_road_rounded,
                  label: 'Blocking a road, footway or drain',
                  value: activeReport.blocksAccess ? 'Yes' : 'No',
                ),
                if (activeReport.backendReferenceCode != null) ...[
                  const SizedBox(height: 12),
                  _DetailRow(
                    icon: Icons.confirmation_number_outlined,
                    label: 'Backend reference',
                    value: activeReport.backendReferenceCode!,
                  ),
                ],
                if (activeReport.hasContact) ...[
                  const SizedBox(height: 12),
                  _DetailRow(
                    icon: Icons.contact_phone_outlined,
                    label: 'Contact',
                    value: contact,
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Progress',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 18),
                if (activeReport.status == ReportStatus.rejected)
                  const Text(
                    'The collection team rejected this report. It has not been marked as completed.',
                    style: TextStyle(color: AppColors.high, height: 1.4),
                  )
                else
                  StatusTracker(
                    collectionStatus:
                        backendReport?.collectionStatus ??
                        activeReport.backendStatus,
                    aiStatus:
                        backendReport?.aiStatus ?? activeReport.backendAiStatus,
                    priorityLevel: backendReport?.priorityLevel,
                    assignedTeamId: backendReport?.assignedTeamId,
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          AiAnalysisCard(report: activeReport),
          const SizedBox(height: 12),
          _SyncActions(report: activeReport),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              if (_isUploading(ref, activeReport.clientReportUuid)) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'This report is uploading. Try again shortly.',
                    ),
                  ),
                );
                return;
              }
              final confirmed = await confirmRemoveReport(context);
              if (!confirmed) return;
              final removed = await ref
                  .read(myReportsProvider.notifier)
                  .deleteReport(
                    activeReport.id,
                    isUploading: (uuid) => _isUploading(ref, uuid),
                  );
              if (context.mounted && removed) Navigator.pop(context);
            },
            style: OutlinedButton.styleFrom(
              foregroundColor: AppColors.high,
              side: const BorderSide(color: AppColors.high, width: 1.5),
            ),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('Remove from my reports'),
          ),
        ],
      ),
    );
  }
}

class _SyncActions extends ConsumerWidget {
  const _SyncActions({required this.report});

  final MyReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(myReportsProvider.notifier);
    if (report.syncState == ReportSyncState.pending &&
        report.syncErrorCode == 'location_source_unknown') {
      return SizedBox(
        width: double.infinity,
        child: FilledButton.tonalIcon(
          onPressed: () async {
            final source = await _chooseLocationSource(context);
            if (source == null || !context.mounted) return;
            try {
              await notifier.confirmLegacyLocationSource(report.id, source);
              await ref.read(reportSyncServiceProvider).syncReport(report.id);
              ref.invalidate(myReportsProvider);
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('The report could not be synchronized yet.'),
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.location_searching_rounded),
          label: const Text('Confirm location source to upload'),
        ),
      );
    }
    if (report.syncState == ReportSyncState.pending) {
      final message = _syncErrorMessage(report.syncErrorCode);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (message != null) Text(message),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () async {
                try {
                  await ref
                      .read(reportSyncServiceProvider)
                      .syncReport(report.id);
                  ref.invalidate(myReportsProvider);
                } catch (_) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'The report could not be synchronized yet.',
                        ),
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Icons.sync_rounded),
              label: const Text('Retry upload'),
            ),
          ),
        ],
      );
    }
    if (report.syncState == ReportSyncState.synced) {
      return Align(
        alignment: Alignment.centerRight,
        child: TextButton.icon(
          onPressed: () async {
            try {
              await ref
                  .read(reportSyncServiceProvider)
                  .refreshStatus(report.id);
              await notifier.reload();
            } catch (_) {
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Server status could not be refreshed.'),
                  ),
                );
              }
            }
          },
          icon: const Icon(Icons.refresh_rounded),
          label: const Text('Refresh server status'),
        ),
      );
    }
    if (report.syncState == ReportSyncState.failed) {
      return Text(
        _syncErrorMessage(report.syncErrorCode) ??
            'This report needs attention. It remains saved on this phone.',
        style: const TextStyle(color: AppColors.high, height: 1.4),
      );
    }
    return const Text('This report is stored on this phone only.');
  }
}

String? _syncErrorMessage(String? code) => switch (code) {
  'network_timeout' || 'network_unavailable' || 'session_network_unavailable' =>
    'The connection failed. Your report and photo remain saved for retry.',
  'server_temporarily_unavailable' || 'response_unavailable' => 'The server could not confirm receipt. A retry will use the same report key.',
  'session_rejected' || 'session_invalid' || 'secure_session_unavailable' => 'The saved citizen session could not be verified. No replacement identity was created.',
  'session_missing_after_upload_attempt' => 'The saved citizen session is unavailable. Automatic retry is paused to prevent a duplicate report.',
  'idempotency_conflict' => 'The server found different content under this report key. The saved report needs attention.',
  'report_validation_failed' => 'The server rejected the report details. The report remains saved and needs correction.',
  'photo_missing' || 'photo_unavailable' =>
    'The saved photo is unavailable. The report remains on this phone.',
  'idempotency_key_missing' =>
    'This report is missing its saved upload key and cannot be sent safely.',
  'location_source_invalid' => 'The saved location source is invalid.',
  _ => null,
};

Future<String?> _chooseLocationSource(BuildContext context) =>
    showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Confirm this report’s location'),
        content: const Text(
          'Choose how you selected the saved map pin. This confirms the report metadata before upload.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, 'gps'),
            child: const Text('Current GPS'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'last_known'),
            child: const Text('Last known GPS'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'manual_pin'),
            child: const Text('I placed the pin'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
        ],
      ),
    );

class _DetailRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final bool muted;

  const _DetailRow({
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

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 150,
              height: 150,
              decoration: const BoxDecoration(
                color: AppColors.mint,
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Container(
                  width: 100,
                  height: 100,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.recycling_rounded,
                    size: 52,
                    color: AppColors.forest,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            const Text(
              'No reports yet',
              style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            const Text(
              'When you report waste, it will appear here so you can follow its progress.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 14.5,
                height: 1.45,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 28),
            ElevatedButton.icon(
              onPressed: () => Navigator.pushNamed(context, AppRoutes.capture),
              icon: const Icon(Icons.photo_camera_rounded),
              label: const Text('Report Waste'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ErrorState extends StatelessWidget {
  final VoidCallback onRetry;
  const _ErrorState({required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.error_outline_rounded,
              size: 48,
              color: AppColors.forest,
            ),
            const SizedBox(height: 16),
            const Text(
              'We could not load your reports.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
          ],
        ),
      ),
    );
  }
}
