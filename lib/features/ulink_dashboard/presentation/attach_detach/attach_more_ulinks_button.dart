import 'package:flutter/material.dart';

import '../../../../core/theme/app_theme.dart';
import '../../../../core/theme/app_tokens.dart';

/// A presentation-only call to action for choosing a Ulink to attach.
class AttachMoreUlinksButton extends StatefulWidget {
  const AttachMoreUlinksButton({
    super.key,
    required this.companyName,
    required this.onPressed,
  });

  final String? companyName;
  final VoidCallback? onPressed;

  @override
  State<AttachMoreUlinksButton> createState() => _AttachMoreUlinksButtonState();
}

class _AttachMoreUlinksButtonState extends State<AttachMoreUlinksButton> {
  var _pressed = false;
  var _focused = false;

  bool get _enabled => widget.onPressed != null;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tokens = theme.extension<UlinkThemeTokens>()!;
    final active = _enabled && (_pressed || _focused);
    final label = widget.companyName == null
        ? 'Attach more Ulinks'
        : 'Attach more Ulinks to ${widget.companyName}';
    final foreground = _enabled
        ? theme.colorScheme.primary
        : tokens.textMuted.withValues(alpha: .55);

    return Semantics(
      label: label,
      button: true,
      enabled: _enabled,
      child: Focus(
        onFocusChange: (focused) => setState(() => _focused = focused),
        child: GestureDetector(
          onTap: widget.onPressed,
          onTapDown: _enabled ? (_) => setState(() => _pressed = true) : null,
          onTapUp: _enabled ? (_) => setState(() => _pressed = false) : null,
          onTapCancel: _enabled ? () => setState(() => _pressed = false) : null,
          child: ExcludeSemantics(
            child: AnimatedScale(
              duration: const Duration(milliseconds: 200),
              scale: _pressed ? .985 : 1,
              child: AnimatedSlide(
                duration: const Duration(milliseconds: 200),
                offset: _pressed ? const Offset(0, .02) : Offset.zero,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 200),
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppTokens.s16,
                    vertical: AppTokens.s12,
                  ),
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: _enabled
                          ? [tokens.surfaceElevated, theme.colorScheme.surface]
                          : [
                              theme.colorScheme.surface.withValues(alpha: .6),
                              theme.colorScheme.surface.withValues(alpha: .45),
                            ],
                    ),
                    borderRadius: BorderRadius.circular(AppTokens.r16),
                    border: Border.all(
                      color: theme.colorScheme.primary.withValues(
                        alpha: _enabled ? .55 : .2,
                      ),
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: tokens.cardShadow.withValues(
                          alpha: _pressed ? .04 : .16,
                        ),
                        blurRadius: _pressed ? 4 : 10,
                        offset: Offset(0, _pressed ? 2 : 5),
                      ),
                      if (active && tokens.glow.a > 0)
                        BoxShadow(
                          color: tokens.glow,
                          blurRadius: 18,
                          spreadRadius: 1,
                        ),
                    ],
                  ),
                  child: Row(
                    children: [
                      Icon(Icons.add_link_rounded, color: foreground),
                      const SizedBox(width: AppTokens.s12),
                      Expanded(
                        child: Text(
                          'Attach More Ulinks',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: foreground,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(Icons.arrow_forward_rounded, color: foreground),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
