import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../core/app_colors.dart';
import '../../../core/app_routes.dart';
import '../../../shared/widgets/step_progress.dart';
import '../providers/report_draft_provider.dart';

class CapturePhotoPage extends ConsumerWidget {
  const CapturePhotoPage({super.key});

  Future<void> _pick(
      BuildContext context, WidgetRef ref, ImageSource source) async {
    try {
      final file = await ImagePicker().pickImage(
        source: source,
        imageQuality: 85, // lighter files = faster uploads on mobile data
        maxWidth: 1920,
      );
      if (file != null) {
        ref.read(reportDraftProvider.notifier).setPhoto(file);
      }
    } on PlatformException catch (e) {
      if (!context.mounted) return;
      final denied =
          e.code == 'camera_access_denied' || e.code == 'photo_access_denied';
      _showMessage(
        context,
        denied
            ? 'Camera or photo access is turned off. Allow it in your phone Settings, or choose a photo from your gallery instead.'
            : 'Something went wrong opening the camera. Please try again.',
      );
    } catch (_) {
      if (!context.mounted) return;
      _showMessage(context, 'Could not get the photo. Please try again.');
    }
  }

  void _showMessage(BuildContext context, String text) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(text),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 5),
      ));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final photo = ref.watch(reportDraftProvider).photo;

    return Scaffold(
      appBar: AppBar(title: const Text('Report Waste')),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const StepProgress(current: 1, total: 3, label: 'Photo'),
                    const SizedBox(height: 22),
                    const Text(
                      'Capture the waste',
                      style:
                      TextStyle(fontSize: 26, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'A clear photo helps the collection team find and verify it.',
                      style: TextStyle(fontSize: 14.5, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 20),
                    AnimatedSwitcher(
                      duration: const Duration(milliseconds: 350),
                      child: photo == null
                          ? _EmptyState(
                        key: const ValueKey('empty'),
                        onCamera: () =>
                            _pick(context, ref, ImageSource.camera),
                        onGallery: () =>
                            _pick(context, ref, ImageSource.gallery),
                      )
                          : _PhotoPreview(
                        key: ValueKey(photo.path),
                        path: photo.path,
                        onRetake: () =>
                            _pick(context, ref, ImageSource.camera),
                        onRemove: () => ref
                            .read(reportDraftProvider.notifier)
                            .removePhoto(),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const _GuidanceBanner(),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (photo == null)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 10),
                      child: Text(
                        'Add a photo to continue. It lets us verify the waste.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            fontSize: 13, color: AppColors.textMuted),
                      ),
                    ),
                  ElevatedButton(
                    onPressed: photo == null
                        ? null
                        : () =>
                        Navigator.pushNamed(context, AppRoutes.location),
                    child: const Text('Proceed to Location'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final VoidCallback onCamera;
  final VoidCallback onGallery;
  const _EmptyState(
      {super.key, required this.onCamera, required this.onGallery});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.mint.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.sage, width: 1.5),
      ),
      child: Column(
        children: [
          Container(
            width: 84,
            height: 84,
            decoration: const BoxDecoration(
                color: Colors.white, shape: BoxShape.circle),
            child: const Icon(Icons.photo_camera_rounded,
                size: 40, color: AppColors.forest),
          ),
          const SizedBox(height: 16),
          const Text('Add a photo of the waste',
              style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: onCamera,
            icon: const Icon(Icons.photo_camera_rounded),
            label: const Text('Take Photo'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: onGallery,
            icon: const Icon(Icons.photo_library_rounded),
            label: const Text('Choose from Gallery'),
          ),
        ],
      ),
    );
  }
}

class _PhotoPreview extends StatelessWidget {
  final String path;
  final VoidCallback onRetake;
  final VoidCallback onRemove;
  const _PhotoPreview({
    super.key,
    required this.path,
    required this.onRetake,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: AspectRatio(
            aspectRatio: 4 / 3,
            child: Stack(
              fit: StackFit.expand,
              children: [
                Image.file(File(path), fit: BoxFit.cover, cacheWidth: 1200),
                Positioned(
                  left: 12,
                  top: 12,
                  child: Container(
                    padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: AppColors.forest,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.check_circle_rounded,
                            size: 16, color: Colors.white),
                        SizedBox(width: 6),
                        Text('Photo ready',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700)),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onRetake,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retake'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: onRemove,
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.high,
                  side: const BorderSide(color: AppColors.high, width: 1.5),
                ),
                icon: const Icon(Icons.delete_outline_rounded),
                label: const Text('Remove'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _GuidanceBanner extends StatelessWidget {
  const _GuidanceBanner();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.lightbulb_outline_rounded, color: AppColors.forest),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Capture the waste heap clearly. Make sure nearby landmarks are visible so our AI can verify the location.',
              style: TextStyle(fontSize: 13.5, height: 1.45),
            ),
          ),
        ],
      ),
    );
  }
}