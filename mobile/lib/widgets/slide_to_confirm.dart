import 'package:material_ui/material_ui.dart';

/// A pill-shaped "slide to confirm" control. Drag the knob to the end to fire
/// [onConfirm]; releasing early snaps it back.
class SlideToConfirm extends StatefulWidget {
  const SlideToConfirm({
    super.key,
    required this.label,
    required this.icon,
    required this.knobColor,
    required this.trackColor,
    required this.onConfirm,
    this.labelStyle,
    this.height = 60,
  });

  final String label;
  final IconData icon;
  final Color knobColor;
  final Color trackColor;
  final TextStyle? labelStyle;
  final double height;
  final VoidCallback onConfirm;

  @override
  State<SlideToConfirm> createState() => _SlideToConfirmState();
}

class _SlideToConfirmState extends State<SlideToConfirm> {
  double _dx = 0;
  bool _dragging = false;
  bool _done = false;

  @override
  Widget build(BuildContext context) {
    final h = widget.height;
    final knob = h - 8;
    return LayoutBuilder(
      builder: (context, box) {
        final max = (box.maxWidth - knob - 8).clamp(0.0, double.infinity);
        return Semantics(
          button: true,
          label: widget.label,
          onTap: _confirm,
          child: Container(
            height: h,
            decoration: BoxDecoration(
              color: widget.trackColor,
              borderRadius: BorderRadius.circular(h / 2),
            ),
            child: Stack(
              alignment: Alignment.centerLeft,
              children: [
                Center(
                  child: Opacity(
                    opacity: max == 0 ? 1 : (1 - _dx / max).clamp(0.0, 1.0),
                    child: Text(widget.label, style: widget.labelStyle),
                  ),
                ),
                AnimatedPositioned(
                  duration: _dragging
                      ? Duration.zero
                      : const Duration(milliseconds: 200),
                  left: 4 + _dx,
                  child: GestureDetector(
                    onHorizontalDragStart: (_) =>
                        setState(() => _dragging = true),
                    onHorizontalDragUpdate: (d) => setState(
                      () => _dx = (_dx + d.delta.dx).clamp(0.0, max),
                    ),
                    onHorizontalDragEnd: (_) {
                      if (max > 0 && _dx >= max * 0.9) {
                        _confirm();
                      } else {
                        setState(() {
                          _dragging = false;
                          _dx = 0;
                        });
                      }
                    },
                    child: Container(
                      width: knob,
                      height: knob,
                      decoration: BoxDecoration(
                        color: widget.knobColor,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(widget.icon, color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _confirm() {
    if (_done) return;
    _done = true;
    widget.onConfirm();
  }
}
