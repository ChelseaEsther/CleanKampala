// This puts everything together
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/app_colors.dart';
import '../providers/shell_tab_provider.dart';
import '../widgets/fade_slide_in.dart';
import '../widgets/how_it_works_card.dart';
import '../widgets/map_preview_card.dart';
import '../widgets/network_status_pill.dart';
import '../widgets/report_hero_card.dart';
import '../../../shared/widgets/recycle_badge.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
              sliver: SliverList.list(
                children: const [
                  FadeSlideIn(index: 0, child: _Header()),
                  SizedBox(height: 24),
                  FadeSlideIn(index: 1, child: ReportHeroCard()),
                  SizedBox(height: 20),
                  FadeSlideIn(index: 2, child: MapPreviewCard()),
                  SizedBox(height: 20),
                  FadeSlideIn(index: 3, child: _MyReportsShortcut()),
                  SizedBox(height: 20),
                  FadeSlideIn(index: 4, child: HowItWorksCard()),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const RecycleBadge(size: 42),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'CleanKampala',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: AppColors.forest,
                ),
              ),
            ),
            const NetworkStatusPill(),
          ],
        ),
        const SizedBox(height: 22),
        const Text(
          'Hello, Citizen 👋',
          style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 4),
        const Text(
          "Let's keep our communities clean.",
          style: TextStyle(fontSize: 15, color: AppColors.textMuted),
        ),
      ],
    );
  }
}

class _MyReportsShortcut extends ConsumerWidget {
  const _MyReportsShortcut();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => ref.read(shellTabProvider.notifier).select(1),
        child: const Padding(
          padding: EdgeInsets.all(18),
          child: Row(
            children: [
              CircleAvatar(
                radius: 24,
                backgroundColor: AppColors.mint,
                child: Icon(Icons.list_alt_rounded, color: AppColors.forest),
              ),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('My Reports',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w700)),
                    SizedBox(height: 2),
                    Text('Track the reports you have sent',
                        style: TextStyle(
                            fontSize: 13.5, color: AppColors.textMuted)),
                  ],
                ),
              ),
              Icon(Icons.chevron_right_rounded, color: AppColors.textMuted),
            ],
          ),
        ),
      ),
    );
  }
}