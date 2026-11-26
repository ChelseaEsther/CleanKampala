import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/app_colors.dart';
import '../services/onboarding_storage.dart';
import '../widgets/fade_slide_in.dart';

final _softShadow = [
  BoxShadow(
    color: Colors.black.withValues(alpha: 0.14),
    blurRadius: 24,
    offset: const Offset(0, 12),
  ),
];

class OnboardingPage extends StatefulWidget {
  /// True when opened again from Home ("Watch intro"), so finishing just closes it.
  final bool replay;
  const OnboardingPage({super.key, this.replay = false});

  @override
  State<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends State<OnboardingPage>
    with TickerProviderStateMixin {
  static const _pageCount = 3;

  final _pageController = PageController();
  late final AnimationController _floatController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2600),
  )..repeat(reverse: true);
  late final AnimationController _pulseController = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..repeat();
  late final Animation<double> _float =
  CurvedAnimation(parent: _floatController, curve: Curves.easeInOut);

  int _index = 0;

  @override
  void dispose() {
    _pageController.dispose();
    _floatController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    if (widget.replay) {
      if (mounted) Navigator.pop(context);
      return;
    }
    await OnboardingStorage.markDone();
  }

  void _next() {
    if (_index == _pageCount - 1) {
      _finish();
    } else {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 380),
        curve: Curves.easeOutCubic,
      );
    }
  }

  // ---------- Illustrations ----------

  Widget _photoIllustration() {
    return _Rings(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Transform.rotate(
            angle: -0.08,
            child: Container(
              width: 160,
              height: 190,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(28),
                boxShadow: _softShadow,
              ),
              child: Column(
                children: [
                  Expanded(
                    child: Container(
                      decoration: BoxDecoration(
                        color: AppColors.mint,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: const Center(
                        child: Icon(Icons.delete_outline_rounded,
                            size: 74, color: AppColors.forest),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Container(
                    height: 8,
                    width: 100,
                    decoration: BoxDecoration(
                      color: AppColors.mint,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            right: 30,
            bottom: 44,
            child: _Float(
              animation: _float,
              reverse: true,
              child: const _CircleBadge(
                  icon: Icons.photo_camera_rounded, size: 66),
            ),
          ),
          Positioned(
            left: 8,
            top: 46,
            child: _Float(
              animation: _float,
              child: const _Chip(
                  icon: Icons.check_circle_rounded, text: 'Photo ready'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pinIllustration() {
    return _Rings(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 190,
            height: 210,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              color: const Color(0xFFEAF3EC),
              borderRadius: BorderRadius.circular(32),
              boxShadow: _softShadow,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                const Positioned.fill(
                  child: CustomPaint(painter: _RoadsPainter()),
                ),
                AnimatedBuilder(
                  animation: _pulseController,
                  builder: (_, _) {
                    final t = _pulseController.value;
                    return Container(
                      width: 30 + 90 * t,
                      height: 30 + 90 * t,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.forest
                            .withValues(alpha: 0.28 * (1 - t)),
                      ),
                    );
                  },
                ),
                Transform.translate(
                  offset: const Offset(0, -22),
                  child: const Icon(Icons.location_on,
                      size: 60, color: AppColors.forest),
                ),
              ],
            ),
          ),
          Positioned(
            bottom: 22,
            left: 0,
            right: 0,
            child: Center(
              child: _Float(
                animation: _float,
                reverse: true,
                child: const _Chip(
                    icon: Icons.place_rounded, text: 'Along Salaama Road'),
              ),
            ),
          ),
          Positioned(
            right: 18,
            top: 44,
            child: _Float(
              animation: _float,
              child: const _CircleBadge(
                  icon: Icons.gps_fixed_rounded, size: 56),
            ),
          ),
        ],
      ),
    );
  }

  Widget _trackIllustration() {
    return _Rings(
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 210,
            height: 176,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(28),
              boxShadow: _softShadow,
            ),
            child: const Column(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _MiniStep(label: 'Submitted', state: _MiniState.done),
                _MiniStep(label: 'AI verification', state: _MiniState.active),
                _MiniStep(label: 'Team assigned', state: _MiniState.waiting),
              ],
            ),
          ),
          Positioned(
            right: 14,
            top: 36,
            child: _Float(
              animation: _float,
              child: const _CircleBadge(
                  icon: Icons.local_shipping_rounded, size: 62),
            ),
          ),
          Positioned(
            left: 4,
            bottom: 38,
            child: _Float(
              animation: _float,
              reverse: true,
              child: const _Chip(
                  icon: Icons.auto_awesome_rounded, text: 'AI checks it'),
            ),
          ),
        ],
      ),
    );
  }

  // ---------- Page ----------

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final topInset = MediaQuery.paddingOf(context).top;
    final panelHeight = size.height * 0.46;
    final isLast = _index == _pageCount - 1;

    final pages = [
      _PageData(
        title: 'See waste?\nSnap it.',
        body:
        'Take a photo of any waste heap in your neighbourhood. It only takes a few seconds.',
        pillIcon: Icons.how_to_reg_rounded,
        pillText: 'No account needed',
        illustration: _photoIllustration(),
      ),
      _PageData(
        title: 'Pin the\nexact spot',
        body:
        'Your phone\'s GPS finds the place for you. Move the pin if needed, and add a landmark if the road has no name.',
        pillIcon: Icons.gps_fixed_rounded,
        pillText: 'GPS works without internet',
        illustration: _pinIllustration(),
      ),
      _PageData(
        title: 'We take it\nfrom here',
        body:
        'Our AI checks your photo, the collection team is alerted, and you can follow every step in My Reports.',
        pillIcon: Icons.lock_outline_rounded,
        pillText: 'Shared only with collection teams',
        illustration: _trackIllustration(),
      ),
    ];

    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) {
          _pageController.previousPage(
            duration: const Duration(milliseconds: 320),
            curve: Curves.easeOutCubic,
          );
        }
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: Colors.transparent,
          statusBarIconBrightness: Brightness.light,
          statusBarBrightness: Brightness.dark,
        ),
        child: Scaffold(
          backgroundColor: AppColors.ivory,
          body: Stack(
            children: [
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: panelHeight,
                child: const _Panel(),
              ),
              Column(
                children: [
                  Expanded(
                    child: PageView.builder(
                      controller: _pageController,
                      itemCount: pages.length,
                      onPageChanged: (i) => setState(() => _index = i),
                      itemBuilder: (context, i) => _OnboardPage(
                        data: pages[i],
                        panelHeight: panelHeight,
                        topInset: topInset,
                      ),
                    ),
                  ),
                  _BottomControls(
                    index: _index,
                    count: _pageCount,
                    isLast: isLast,
                    onNext: _next,
                  ),
                ],
              ),
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  bottom: false,
                  child: _TopBar(showSkip: !isLast, onSkip: _finish),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PageData {
  final String title;
  final String body;
  final IconData pillIcon;
  final String pillText;
  final Widget illustration;

  const _PageData({
    required this.title,
    required this.body,
    required this.pillIcon,
    required this.pillText,
    required this.illustration,
  });
}

class _OnboardPage extends StatelessWidget {
  final _PageData data;
  final double panelHeight;
  final double topInset;

  const _OnboardPage({
    required this.data,
    required this.panelHeight,
    required this.topInset,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          height: panelHeight,
          child: Padding(
            padding: EdgeInsets.only(top: topInset + 60, bottom: 24),
            child: Center(
              child: TweenAnimationBuilder<double>(
                tween: Tween(begin: 0.88, end: 1),
                duration: const Duration(milliseconds: 650),
                curve: Curves.easeOutBack,
                builder: (context, value, child) =>
                    Transform.scale(scale: value, child: child),
                child: FittedBox(
                  child: SizedBox(
                    width: 300,
                    height: 300,
                    child: data.illustration,
                  ),
                ),
              ),
            ),
          ),
        ),
        Expanded(
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(28, 26, 28, 8),
            child: FadeSlideIn(
              index: 1,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    data.title,
                    style: const TextStyle(
                      fontSize: 32,
                      height: 1.1,
                      fontWeight: FontWeight.w800,
                      color: AppColors.forest,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    data.body,
                    style: const TextStyle(
                      fontSize: 15.5,
                      height: 1.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                  const SizedBox(height: 16),
                  _Pill(icon: data.pillIcon, text: data.pillText),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel();

  Widget _circle(double size, Color color) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(shape: BoxShape.circle, color: color),
  );

  @override
  Widget build(BuildContext context) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.forest, Color(0xFF2F7D5C)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(44)),
      ),
      child: Stack(
        children: [
          Positioned(
            right: -60,
            top: -40,
            child: _circle(220, Colors.white.withValues(alpha: 0.06)),
          ),
          Positioned(
            left: -50,
            bottom: 20,
            child: _circle(160, AppColors.sage.withValues(alpha: 0.18)),
          ),
          Positioned(
            right: 30,
            bottom: -50,
            child: _circle(120, Colors.white.withValues(alpha: 0.05)),
          ),
        ],
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  final bool showSkip;
  final VoidCallback onSkip;
  const _TopBar({required this.showSkip, required this.onSkip});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 12, 0),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(Icons.recycling_rounded,
                color: Colors.white, size: 22),
          ),
          const SizedBox(width: 10),
          const Expanded(
            child: Text(
              'CleanKampala',
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 250),
            opacity: showSkip ? 1 : 0,
            child: IgnorePointer(
              ignoring: !showSkip,
              child: TextButton(
                onPressed: onSkip,
                style: TextButton.styleFrom(foregroundColor: Colors.white),
                child: const Text('Skip',
                    style:
                    TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _BottomControls extends StatelessWidget {
  final int index;
  final int count;
  final bool isLast;
  final VoidCallback onNext;

  const _BottomControls({
    required this.index,
    required this.count,
    required this.isLast,
    required this.onNext,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.ivory,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 10, 28, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (var i = 0; i < count; i++)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 300),
                      curve: Curves.easeOut,
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      height: 8,
                      width: i == index ? 28 : 8,
                      decoration: BoxDecoration(
                        color: i == index
                            ? AppColors.forest
                            : AppColors.sage.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              ElevatedButton(
                onPressed: onNext,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Row(
                    key: ValueKey(isLast),
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(isLast ? 'Get Started' : 'Next'),
                      const SizedBox(width: 8),
                      Icon(
                        isLast
                            ? Icons.check_rounded
                            : Icons.arrow_forward_rounded,
                        size: 20,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------- Small building blocks ----------

class _Rings extends StatelessWidget {
  final Widget child;
  const _Rings({required this.child});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 300,
      height: 300,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Container(
            width: 300,
            height: 300,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.07),
            ),
          ),
          Container(
            width: 230,
            height: 230,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.09),
            ),
          ),
          Positioned.fill(child: child),
        ],
      ),
    );
  }
}

class _Float extends StatelessWidget {
  final Animation<double> animation;
  final Widget child;
  final bool reverse;
  final double amplitude;

  const _Float({
    required this.animation,
    required this.child,
    this.reverse = false,
  }) : amplitude = 7;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: animation,
      child: child,
      builder: (context, child) {
        final t = reverse ? 1 - animation.value : animation.value;
        return Transform.translate(
          offset: Offset(0, (t - 0.5) * 2 * amplitude),
          child: child,
        );
      },
    );
  }
}

class _Chip extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Chip({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        boxShadow: _softShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 18, color: AppColors.forest),
          const SizedBox(width: 7),
          Text(
            text,
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _CircleBadge extends StatelessWidget {
  final IconData icon;
  final double size;
  const _CircleBadge({required this.icon, required this.size});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [AppColors.forest, Color(0xFF2F7D5C)],
        ),
        border: Border.all(color: Colors.white, width: 3),
        boxShadow: _softShadow,
      ),
      child: Icon(icon, color: Colors.white, size: size * 0.46),
    );
  }
}

class _Pill extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Pill({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: AppColors.mint,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 17, color: AppColors.forest),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              text,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: AppColors.forest,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum _MiniState { done, active, waiting }

class _MiniStep extends StatelessWidget {
  final String label;
  final _MiniState state;
  const _MiniStep({required this.label, required this.state});

  Widget _dot() {
    switch (state) {
      case _MiniState.done:
        return Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
              color: AppColors.forest, shape: BoxShape.circle),
          child: const Icon(Icons.check_rounded, size: 16, color: Colors.white),
        );
      case _MiniState.active:
        return Container(
          width: 26,
          height: 26,
          decoration: BoxDecoration(
            color: Colors.white,
            shape: BoxShape.circle,
            border: Border.all(color: AppColors.forest, width: 2.5),
          ),
          child: Center(
            child: Container(
              width: 10,
              height: 10,
              decoration: const BoxDecoration(
                  color: AppColors.forest, shape: BoxShape.circle),
            ),
          ),
        );
      case _MiniState.waiting:
        return Container(
          width: 26,
          height: 26,
          decoration: const BoxDecoration(
              color: AppColors.mint, shape: BoxShape.circle),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        _dot(),
        const SizedBox(width: 12),
        Text(
          label,
          style: TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: state == _MiniState.waiting
                ? AppColors.textMuted
                : AppColors.textPrimary,
          ),
        ),
      ],
    );
  }
}

class _RoadsPainter extends CustomPainter {
  const _RoadsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final park = Paint()..color = AppColors.sage.withValues(alpha: 0.35);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(size.width * 0.58, size.height * 0.64,
            size.width * 0.3, size.height * 0.22),
        const Radius.circular(12),
      ),
      park,
    );

    final road = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    road.strokeWidth = 16;
    canvas.drawLine(Offset(0, size.height * 0.72),
        Offset(size.width, size.height * 0.34), road);
    road.strokeWidth = 12;
    canvas.drawLine(Offset(size.width * 0.28, 0),
        Offset(size.width * 0.52, size.height), road);
    road.strokeWidth = 9;
    canvas.drawLine(Offset(size.width * 0.82, 0),
        Offset(size.width * 0.74, size.height), road);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}