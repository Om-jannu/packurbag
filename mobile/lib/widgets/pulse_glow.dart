import 'package:material_ui/material_ui.dart';

/// Expanding, fading ring behind [child] while [animate] is true. Used on the
/// microphone button while it is listening.
class PulseGlow extends StatefulWidget {
  const PulseGlow({
    super.key,
    required this.animate,
    required this.color,
    required this.child,
    this.maxExtent = 28,
    this.period = const Duration(milliseconds: 1600),
  });

  final bool animate;
  final Color color;
  final Widget child;
  final double maxExtent;
  final Duration period;

  @override
  State<PulseGlow> createState() => _PulseGlowState();
}

class _PulseGlowState extends State<PulseGlow>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.period,
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void didUpdateWidget(PulseGlow old) {
    super.didUpdateWidget(old);
    if (widget.animate && !_controller.isAnimating) {
      _controller.repeat();
    } else if (!widget.animate && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      child: widget.child,
      builder: (context, child) {
        final t = _controller.value;
        final extent = widget.maxExtent * t;
        return DecoratedBox(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            boxShadow: widget.animate
                ? [
                    BoxShadow(
                      color: widget.color.withValues(
                        alpha: widget.color.a * (1 - t),
                      ),
                      spreadRadius: extent,
                    ),
                  ]
                : const [],
          ),
          child: child,
        );
      },
    );
  }
}
