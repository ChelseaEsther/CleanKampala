import 'package:flutter/material.dart';

import '../../../core/app_colors.dart';
import '../pages/onboarding_page.dart';

class HowItWorksCard extends StatelessWidget {
  const HowItWorksCard({super.key});

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text('How it works',
                      style: TextStyle(
                          fontSize: 18, fontWeight: FontWeight.w800)),
                ),
                TextButton.icon(
                  onPressed: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => const OnboardingPage(replay: true),
                    ),
                  ),
                  icon: const Icon(Icons.play_circle_outline_rounded, size: 18),
                  label: const Text('Watch intro'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.forest,
                    textStyle: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const _Step(
              number: '1',
              icon: Icons.photo_camera_outlined,
              title: 'Take a photo',
              subtitle: 'Snap the waste heap clearly, with landmarks visible.',
            ),
            const _Step(
              number: '2',
              icon: Icons.location_on_outlined,
              title: 'Confirm the location',
              subtitle: 'We use your GPS. Move the pin if it is off.',
            ),
            const _Step(
              number: '3',
              icon: Icons.send_rounded,
              title: 'Submit and track',
              subtitle: 'Our AI checks it and the collection team is alerted.',
              isLast: true,
            ),
          ],
        ),
      ),
    );
  }
}

class _Step extends StatelessWidget {
  final String number;
  final IconData icon;
  final String title;
  final String subtitle;
  final bool isLast;

  const _Step({
    required this.number,
    required this.icon,
    required this.title,
    required this.subtitle,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: isLast ? 0 : 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.mint,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, color: AppColors.forest),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$number. $title',
                    style: const TextStyle(
                        fontSize: 15, fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text(subtitle,
                    style: const TextStyle(
                        fontSize: 13.5,
                        height: 1.4,
                        color: AppColors.textMuted)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}