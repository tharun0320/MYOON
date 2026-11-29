import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../theme/app_colors.dart';

import 'package:lucide_icons_flutter/lucide_icons.dart';

class AppSearchBar extends StatefulWidget {
  final String value;
  final ValueChanged<String>? onChange;
  final VoidCallback? onFocus;
  final VoidCallback? onBlur;
  final ValueChanged<String>? onSubmit;
  final String placeholder;
  final bool autoFocus;
  final bool readOnly;
  final VoidCallback? onTap;
  final double height;
  final double borderRadius;
  final double fontSize;
  final double iconSize;

  /// Resting outline colour; null keeps the original softened Silver. A
  /// focused field always uses the primary outline.
  final Color? borderColor;

  const AppSearchBar({
    super.key,
    this.value = '',
    this.onChange,
    this.onFocus,
    this.onBlur,
    this.onSubmit,
    this.placeholder = 'Search stores, brands & styles...',
    this.autoFocus = false,
    this.readOnly = false,
    this.onTap,
    this.height = 44,
    this.borderRadius = 16,
    this.fontSize = 12,
    this.iconSize = 16,
    this.borderColor,
  });

  @override
  State<AppSearchBar> createState() => _AppSearchBarState();
}

class _AppSearchBarState extends State<AppSearchBar> {
  late TextEditingController _controller;
  late FocusNode _focusNode;
  bool _isClearPressed = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.value);
    _focusNode = FocusNode();

    _focusNode.addListener(_handleFocusChange);
  }

  void _handleFocusChange() {
    if (_focusNode.hasFocus) {
      widget.onFocus?.call();
    } else {
      widget.onBlur?.call();
    }
    setState(() {});
  }

  @override
  void didUpdateWidget(AppSearchBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.value != _controller.text) {
      _controller.text = widget.value;
    }
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bool isFocused = _focusNode.hasFocus;
    final bool hasText = _controller.text.isNotEmpty;

    return Semantics(
      button: widget.readOnly,
      label: 'Search field',
      child: GestureDetector(
        onTap: widget.readOnly ? widget.onTap : null,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          height: widget.height,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: isFocused ? AppColors.surface : AppColors.surface,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(
              color: isFocused
                  ? AppColors.primary
                  : widget.borderColor ??
                        AppColors.border.withValues(alpha: 0.80),
              width: 1,
            ),
            boxShadow: isFocused
                ? [
                    const BoxShadow(
                      color: AppColors.primaryShadowSm,
                      spreadRadius: 3,
                      blurRadius: 0,
                    ),
                    const BoxShadow(
                      color: AppColors.shadowSm,
                      offset: Offset(0, 1),
                      blurRadius: 2,
                    ),
                  ]
                : [],
          ),
          child: Row(
            children: [
              AnimatedTheme(
                data: Theme.of(context).copyWith(
                  iconTheme: IconThemeData(color: AppColors.secondary),
                ),
                child: Icon(
                  LucideIcons.search,
                  size: widget.iconSize,
                  color: AppColors.secondary,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: IgnorePointer(
                  ignoring: widget.readOnly,
                  child: TextField(
                    controller: _controller,
                    focusNode: _focusNode,
                    readOnly: widget.readOnly,
                    autofocus: widget.autoFocus,
                    keyboardType: TextInputType.text,
                    textInputAction: TextInputAction.search,
                    onChanged: (val) {
                      setState(() {});
                      widget.onChange?.call(val);
                    },
                    onSubmitted: (val) {
                      if (widget.onSubmit != null) {
                        widget.onSubmit!(val);
                      }
                      _focusNode.unfocus();
                    },
                    style: GoogleFonts.plusJakartaSans(
                      color: AppColors.textPrimary,
                      fontSize: widget.fontSize,
                      fontWeight: FontWeight.w500,
                    ),
                    decoration: InputDecoration(
                      border: InputBorder.none,
                      hintText: widget.placeholder,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                      hintStyle: GoogleFonts.plusJakartaSans(
                        color: AppColors.textMuted,
                        fontSize: widget.fontSize,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 120),
                switchInCurve: Curves.linear,
                switchOutCurve: Curves.linear,
                transitionBuilder: (Widget child, Animation<double> animation) {
                  return FadeTransition(
                    opacity: animation,
                    child: ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.7,
                        end: 1.0,
                      ).animate(animation),
                      child: child,
                    ),
                  );
                },
                child: (hasText && !widget.readOnly)
                    ? Semantics(
                        button: true,
                        label: 'Clear search',
                        child: GestureDetector(
                          key: const ValueKey('clear_btn'),
                          onTapDown: (_) {
                            setState(() {
                              _isClearPressed = true;
                            });
                          },
                          onTapUp: (_) {
                            setState(() {
                              _isClearPressed = false;
                            });
                            _controller.clear();
                            widget.onChange?.call('');
                          },
                          onTapCancel: () {
                            setState(() {
                              _isClearPressed = false;
                            });
                          },
                          behavior: HitTestBehavior.opaque,
                          child: AnimatedScale(
                            scale: _isClearPressed ? 0.9 : 1.0,
                            duration: const Duration(milliseconds: 100),
                            child: const Padding(
                              padding: EdgeInsets.all(2.0),
                              child: Icon(
                                LucideIcons.x,
                                size: 14,
                                color: AppColors.secondary,
                              ),
                            ),
                          ),
                        ),
                      )
                    : const SizedBox.shrink(key: ValueKey('empty')),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
