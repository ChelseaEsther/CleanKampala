//We'll reuse it on the Location and Review screens.

import 'package:flutter/material.dart';
import '../../core/app_colors.dart';

class StepProgress extends StatelessWidget {
  final int current;
  final int total;
  final String label;

  const StepProgress({
    super.key,
    required this.current,
    required this.total,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 1; i <= total; i++)
              Expanded(
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  height: 6,
                  margin: EdgeInsets.only(right: i == total ? 0 : 6),
                  decoration: BoxDecoration(
                    color: i <= current ? AppColors.forest : AppColors.mint,
                    borderRadius: BorderRadius.circular(3),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
        Text(
          'Step $current of $total · $label',
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppColors.textMuted,
          ),
        ),
      ],
    );
  }
}