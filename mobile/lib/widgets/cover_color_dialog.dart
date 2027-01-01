import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

extension CoverColorHex on Color {
  /// `RRGGBB`, uppercase, no `#` (the format stored on trips).
  String get hex6 => toARGB32().toRadixString(16).padLeft(8, '0').substring(2).toUpperCase();
}

/// Preset cover colours offered when creating or editing a trip.
const kCoverColors = <Color>[
  Color(0xFFFF6B4A),
  Color(0xFFEF533A),
  Color(0xFFF9A624),
  Color(0xFFFACC15),
  Color(0xFF84CC16),
  Color(0xFF22C55E),
  Color(0xFF14B8A6),
  Color(0xFF075E72),
  Color(0xFF0EA5E9),
  Color(0xFF3B82F6),
  Color(0xFF6366F1),
  Color(0xFF8B5CF6),
  Color(0xFFD946EF),
  Color(0xFFEC4899),
  Color(0xFF78716C),
  Color(0xFF334155),
];

/// Shows a grid of [kCoverColors]; returns the chosen colour, or null when
/// dismissed.
Future<Color?> showCoverColorDialog(BuildContext context, Color current) {
  return showDialog<Color>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Cover colour'),
      content: Wrap(
        spacing: 12,
        runSpacing: 12,
        children: [
          for (final c in kCoverColors)
            Semantics(
              button: true,
              selected: c.toARGB32() == current.toARGB32(),
              label: 'Colour #${c.toARGB32().toRadixString(16).substring(2)}',
              child: InkResponse(
                onTap: () => Navigator.pop(context, c),
                child: Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: c,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: c.toARGB32() == current.toARGB32()
                          ? AppTheme.textPrimary(context)
                          : Colors.transparent,
                      width: 3,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );
}
