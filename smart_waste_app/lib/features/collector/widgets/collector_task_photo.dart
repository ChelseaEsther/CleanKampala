import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/app_colors.dart';
import '../providers/collector_providers.dart';

class CollectorTaskPhoto extends ConsumerWidget {
  const CollectorTaskPhoto({
    super.key,
    required this.path,
    required this.height,
    this.width,
    this.fit = BoxFit.cover,
  });

  final String? path;
  final double height;
  final double? width;
  final BoxFit fit;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = path?.trim();
    if (value == null || value.isEmpty) return _placeholder();
    if (!value.startsWith('/v1/collector/') && !value.startsWith('http')) {
      return Image.file(
        File(value),
        height: height,
        width: width,
        fit: fit,
        errorBuilder: (_, _, _) => _placeholder(),
      );
    }
    return ref
        .watch(protectedTaskPhotoProvider(value))
        .when(
          loading: () => _placeholder(loading: true),
          error: (_, _) => _placeholder(),
          data: (bytes) => Image.memory(
            bytes,
            height: height,
            width: width,
            fit: fit,
            errorBuilder: (_, _, _) => _placeholder(),
          ),
        );
  }

  Widget _placeholder({bool loading = false}) => Container(
    height: height,
    width: width,
    color: AppColors.mint,
    alignment: Alignment.center,
    child: loading
        ? const SizedBox(
            width: 22,
            height: 22,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: AppColors.forest,
            ),
          )
        : const Icon(
            Icons.delete_sweep_outlined,
            color: AppColors.forest,
            size: 32,
          ),
  );
}
