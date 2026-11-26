import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../models/backend_report.dart';
import '../models/my_report.dart';
import '../providers/citizen_session_provider.dart';
import '../providers/my_reports_provider.dart';
import 'report_priority_panel.dart';

class AiAnalysisCard extends ConsumerStatefulWidget {
  const AiAnalysisCard({super.key, required this.report});

  final MyReport report;

  @override
  ConsumerState<AiAnalysisCard> createState() => _AiAnalysisCardState();
}

class _AiAnalysisCardState extends ConsumerState<AiAnalysisCard> {
  BackendAIAnalysis? _analysis;
  bool _loading = false;
  bool _showAnnotated = false;
  String? _loadError;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    _loadAnalysis();
  }

  @override
  void didUpdateWidget(covariant AiAnalysisCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.report.backendReferenceCode !=
            widget.report.backendReferenceCode ||
        oldWidget.report.syncState != widget.report.syncState) {
      _loadAnalysis();
    }
  }

  @override
  void dispose() {
    _pollTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadAnalysis() async {
    final reference = widget.report.backendReferenceCode;
    if (widget.report.syncState != ReportSyncState.synced ||
        reference == null) {
      _pollTimer?.cancel();
      return;
    }
    if (_loading) return;
    setState(() {
      _loading = true;
      _loadError = null;
    });
    try {
      final syncService = ref.read(reportSyncServiceProvider);
      final analyses = await syncService.getAiAnalysis(reference);
      if (!mounted) return;
      final latest = analyses.isEmpty ? null : analyses.last;
      setState(() {
        _analysis = latest;
        _loading = false;
      });
      if (latest != null && latest.status != widget.report.backendAiStatus) {
        try {
          await syncService.saveBackendAiStatus(
            widget.report.id,
            latest.status,
          );
          if (mounted) ref.invalidate(myReportsProvider);
        } catch (_) {
          // Showing the live analysis does not depend on the local status cache.
        }
      }
      _updatePolling();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadError = 'AI results could not be reached. Check your connection and try again.';
      });
      _startPolling();
    }
  }

  void _updatePolling() {
    if (_analysis?.isPending ?? true) {
      _startPolling();
    } else {
      _pollTimer?.cancel();
      _pollTimer = null;
    }
  }

  void _startPolling() {
    _pollTimer ??= Timer.periodic(
      const Duration(seconds: 5),
      (_) => _loadAnalysis(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final reference = widget.report.backendReferenceCode;
    final backendReportAsync = ref.watch(
      backendReportProvider(reference ?? ''),
    );
    final backendReport = backendReportAsync.value;
    final analysis = _analysis;
    final status =
        analysis?.status ?? widget.report.backendAiStatus ?? 'queued';
    final statusText = status == 'needs_review'
        ? (analysis?.detectionCount == 0
              ? 'No waste heap detected'
              : 'Manual review recommended')
        : switch (status) {
            'queued' => 'Waiting for AI analysis',
            'processing' => 'AI is checking your photo',
            'succeeded' => 'Analysis complete',
            'failed' || 'unavailable' => 'AI analysis is unavailable',
            _ => 'AI analysis status unavailable',
          };
    final statusColor = switch (status) {
      'succeeded' => AppColors.forest,
      'needs_review' || 'failed' || 'unavailable' => AppColors.high,
      _ => AppColors.textMuted,
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Row(
              children: [
                Icon(Icons.auto_awesome_rounded, color: AppColors.forest),
                SizedBox(width: 9),
                Text(
                  'Photo analysis',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    statusText,
                    style: TextStyle(
                      color: statusColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (_loading)
                  const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                if (!_loading &&
                    (_loadError != null ||
                        backendReportAsync.hasError ||
                        status == 'failed' ||
                        status == 'unavailable'))
                  IconButton(
                    onPressed: () {
                      _loadAnalysis();
                      if (reference != null) {
                        ref.invalidate(backendReportProvider(reference));
                      }
                    },
                    tooltip: 'Retry loading report details',
                    icon: const Icon(Icons.refresh_rounded),
                  ),
              ],
            ),
            if (widget.report.syncState != ReportSyncState.synced)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'AI analysis will begin after this report uploads.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else if (_loadError != null)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                  _loadError!,
                  style: const TextStyle(color: AppColors.textMuted),
                ),
              )
            else if (analysis == null && !_loading)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'The analysis result is not available yet. Your report remains submitted.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else if (analysis != null && analysis.isPending)
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'Your report is safe while the photo is being checked.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else if (analysis != null &&
                (status == 'failed' || status == 'unavailable'))
              const Padding(
                padding: EdgeInsets.only(top: 8),
                child: Text(
                  'The report was saved, but its photo could not be analyzed. It has not been rejected.',
                  style: TextStyle(color: AppColors.textMuted),
                ),
              )
            else if (analysis != null) ...[
              const SizedBox(height: 8),
              if (status == 'succeeded')
                const Text(
                  'AI analysis is complete. This does not mean the report has been human-verified or assigned to a collection team.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.4),
                ),
              if (status == 'needs_review')
                const Text(
                  'Human review is required before this report can proceed. AI review status is separate from the collection status.',
                  style: TextStyle(color: AppColors.textMuted, height: 1.4),
                ),
              if (status == 'needs_review' && analysis.detectionCount > 0)
                const Text(
                  'Some detections have confidence below 50%, so a person will review the photo. Your report remains submitted and has not been rejected.',
                )
              else if (analysis.detectionCount == 0)
                const Text(
                  'No waste heap was detected in this photo. Your report is still submitted for review.',
                ),
              if (analysis.detectionCount > 0) ...[
                Text(
                  '${analysis.detectionCount} waste ${analysis.detectionCount == 1 ? 'heap' : 'heaps'} detected',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 6),
                for (final detection in analysis.detections)
                  _DetectionLine(detection: detection),
                if (analysis.coveragePercentage != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'Estimated photo coverage: ${analysis.coveragePercentage!.toStringAsFixed(1)}%',
                  ),
                  const SizedBox(height: 3),
                  const Text(
                    'This is an estimate from image boxes, not physical size or waste volume.',
                    style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                  ),
                ],
                if (analysis.processingMs != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      'Analysis time: ${(analysis.processingMs! / 1000).toStringAsFixed(1)} sec',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
              ],
              const SizedBox(height: 14),
              SegmentedButton<bool>(
                segments: [
                  const ButtonSegment(value: false, label: Text('Original')),
                  ButtonSegment(
                    value: true,
                    label: Text('Detection boxes'),
                    enabled: analysis.annotatedPhotoAvailable,
                  ),
                ],
                selected: {_showAnnotated && analysis.annotatedPhotoAvailable},
                onSelectionChanged: (selection) =>
                    setState(() => _showAnnotated = selection.first),
              ),
              const SizedBox(height: 10),
              _ReportPhoto(
                report: widget.report,
                referenceCode: reference,
                annotated: _showAnnotated && analysis.annotatedPhotoAvailable,
              ),
            ],
            if (widget.report.syncState == ReportSyncState.synced &&
                !(_analysis?.isPending ?? true)) ...[
              const SizedBox(height: 14),
              ReportPriorityPanel(
                report: backendReport,
                aiStatus: backendReport?.aiStatus ?? status,
                loading: backendReportAsync.isLoading,
                loadError: backendReportAsync.hasError,
                onRetry: reference == null
                    ? null
                    : () => ref.invalidate(backendReportProvider(reference)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _DetectionLine extends StatelessWidget {
  const _DetectionLine({required this.detection});

  final Map<String, dynamic> detection;

  @override
  Widget build(BuildContext context) {
    final className = detection['class_name'] == 'waste_heap'
        ? 'Waste heap'
        : (detection['class_name'] as String? ?? 'Detected object');
    final confidence = detection['confidence'];
    final confidenceLabel = confidence is num
        ? '${(confidence * 100).toStringAsFixed(1)}% confidence'
        : 'Confidence unavailable';
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          const Icon(
            Icons.check_circle_outline_rounded,
            size: 18,
            color: AppColors.forest,
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(className)),
          Text(
            confidenceLabel,
            style: const TextStyle(fontSize: 12, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }
}

class _ReportPhoto extends ConsumerStatefulWidget {
  const _ReportPhoto({
    required this.report,
    required this.referenceCode,
    required this.annotated,
  });

  final MyReport report;
  final String? referenceCode;
  final bool annotated;

  @override
  ConsumerState<_ReportPhoto> createState() => _ReportPhotoState();
}

class _ReportPhotoState extends ConsumerState<_ReportPhoto> {
  Future<Uint8List>? _photoFuture;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _ReportPhoto oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.referenceCode != widget.referenceCode ||
        oldWidget.annotated != widget.annotated) {
      _load();
    }
  }

  void _load() {
    final reference = widget.referenceCode;
    _photoFuture = widget.annotated && reference != null
        ? ref
              .read(reportSyncServiceProvider)
              .getReportPhoto(reference, annotated: true)
        : null;
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.annotated) {
      final file = File(widget.report.photoPath);
      return ClipRRect(
        borderRadius: BorderRadius.circular(14),
        child: Image.file(
          file,
          height: 220,
          width: double.infinity,
          fit: BoxFit.cover,
          errorBuilder: (_, _, _) => const _PhotoError(
            message: 'The original photo is not available on this phone.',
          ),
        ),
      );
    }
    if (widget.referenceCode == null || _photoFuture == null) {
      return const _PhotoError(
        message: 'The annotated photo is not available yet.',
      );
    }
    return FutureBuilder<Uint8List>(
      future: _photoFuture,
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return const _PhotoError(
            message:
                'Could not load the annotated photo. Check your connection.',
          );
        }
        if (!snapshot.hasData) {
          return const SizedBox(
            height: 220,
            child: Center(child: CircularProgressIndicator()),
          );
        }
        return ClipRRect(
          borderRadius: BorderRadius.circular(14),
          child: Image.memory(
            snapshot.data!,
            height: 220,
            width: double.infinity,
            fit: BoxFit.contain,
            errorBuilder: (_, _, _) => const _PhotoError(
              message: 'The annotated photo could not be displayed.',
            ),
          ),
        );
      },
    );
  }
}

class _PhotoError extends StatelessWidget {
  const _PhotoError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    height: 100,
    width: double.infinity,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: AppColors.mint,
      borderRadius: BorderRadius.circular(14),
    ),
    padding: const EdgeInsets.all(12),
    child: Text(
      message,
      textAlign: TextAlign.center,
      style: const TextStyle(color: AppColors.textMuted),
    ),
  );
}
