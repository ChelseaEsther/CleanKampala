import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../models/my_report.dart';
import '../providers/my_reports_provider.dart';
import '../providers/citizen_session_provider.dart';
import '../providers/report_draft_provider.dart';
import '../providers/shell_tab_provider.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/ai_analysis_card.dart';
import '../widgets/status_tracker.dart';

class ReportStatusPage extends ConsumerWidget {
  const ReportStatusPage({super.key});

  void _goHome(BuildContext context, WidgetRef ref, {int tab = 0}) {
    ref.read(reportDraftProvider.notifier).reset();
    ref.read(shellTabProvider.notifier).select(tab); // 0 Home, 1 Reports, 2 Map
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.home,
      (route) => false,
    );
  }

  Future<void> _copy(BuildContext context, String reference) async {
    await Clipboard.setData(ClipboardData(text: reference));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Reference number copied'),
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final localReference = ref.watch(reportDraftProvider).referenceId;
    final reports = ref
        .watch(myReportsProvider)
        .maybeWhen(data: (items) => items, orElse: () => const <MyReport>[]);
    MyReport? submittedReport;
    for (final item in reports) {
      if (item.id == localReference) submittedReport = item;
    }
    final reference =
        submittedReport?.backendReferenceCode ?? localReference ?? '—';
    final isSynced = submittedReport?.syncState == ReportSyncState.synced;
    final isRejected = submittedReport?.status == ReportStatus.rejected;
    final backendReportAsync = ref.watch(
      backendReportProvider(isSynced ? reference : ''),
    );
    final backendReport = backendReportAsync.value;

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome(context, ref);
      },
      child: Scaffold(
        body: SafeArea(
          child: Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                  child: Column(
                    children: [
                      const _SuccessBadge(),
                      const SizedBox(height: 8),
                      FadeSlideIn(
                        index: 1,
                        child: Column(
                          children: [
                            Text(
                              isSynced
                                  ? 'Report submitted!'
                                  : 'Report saved on this phone',
                              style: const TextStyle(
                                fontSize: 28,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              isRejected
                                  ? 'The collection team rejected this report. It has not been marked as completed.'
                                  : (isSynced
                                        ? 'Thank you for helping keep Kampala clean.'
                                        : 'Your report and photo are saved. We will upload it when a connection is available.'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                fontSize: 15,
                                color: AppColors.textMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 24),

                      // Reference number
                      FadeSlideIn(
                        index: 2,
                        child: Container(
                          width: double.infinity,
                          padding: const EdgeInsets.fromLTRB(20, 16, 12, 16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Your reference number',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      reference,
                                      style: const TextStyle(
                                        fontSize: 24,
                                        fontWeight: FontWeight.w800,
                                        letterSpacing: 0.8,
                                        color: AppColors.forest,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton.filledTonal(
                                onPressed: () => _copy(context, reference),
                                tooltip: 'Copy reference number',
                                style: IconButton.styleFrom(
                                  backgroundColor: AppColors.mint,
                                  foregroundColor: AppColors.forest,
                                ),
                                icon: const Icon(Icons.copy_rounded),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Lifecycle tracker
                      FadeSlideIn(
                        index: 3,
                        child: Card(
                          child: Padding(
                            padding: const EdgeInsets.all(20),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isRejected
                                      ? 'Report status'
                                      : 'What happens next',
                                  style: const TextStyle(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                if (isRejected)
                                  const Text(
                                    'Rejected',
                                    style: TextStyle(
                                      color: AppColors.high,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  )
                                else if (!isSynced)
                                  const Text(
                                    'Waiting to upload from this phone.',
                                  )
                                else ...[
                                  if (submittedReport?.backendAiStatus ==
                                      'queued')
                                    const Text(
                                      'AI analysis is queued; no result is available yet.',
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                      ),
                                    )
                                  else if (submittedReport?.backendAiStatus ==
                                      'processing')
                                    const Text(
                                      'AI analysis is in progress.',
                                      style: TextStyle(
                                        color: AppColors.textMuted,
                                      ),
                                    ),
                                  const SizedBox(height: 12),
                                  StatusTracker(
                                    collectionStatus:
                                        backendReport?.collectionStatus ??
                                        submittedReport?.backendStatus,
                                    aiStatus:
                                        backendReport?.aiStatus ??
                                        submittedReport?.backendAiStatus,
                                    priorityLevel: backendReport?.priorityLevel,
                                    assignedTeamId:
                                        backendReport?.assignedTeamId,
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 16),

                      if (submittedReport != null) ...[
                        AiAnalysisCard(report: submittedReport),
                        const SizedBox(height: 16),
                      ],

                      // Reassurance
                      FadeSlideIn(
                        index: 4,
                        child: _WaitNote(isSynced: isSynced),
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
                    ElevatedButton.icon(
                      onPressed: () => _goHome(context, ref, tab: 2),
                      icon: const Icon(Icons.map_rounded),
                      label: const Text('Track on Live Map'),
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton(
                      onPressed: () => _goHome(context, ref),
                      child: const Text('Return to Home'),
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

class _SuccessBadge extends StatelessWidget {
  const _SuccessBadge();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 180,
      height: 180,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Expanding ring that fades away
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 1200),
            curve: Curves.easeOut,
            builder: (_, v, _) => Opacity(
              opacity: (1 - v) * 0.6,
              child: Container(
                width: 112 + 64 * v,
                height: 112 + 64 * v,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.sage, width: 3),
                ),
              ),
            ),
          ),
          // Check badge that pops in
          TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: const Duration(milliseconds: 900),
            curve: Curves.elasticOut,
            builder: (_, v, child) => Transform.scale(scale: v, child: child),
            child: Container(
              width: 112,
              height: 112,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.forest, Color(0xFF2F7D5C)],
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.forest.withValues(alpha: 0.3),
                    blurRadius: 24,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: const Icon(
                Icons.check_rounded,
                size: 64,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _WaitNote extends StatelessWidget {
  const _WaitNote({required this.isSynced});

  final bool isSynced;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.notifications_active_outlined,
            color: AppColors.forest,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              isSynced
                  ? 'Your report is on the server. Check My Reports to refresh its collection status. AI analysis may still be queued.'
                  : 'Your report remains saved on this phone. Check My Reports to retry its upload when your connection is available.',
              style: const TextStyle(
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
