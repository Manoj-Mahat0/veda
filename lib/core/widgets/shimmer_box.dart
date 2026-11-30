import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';

import '../theme.dart';

class VedaShimmer extends StatelessWidget {
  const VedaShimmer({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.white.withValues(alpha: 0.08),
      highlightColor: Colors.white.withValues(alpha: 0.22),
      period: const Duration(milliseconds: 1400),
      child: child,
    );
  }
}

class ShimmerBlock extends StatelessWidget {
  const ShimmerBlock({
    super.key,
    this.height = 16,
    this.width,
    this.radius = 12,
  });

  final double height;
  final double? width;
  final double radius;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: height,
      width: width ?? double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(radius),
      ),
    );
  }
}

class HomeShimmer extends StatelessWidget {
  const HomeShimmer({super.key});

  @override
  Widget build(BuildContext context) {
    return VedaShimmer(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const ShimmerBlock(height: 28, width: 180),
          const SizedBox(height: 10),
          const ShimmerBlock(height: 14, width: 220),
          const SizedBox(height: 24),
          const ShimmerBlock(height: 18, width: 90),
          const SizedBox(height: 8),
          const ShimmerBlock(height: 48, width: 240, radius: 14),
          const SizedBox(height: 22),
          Row(
            children: const [
              Expanded(child: ShimmerBlock(height: 52, radius: 14)),
              SizedBox(width: 16),
              Expanded(child: ShimmerBlock(height: 52, radius: 14)),
            ],
          ),
          const SizedBox(height: 28),
          const ShimmerBlock(height: 20, width: 100),
          const SizedBox(height: 14),
          ...List.generate(
            4,
            (_) => const Padding(
              padding: EdgeInsets.only(bottom: 14),
              child: ShimmerBlock(height: 44, radius: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class ListShimmer extends StatelessWidget {
  const ListShimmer({super.key, this.count = 5});

  final int count;

  @override
  Widget build(BuildContext context) {
    return VedaShimmer(
      child: Column(
        children: List.generate(
          count,
          (_) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Container(
              height: 72,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: VedaColors.stroke),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class CardShimmer extends StatelessWidget {
  const CardShimmer({super.key, this.height = 120});

  final double height;

  @override
  Widget build(BuildContext context) {
    return VedaShimmer(
      child: ShimmerBlock(height: height, radius: 20),
    );
  }
}
