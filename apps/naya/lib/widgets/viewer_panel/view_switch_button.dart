import 'package:flutter/material.dart';

import '../../shared/ui/theme.dart';
import '../../shared/ui/tokens.dart';

/// İçe aktarılan S1000D paketinde 3B model ile kılavuz (kitap) görünümü
/// arasında geçiş: ikonlu, yazılı küçük bir düğme.
class ViewSwitchButton extends StatelessWidget {
  const ViewSwitchButton({
    super.key,
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final c = context.colors;
    return Tooltip(
      message: tooltip,
      child: Material(
        color: c.surface.withValues(alpha: 0.86),
        shape: StadiumBorder(side: BorderSide(color: c.line)),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NayaSpace.md + 2,
              vertical: 11,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 18, color: c.accent),
                const SizedBox(width: NayaSpace.sm),
                Text(
                  label,
                  style: context.text.small.copyWith(
                    color: c.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
