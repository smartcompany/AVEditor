import 'package:aveditor/models/effect_access_tier.dart';
import 'package:flutter/material.dart';

/// Corner label of a picker tile whose item needs a plan ("Plus").
class AccessBadge extends StatelessWidget {
  const AccessBadge(this.tier, {super.key});

  final EffectAccessTier tier;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
      decoration: BoxDecoration(
        color: const Color(0xB3000000),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        tier.badgeLabel,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 9,
          fontWeight: FontWeight.w700,
          height: 1.2,
          letterSpacing: 0,
        ),
      ),
    );
  }
}
