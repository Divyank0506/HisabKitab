import 'package:flutter/material.dart';

/// Smooth pulsing shimmer container — zero external dependencies.
class AppShimmerBox extends StatefulWidget {
  const AppShimmerBox({
    super.key,
    this.width = double.infinity,
    required this.height,
    this.borderRadius = 12,
  });

  final double width;
  final double height;
  final double borderRadius;

  @override
  State<AppShimmerBox> createState() => _AppShimmerBoxState();
}

class _AppShimmerBoxState extends State<AppShimmerBox>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final base = isDark ? const Color(0xFF1E293B) : const Color(0xFFE2E8F0);
    final highlight =
        isDark ? const Color(0xFF334155) : const Color(0xFFF1F5F9);

    return AnimatedBuilder(
      animation: _controller,
      builder: (_, __) {
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.borderRadius),
            color: Color.lerp(base, highlight, _controller.value),
          ),
        );
      },
    );
  }
}

/// Subtle fade + slight upward slide used when real content replaces loaders.
class AppFadeSlideIn extends StatelessWidget {
  const AppFadeSlideIn({
    super.key,
    required this.child,
    this.duration = const Duration(milliseconds: 280),
  });

  final Widget child;
  final Duration duration;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: duration,
      curve: Curves.easeOutCubic,
      builder: (_, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 10),
          child: child,
        ),
      ),
      child: child,
    );
  }
}

/// Clean skeleton loader matching the Dashboard layout while initial data loads.
class AppDashboardSkeleton extends StatelessWidget {
  const AppDashboardSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const AppShimmerBox(height: 158, borderRadius: 20),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: AppShimmerBox(height: 36, borderRadius: 20)),
            SizedBox(width: 8),
            Expanded(child: AppShimmerBox(height: 36, borderRadius: 20)),
            SizedBox(width: 8),
            Expanded(child: AppShimmerBox(height: 36, borderRadius: 20)),
          ],
        ),
        const SizedBox(height: 16),
        const Row(
          children: [
            Expanded(child: AppShimmerBox(height: 108, borderRadius: 16)),
            SizedBox(width: 10),
            Expanded(child: AppShimmerBox(height: 108, borderRadius: 16)),
          ],
        ),
        const SizedBox(height: 10),
        const Row(
          children: [
            Expanded(child: AppShimmerBox(height: 108, borderRadius: 16)),
            SizedBox(width: 10),
            Expanded(child: AppShimmerBox(height: 108, borderRadius: 16)),
          ],
        ),
        const SizedBox(height: 20),
        const AppShimmerBox(width: 140, height: 18, borderRadius: 6),
        const SizedBox(height: 10),
        const AppShimmerBox(height: 68, borderRadius: 14),
        const SizedBox(height: 8),
        const AppShimmerBox(height: 68, borderRadius: 14),
        const SizedBox(height: 8),
        const AppShimmerBox(height: 68, borderRadius: 14),
      ],
    );
  }
}

/// Clean skeleton loader matching the Statistics screen while initial data loads.
class AppStatsSkeleton extends StatelessWidget {
  const AppStatsSkeleton({super.key});

  @override
  Widget build(BuildContext context) {
    return const Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AppShimmerBox(height: 36, borderRadius: 20),
        SizedBox(height: 16),
        Row(
          children: [
            Expanded(child: AppShimmerBox(height: 98, borderRadius: 16)),
            SizedBox(width: 10),
            Expanded(child: AppShimmerBox(height: 98, borderRadius: 16)),
          ],
        ),
        SizedBox(height: 10),
        Row(
          children: [
            Expanded(child: AppShimmerBox(height: 98, borderRadius: 16)),
            SizedBox(width: 10),
            Expanded(child: AppShimmerBox(height: 98, borderRadius: 16)),
          ],
        ),
        SizedBox(height: 16),
        AppShimmerBox(height: 130, borderRadius: 16),
        SizedBox(height: 14),
        AppShimmerBox(height: 220, borderRadius: 16),
      ],
    );
  }
}
