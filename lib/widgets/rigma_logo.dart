import 'package:flutter/material.dart';

import '../theme.dart';

/// The Rigma logo on its white tile (the logo artwork has a white background).
class RigmaLogo extends StatelessWidget {
  final double size;
  const RigmaLogo({super.key, this.size = 56});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(size * 0.26),
        boxShadow: [BoxShadow(color: RigmaColors.blue.withValues(alpha: 0.35), blurRadius: size * 0.35)],
      ),
      child: Image.asset('assets/logo_tile.png', fit: BoxFit.cover),
    );
  }
}
