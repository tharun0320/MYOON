import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import 'auth_flow_chrome.dart';

/// On-screen digit pad that edits [controller] directly, so the text field
/// stays the single source of truth (paste, autofill and hardware keys still
/// go through the field). Delete removes one digit; long-press clears all.
class PhoneKeypad extends StatelessWidget {
  const PhoneKeypad({
    super.key,
    required this.controller,
    required this.maxDigits,
    required this.onChanged,
    this.enabled = true,
    this.keyHeight = 48,
    this.bottomPadding = 0,
  });

  final TextEditingController controller;
  final int maxDigits;
  final ValueChanged<String> onChanged;
  final bool enabled;
  final double keyHeight;

  /// Extra space under the last row, e.g. the gesture-navigation inset, so
  /// the pad's surface reaches the screen edge.
  final double bottomPadding;

  void _set(String text) {
    controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
    onChanged(text);
  }

  void _digit(String digit) {
    if (controller.text.length >= maxDigits) {
      HapticFeedback.heavyImpact();
      return;
    }
    HapticFeedback.selectionClick();
    _set(controller.text + digit);
  }

  void _delete() {
    if (controller.text.isEmpty) return;
    HapticFeedback.selectionClick();
    _set(controller.text.substring(0, controller.text.length - 1));
  }

  void _clear() {
    if (controller.text.isEmpty) return;
    HapticFeedback.mediumImpact();
    _set('');
  }

  @override
  Widget build(BuildContext context) {
    Widget row(List<Widget> keys) => Row(
      children: [
        for (var i = 0; i < keys.length; i++) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: keys[i]),
        ],
      ],
    );
    Widget digit(String d) => _Key(
      key: ValueKey('keypad-$d'),
      label: d,
      height: keyHeight,
      onTap: enabled ? () => _digit(d) : null,
      child: Text(d),
    );
    return Container(
      key: const Key('phone_keypad'),
      padding: EdgeInsets.fromLTRB(16, 14, 16, 12 + bottomPadding),
      decoration: BoxDecoration(
        // Slightly translucent so the corner shapes read through, as in
        // the reference.
        color: AuthFlowPalette.tintSoft.withValues(alpha: 0.82),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row([digit('1'), digit('2'), digit('3')]),
          const SizedBox(height: 8),
          row([digit('4'), digit('5'), digit('6')]),
          const SizedBox(height: 8),
          row([digit('7'), digit('8'), digit('9')]),
          const SizedBox(height: 8),
          row([
            const SizedBox.shrink(),
            digit('0'),
            _Key(
              key: const ValueKey('keypad-delete'),
              label: 'Delete',
              hint: 'Long press to clear',
              height: keyHeight,
              filled: false,
              onTap: enabled ? _delete : null,
              onLongPress: enabled ? _clear : null,
              child: const Icon(
                Icons.backspace_outlined,
                size: 22,
                color: AppColors.secondary,
              ),
            ),
          ]),
        ],
      ),
    );
  }
}

class _Key extends StatelessWidget {
  const _Key({
    super.key,
    required this.label,
    required this.height,
    required this.onTap,
    required this.child,
    this.onLongPress,
    this.hint,
    this.filled = true,
  });

  final String label;
  final String? hint;
  final double height;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final Widget child;
  final bool filled;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: label,
    hint: hint,
    enabled: onTap != null,
    excludeSemantics: true,
    child: Material(
      color: filled ? AppColors.surface : AppColors.lavenderTint,
      borderRadius: BorderRadius.circular(14),
      elevation: filled ? 1 : 0,
      shadowColor: AppColors.primaryShadowSm,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        onLongPress: onLongPress,
        child: SizedBox(
          height: height,
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: IconTheme.merge(
                data: const IconThemeData(color: AppColors.textPrimary),
                child: DefaultTextStyle.merge(
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
