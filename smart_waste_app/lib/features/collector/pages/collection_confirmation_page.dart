import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/app_colors.dart';
import '../../../core/date_format.dart';
import '../models/collection_task.dart';
import '../providers/collector_providers.dart';
import '../widgets/task_priority_badge.dart';

class CollectionConfirmationPage extends ConsumerStatefulWidget {
  const CollectionConfirmationPage({super.key, required this.task});

  final CollectionTask task;

  @override
  ConsumerState<CollectionConfirmationPage> createState() =>
      _CollectionConfirmationPageState();
}

class _CollectionConfirmationPageState
    extends ConsumerState<CollectionConfirmationPage> {
  static const _confirmationText =
      'I confirm that the waste at this location has been collected';

  final _noteController = TextEditingController();
  CollectionTask? _task;
  XFile? _afterPhoto;
  bool _loading = true;
  bool _submitting = false;
  bool _confirmed = false;
  bool _success = false;
  String? _error;

  bool get _canSubmit {
    final task = _task;
    return !_loading &&
        !_submitting &&
        !_success &&
        _confirmed &&
        task != null &&
        task.reportStatus == ReportStatus.inProgress &&
        task.assignmentStatus == AssignmentStatus.inProgress &&
        !task.requiresReview;
  }

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_loadTask);
  }

  @override
  void dispose() {
    _noteController.dispose();
    super.dispose();
  }

  Future<void> _loadTask() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = ref.read(taskRepositoryProvider);
      final collector = await repository.getCurrentCollector();
      if (collector == null || collector.teamId != widget.task.assignedTeamId) {
        throw StateError('This task is unavailable to your team.');
      }
      final task = await repository.getTaskById(widget.task.id);
      if (task == null || task.assignedTeamId != collector.teamId) {
        throw StateError('This task is unavailable to your team.');
      }
      if (!mounted) return;
      setState(() {
        _task = task;
        _loading = false;
      });
      if (task.reportStatus != ReportStatus.inProgress ||
          task.assignmentStatus != AssignmentStatus.inProgress) {
        setState(() {
          _error = 'Only an in-progress task can be marked as collected.';
        });
      } else if (task.requiresReview) {
        setState(() {
          _error = 'This task requires authorised review before collection.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _task = null;
        _loading = false;
        _error =
            'This task is unavailable to your team or could not be loaded.';
      });
    }
  }

  Future<void> _choosePhoto() async {
    if (_submitting || _success) return;
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Add an after-collection photo',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                height: 52,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, ImageSource.camera),
                  icon: const Icon(Icons.photo_camera_outlined),
                  label: const Text('Take a photo'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                height: 52,
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () => Navigator.pop(context, ImageSource.gallery),
                  icon: const Icon(Icons.photo_library_outlined),
                  label: const Text('Choose from gallery'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (source == null || !mounted) return;

    try {
      final image = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85,
        maxWidth: 1920,
      );
      if (image != null && mounted) setState(() => _afterPhoto = image);
    } on PlatformException catch (exception) {
      if (!mounted) return;
      final denied = exception.code.contains('denied');
      _showMessage(
        denied
            ? 'Camera or photo access is turned off. Allow access in your phone settings, or choose a photo from the other source.'
            : 'Could not open the camera or gallery. Please try again.',
      );
    } catch (_) {
      if (mounted) {
        _showMessage('Could not select that photo. Please try again.');
      }
    }
  }

  Future<void> _submit() async {
    if (!_canSubmit) return;
    final task = _task!;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final note = _noteController.text.trim();
      final updated = await ref
          .read(taskRepositoryProvider)
          .confirmCollection(
            task.id,
            afterPhotoPath: _afterPhoto?.path,
            note: note.isEmpty ? null : note,
          );
      if (updated.assignedTeamId != task.assignedTeamId ||
          updated.reportStatus != ReportStatus.collected ||
          updated.assignmentStatus != AssignmentStatus.collected) {
        throw StateError('The collection update could not be verified.');
      }
      if (!mounted) return;
      ref.invalidate(myAssignedTasksProvider);
      ref.invalidate(mapTasksProvider);
      ref.invalidate(collectionHistoryProvider);
      setState(() {
        _task = updated;
        _submitting = false;
        _success = true;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'Could not mark this task as collected. It may have already changed; reload the task and try again.';
      });
    }
  }

  void _returnToTask() {
    final task = _task;
    if (_success && task != null) {
      Navigator.of(context).pop<CollectionTask>(task);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_submitting,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop && _submitting) {
          _showMessage('Please wait while the collection is being saved.');
        }
      },
      child: Scaffold(
        appBar: AppBar(title: const Text('Collection Confirmation')),
        body: _loading
            ? const Center(
                child: CircularProgressIndicator(color: AppColors.forest),
              )
            : _success
            ? _buildSuccess()
            : _buildForm(),
        bottomNavigationBar: !_loading && !_success ? _buildSubmitBar() : null,
      ),
    );
  }

  Widget _buildForm() {
    final task = _task;
    if (task == null) {
      return _LoadFailure(
        message: _error ?? 'Task unavailable.',
        onRetry: _loadTask,
      );
    }
    final eligible =
        task.reportStatus == ReportStatus.inProgress &&
        task.assignmentStatus == AssignmentStatus.inProgress &&
        !task.requiresReview;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 24),
      children: [
        _TaskSummary(task: task),
        const SizedBox(height: 14),
        const _InstructionCard(),
        if (_error != null) ...[
          const SizedBox(height: 12),
          _InlineError(message: _error!),
        ],
        const SizedBox(height: 14),
        _PhotoSection(
          photo: _afterPhoto,
          enabled: eligible && !_submitting,
          onChoose: _choosePhoto,
          onRemove: () => setState(() => _afterPhoto = null),
        ),
        const SizedBox(height: 14),
        _NoteSection(
          controller: _noteController,
          enabled: eligible && !_submitting,
        ),
        const SizedBox(height: 14),
        Card(
          color: Colors.white,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: AppColors.sage.withValues(alpha: .65)),
          ),
          child: CheckboxListTile(
            value: _confirmed,
            onChanged: eligible && !_submitting
                ? (value) => setState(() => _confirmed = value ?? false)
                : null,
            controlAffinity: ListTileControlAffinity.leading,
            activeColor: AppColors.forest,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 7,
            ),
            title: const Text(
              _confirmationText,
              style: TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
                height: 1.4,
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSubmitBar() => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 14),
      child: SizedBox(
        height: 54,
        width: double.infinity,
        child: ElevatedButton.icon(
          onPressed: _canSubmit ? _submit : null,
          icon: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    color: Colors.white,
                    strokeWidth: 2,
                  ),
                )
              : const Icon(Icons.task_alt_rounded),
          label: Text(
            _submitting ? 'Saving collection…' : 'Confirm collection',
          ),
        ),
      ),
    ),
  );

  Widget _buildSuccess() {
    final task = _task!;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 86,
              height: 86,
              decoration: const BoxDecoration(
                color: AppColors.mint,
                shape: BoxShape.circle,
              ),
              child: const Icon(
                Icons.check_circle_rounded,
                size: 54,
                color: AppColors.forest,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Collection confirmed',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                color: AppColors.forest,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '${task.referenceCode} has been marked as collected.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontSize: 16,
                height: 1.45,
              ),
            ),
            if (task.collectedAt != null) ...[
              const SizedBox(height: 10),
              Text(
                'Collection time: ${formatReportDate(task.collectedAt!)}',
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textMuted),
              ),
            ],
            const SizedBox(height: 24),
            SizedBox(
              height: 52,
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _returnToTask,
                icon: const Icon(Icons.arrow_back_rounded),
                label: const Text('Return to Task Details'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TaskSummary extends StatelessWidget {
  const _TaskSummary({required this.task});

  final CollectionTask task;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(17),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Icon(Icons.assignment_outlined, color: AppColors.forest),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                task.referenceCode,
                style: const TextStyle(
                  color: AppColors.forest,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            TaskPriorityBadge(level: task.priorityLevel),
          ],
        ),
        const SizedBox(height: 13),
        Text(
          task.placeName.trim().isEmpty
              ? 'Waste location unavailable'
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
        const SizedBox(height: 12),
        Row(
          children: [
            const Icon(
              Icons.pending_actions_rounded,
              color: AppColors.medium,
              size: 18,
            ),
            const SizedBox(width: 7),
            const Text(
              'Current status: ',
              style: TextStyle(color: AppColors.textMuted),
            ),
            Text(
              _statusLabel(task.reportStatus),
              style: const TextStyle(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

class _InstructionCard extends StatelessWidget {
  const _InstructionCard();

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.mint,
      borderRadius: BorderRadius.circular(18),
      border: Border.all(color: AppColors.sage),
    ),
    child: const Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.info_outline_rounded, color: AppColors.forest),
        SizedBox(width: 10),
        Expanded(
          child: Text(
            'Confirm only after the waste at this location has been collected. An after-photo and a note are optional.',
            style: TextStyle(color: AppColors.forest, height: 1.45),
          ),
        ),
      ],
    ),
  );
}

class _PhotoSection extends StatelessWidget {
  const _PhotoSection({
    required this.photo,
    required this.enabled,
    required this.onChoose,
    required this.onRemove,
  });

  final XFile? photo;
  final bool enabled;
  final VoidCallback onChoose;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'After-collection photo (optional)',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 5),
        const Text(
          'If selected, this photo is uploaded with the collection confirmation.',
          style: TextStyle(
            color: AppColors.textMuted,
            fontSize: 12,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 12),
        if (photo == null)
          SizedBox(
            height: 50,
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: enabled ? onChoose : null,
              icon: const Icon(Icons.add_a_photo_outlined),
              label: const Text('Add photo'),
            ),
          )
        else ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.file(
              File(photo!.path),
              height: 190,
              width: double.infinity,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => Container(
                height: 150,
                color: AppColors.ivory,
                alignment: Alignment.center,
                child: const Text('Photo preview is unavailable.'),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: enabled ? onChoose : null,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Replace photo'),
              ),
              TextButton.icon(
                onPressed: enabled ? onRemove : null,
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove'),
              ),
            ],
          ),
        ],
      ],
    ),
  );
}

class _NoteSection extends StatelessWidget {
  const _NoteSection({required this.controller, required this.enabled});

  final TextEditingController controller;
  final bool enabled;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: _cardDecoration(),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Collection note (optional)',
          style: TextStyle(
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w800,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: controller,
          enabled: enabled,
          maxLength: 200,
          maxLines: 3,
          minLines: 2,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'Add a note if needed',
            alignLabelWithHint: true,
            counterText: '',
          ),
        ),
        Align(
          alignment: Alignment.centerRight,
          child: ValueListenableBuilder<TextEditingValue>(
            valueListenable: controller,
            builder: (context, value, child) => Text(
              '${value.text.characters.length}/200',
              semanticsLabel:
                  '${value.text.characters.length} of 200 characters',
              style: const TextStyle(color: AppColors.textMuted, fontSize: 12),
            ),
          ),
        ),
      ],
    ),
  );
}

class _InlineError extends StatelessWidget {
  const _InlineError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(13),
    decoration: BoxDecoration(
      color: const Color(0xFFFFEEEE),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Text(
      message,
      style: const TextStyle(color: Color(0xFF9B1C1C), height: 1.4),
    ),
  );
}

class _LoadFailure extends StatelessWidget {
  const _LoadFailure({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.assignment_late_outlined,
            size: 44,
            color: AppColors.textMuted,
          ),
          const SizedBox(height: 12),
          Text(message, textAlign: TextAlign.center),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('Reload task'),
          ),
        ],
      ),
    ),
  );
}

String _statusLabel(ReportStatus status) => switch (status) {
  ReportStatus.reported => 'Reported',
  ReportStatus.verified => 'Verified',
  ReportStatus.assigned => 'Assigned',
  ReportStatus.inProgress => 'In progress',
  ReportStatus.collected => 'Collected',
  ReportStatus.resolved => 'Resolved',
  ReportStatus.rejected => 'Rejected',
};

BoxDecoration _cardDecoration() => BoxDecoration(
  color: Colors.white,
  borderRadius: BorderRadius.circular(19),
  border: Border.all(color: const Color(0xFFE5EAE6)),
  boxShadow: [
    BoxShadow(
      color: AppColors.forest.withValues(alpha: .05),
      blurRadius: 14,
      offset: const Offset(0, 4),
    ),
  ],
);
