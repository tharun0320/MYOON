import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/centered_page_header.dart';
import 'stylist_components.dart';
import 'stylist_controller.dart';

class StylistScreen extends ConsumerStatefulWidget {
  const StylistScreen({super.key, required this.onOpenProduct});

  final ValueChanged<String> onOpenProduct;

  @override
  ConsumerState<StylistScreen> createState() => _StylistScreenState();
}

class _StylistScreenState extends ConsumerState<StylistScreen> {
  final _input = TextEditingController();
  final _scroll = ScrollController();

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty ||
        ref.read(stylistControllerProvider).phase == StylistPhase.thinking) {
      return;
    }
    _input.clear();
    FocusScope.of(context).unfocus();
    ref.read(stylistControllerProvider.notifier).send(text);
  }

  void _scrollToLatest(StylistState state) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted ||
          !_scroll.hasClients ||
          !identical(ref.read(stylistControllerProvider), state)) {
        return;
      }
      final position = _scroll.position;
      final offset = state.isEmpty
          ? position.minScrollExtent
          : position.maxScrollExtent;
      if (MediaQuery.disableAnimationsOf(context) || state.isEmpty) {
        _scroll.jumpTo(offset);
      } else {
        _scroll.animateTo(
          offset,
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
        );
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(stylistControllerProvider);
    final preview = ref.watch(stylistPreviewProvider);
    final controller = ref.read(stylistControllerProvider.notifier);
    final busy = state.phase == StylistPhase.thinking;
    ref.listen(stylistAccountProvider, (previous, next) {
      if (previous != next) {
        _input.clear();
        FocusManager.instance.primaryFocus?.unfocus();
      }
    });
    ref.listen(stylistControllerProvider, (_, next) => _scrollToLatest(next));

    final header = Stack(
      alignment: Alignment.centerLeft,
      children: [
        const CenteredPageHeader(title: 'AI Stylist', showCart: true),
        if (!state.isEmpty)
          Padding(
            padding: const EdgeInsets.only(left: 16, top: 4),
            child: IconButton(
              key: const ValueKey('stylist-new-chat'),
              tooltip: 'New conversation',
              onPressed: () {
                _input.clear();
                FocusScope.of(context).unfocus();
                controller.reset();
              },
              icon: const Icon(LucideIcons.rotateCcw, size: 19),
              color: AppColors.secondaryDark,
            ),
          ),
      ],
    );

    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 660),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxHeight < 275;
                return Column(
                  children: [
                    if (!compact) header,
                    Expanded(
                      child: SingleChildScrollView(
                        key: const ValueKey('stylist-conversation'),
                        controller: _scroll,
                        keyboardDismissBehavior:
                            ScrollViewKeyboardDismissBehavior.onDrag,
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (compact) header,
                            const StylistWelcomeBanner(),
                            const SizedBox(height: 12),
                            StylistQuickPrompts(onPrompt: busy ? null : _send),
                            const SizedBox(height: 14),
                            for (final message in state.messages) ...[
                              StylistMessageBubble(
                                isUser: message.isUser,
                                child: Text(
                                  message.text ?? message.reply!.message,
                                ),
                              ),
                              if (message.reply case final reply?
                                  when reply.products.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                StylistProductCarousel(
                                  reply: reply,
                                  onOpenProduct: widget.onOpenProduct,
                                ),
                              ],
                              const SizedBox(height: 12),
                            ],
                            if (busy)
                              StylistMessageBubble(
                                child: Semantics(
                                  liveRegion: true,
                                  child: const Text(
                                    'Finding matching pieces…',
                                    key: ValueKey('stylist-thinking'),
                                  ),
                                ),
                              ),
                            if (state.phase == StylistPhase.error)
                              StylistMessageBubble(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Something went wrong. Please try again.',
                                    ),
                                    TextButton(
                                      key: const ValueKey('stylist-retry'),
                                      onPressed: controller.retry,
                                      child: const Text('Retry'),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: 8),
                            StylistCatalogNote(preview: preview),
                          ],
                        ),
                      ),
                    ),
                    StylistMessageComposer(
                      controller: _input,
                      busy: busy,
                      onSend: _send,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
