import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';

enum _StepState { done, active, upcoming, attention }

class StatusTracker extends StatelessWidget {
  const StatusTracker({
    super.key,
    required this.collectionStatus,
    required this.aiStatus,
    required this.priorityLevel,
    required this.assignedTeamId,
  });

  final String? collectionStatus;
  final String? aiStatus;
  final String? priorityLevel;
  final String? assignedTeamId;

  bool get _teamAssigned =>
      assignedTeamId != null ||
      const {
        'assigned',
        'in_progress',
        'collected',
        'resolved',
      }.contains(collectionStatus);

  _StepState _state(int step) {
    if (step == 0) return _StepState.done;
    if (step == 1) {
      return switch (aiStatus) {
        'succeeded' => _StepState.done,
        'needs_review' || 'failed' || 'unavailable' => _StepState.attention,
        _ when _teamAssigned => _StepState.done,
        _ => _StepState.active,
      };
    }
    if (step == 2) {
      if (priorityLevel != null) return _StepState.done;
      if (aiStatus == 'needs_review') return _StepState.upcoming;
      if (aiStatus == 'succeeded' || collectionStatus == 'verified') {
        return _StepState.attention;
      }
      return _StepState.upcoming;
    }
    if (_teamAssigned) return _StepState.done;
    if (aiStatus == 'succeeded' && priorityLevel != null) {
      return _StepState.active;
    }
    return _StepState.upcoming;
  }

  (String, String) _content(int step) {
    switch (step) {
      case 0:
        return ('Submitted', 'Your report was received by CleanKampala.');
      case 1:
        return switch (aiStatus) {
          'succeeded' => (
            'AI analysis complete',
            'AI analysis does not mean the report has been human-verified.',
          ),
          'needs_review' => (
            'Human review required',
            'A person must review this report before it proceeds.',
          ),
          'failed' || 'unavailable' => (
            'AI analysis unavailable',
            'The report remains submitted for review.',
          ),
          'processing' => ('AI verification', 'The photo is being analyzed.'),
          _ => ('AI verification', 'Waiting for photo analysis.'),
        };
      case 2:
        if (priorityLevel != null) {
          return ('Priority assigned', 'Backend priority: $priorityLevel.');
        }
        if (aiStatus == 'needs_review') {
          return (
            'Priority pending',
            'Priority can be set after human review.',
          );
        }
        if (aiStatus == 'succeeded' || collectionStatus == 'verified') {
          return ('Priority unavailable', 'No priority value was returned.');
        }
        return ('Priority', 'Priority is waiting for review.');
      default:
        return _teamAssigned
            ? ('Team assigned', 'A collection team is assigned to this report.')
            : ('Team assignment', 'Waiting for a collection team assignment.');
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var step = 0; step < 4; step++)
        _TrackerRow(
          index: step,
          title: _content(step).$1,
          subtitle: _content(step).$2,
          state: _state(step),
          isLast: step == 3,
        ),
    ],
  );
}

class _TrackerRow extends StatelessWidget {
  const _TrackerRow({
    required this.index,
    required this.title,
    required this.subtitle,
    required this.state,
    required this.isLast,
  });

  final int index;
  final String title;
  final String subtitle;
  final _StepState state;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final done = state == _StepState.done;
    final upcoming = state == _StepState.upcoming;
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 32,
            child: Column(
              children: [
                _node(),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: done
                          ? AppColors.forest
                          : AppColors.sage.withValues(alpha: .4),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: upcoming
                                ? AppColors.textMuted
                                : AppColors.textPrimary,
                          ),
                        ),
                      ),
                      _StateChip(state: state),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: AppColors.textMuted,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _node() {
    switch (state) {
      case _StepState.done:
        return Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: AppColors.forest,
            shape: BoxShape.circle,
          ),
          child: const Icon(Icons.check_rounded, size: 19, color: Colors.white),
        );
      case _StepState.active:
        return const _PulseDot();
      case _StepState.attention:
        return Container(
          width: 32,
          height: 32,
          decoration: const BoxDecoration(
            color: Color(0xFFFFF3D6),
            shape: BoxShape.circle,
          ),
          child: const Icon(
            Icons.priority_high_rounded,
            size: 20,
            color: Color(0xFF9A6700),
          ),
        );
      case _StepState.upcoming:
        return Container(
          width: 32,
          height: 32,
          alignment: Alignment.center,
          decoration: const BoxDecoration(
            color: AppColors.mint,
            shape: BoxShape.circle,
          ),
          child: Text(
            '${index + 1}',
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: AppColors.textMuted,
            ),
          ),
        );
    }
  }
}

class _StateChip extends StatelessWidget {
  const _StateChip({required this.state});
  final _StepState state;

  @override
  Widget build(BuildContext context) {
    final (label, background, foreground) = switch (state) {
      _StepState.done => ('Done', AppColors.mint, AppColors.forest),
      _StepState.active => ('In progress', AppColors.forest, Colors.white),
      _StepState.upcoming => (
        'Waiting',
        const Color(0xFFF1F3F5),
        AppColors.textMuted,
      ),
      _StepState.attention => (
        'Review needed',
        const Color(0xFFFFF3D6),
        const Color(0xFF805600),
      ),
    };
    return Container(
      margin: const EdgeInsets.only(left: 8),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          color: foreground,
        ),
      ),
    );
  }
}

class _PulseDot extends StatefulWidget {
  const _PulseDot();

  @override
  State<_PulseDot> createState() => _PulseDotState();
}

class _PulseDotState extends State<_PulseDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (_, _) => Container(
      width: 32,
      height: 32,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: Colors.white,
        shape: BoxShape.circle,
        border: Border.all(color: AppColors.forest, width: 2.5),
      ),
      child: Container(
        width: 8 + 8 * _controller.value,
        height: 8 + 8 * _controller.value,
        decoration: const BoxDecoration(
          color: AppColors.forest,
          shape: BoxShape.circle,
        ),
      ),
    ),
  );
}
