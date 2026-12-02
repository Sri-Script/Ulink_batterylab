import 'package:flutter/material.dart';

class ScannerOverlay extends StatefulWidget {
  const ScannerOverlay({super.key, required this.size, required this.scanning});

  final double size;
  final bool scanning;

  @override
  State<ScannerOverlay> createState() => _ScannerOverlayState();
}

class ScannerFocusIndicator extends StatelessWidget {
  const ScannerFocusIndicator({
    super.key,
    required this.point,
    required this.visible,
  });

  final Offset? point;
  final bool visible;

  @override
  Widget build(BuildContext context) {
    final point = this.point;
    final color = Theme.of(context).colorScheme.primary;
    if (point == null) return const SizedBox.shrink();

    return IgnorePointer(
      child: Semantics(
        label: 'Focus point',
        child: Align(
          alignment: Alignment((point.dx * 2) - 1, (point.dy * 2) - 1),
          child: AnimatedOpacity(
            duration: const Duration(milliseconds: 180),
            opacity: visible ? 1 : 0,
            child: AnimatedScale(
              duration: const Duration(milliseconds: 220),
              scale: visible ? 1 : 1.35,
              child: Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  border: Border.all(color: color, width: 2),
                  borderRadius: BorderRadius.circular(8),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScannerOverlayState extends State<ScannerOverlay>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.scanning) _controller.repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant ScannerOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.scanning && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.scanning && _controller.isAnimating) {
      _controller.stop();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return IgnorePointer(
      child: Center(
        child: SizedBox(
          width: widget.size,
          height: widget.size,
          child: Stack(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(24),
                  border: Border.all(
                    color: color.withValues(alpha: .65),
                    width: 2,
                  ),
                ),
                child: const SizedBox.expand(),
              ),
              if (widget.scanning)
                AnimatedBuilder(
                  animation: _controller,
                  builder: (context, child) => Align(
                    alignment: Alignment(0, -1 + (2 * _controller.value)),
                    child: child,
                  ),
                  child: Container(height: 2, color: color),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
