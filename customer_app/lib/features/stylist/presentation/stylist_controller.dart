import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/models/product_card_data.dart';
import '../../auth/domain/auth_state.dart';
import '../../auth/domain/repositories/auth_repository.dart';
import '../../auth/presentation/providers/auth_provider.dart';
import '../../home/data/models/product_model.dart';
import '../../home/data/repositories/home_repository.dart';
import '../../home/data/repositories/preview_home_repository.dart';
import '../../home/presentation/providers/home_controller.dart';
import '../../products/data/repositories/preview_product_repository.dart';
import '../../search/domain/models/search_product_model.dart';
import '../data/preview_stylist_repository.dart';
import '../domain/stylist_repository.dart';

final stylistAccountProvider = Provider<({bool configured, String? id})>((ref) {
  final configured = ref.watch(authRepositoryProvider).isConfigured;
  final state = ref.watch(authControllerProvider);
  return (
    configured: configured,
    id: state is AuthAuthenticated ? state.user.id : null,
  );
});

final stylistPreviewProvider = Provider<bool>((ref) {
  final account = ref.watch(stylistAccountProvider);
  return kDebugMode && !account.configured && account.id == null;
});

final stylistRepositoryProvider = Provider<StylistRepository>((ref) {
  final account = ref.watch(stylistAccountProvider);
  final preview = ref.watch(stylistPreviewProvider);
  const local = PreviewHomeRepository();
  return PreviewStylistRepository(
    preview: preview,
    load: () async {
      if (preview) {
        return (await local.getHomeData()).featuredProducts
            .map(_listing)
            .toList();
      }
      // Reuse only the already-loaded catalog. Reading an unmounted Home
      // controller would initialize it and issue a fresh catalog request.
      if (account.id == null ||
          !HomeBackendConfig.enabled ||
          !ref.exists(homeControllerProvider)) {
        return const [];
      }
      final home = ref.read(homeControllerProvider);
      final items = {
        for (final p in [...home.trendingProducts, ...home.recommendedProducts])
          p.id: p,
      };
      return items.values
          .where((p) => !p.isDemoData && !p.isSeedData)
          .map(_listing)
          .toList();
    },
    details: preview ? const PreviewProductRepository(local) : null,
  );
});

SearchProductModel _listing(ProductModel product) => SearchProductModel(
  product: product,
  money: ProductCardData.fromCatalog(product).money,
);

enum StylistPhase { idle, thinking, error }

@immutable
class StylistMessage {
  const StylistMessage.user(this.text) : reply = null;
  const StylistMessage.assistant(StylistReply this.reply) : text = null;

  final String? text;
  final StylistReply? reply;
  bool get isUser => reply == null;
}

@immutable
class StylistState {
  const StylistState({
    this.messages = const [],
    this.phase = StylistPhase.idle,
    this.lastPrompt,
  });

  final List<StylistMessage> messages;
  final StylistPhase phase;
  final String? lastPrompt;

  bool get isEmpty => messages.isEmpty && phase == StylistPhase.idle;
}

/// Session-only conversation. Nothing is persisted or sent anywhere.
class StylistController extends Notifier<StylistState> {
  int _generation = 0;

  @override
  StylistState build() {
    ref.watch(stylistAccountProvider);
    _generation++;
    ref.onDispose(() => _generation++);
    return const StylistState();
  }

  Future<void> send(String raw) async {
    final prompt = raw.trim();
    if (prompt.isEmpty || state.phase == StylistPhase.thinking) return;
    final account = ref.read(stylistAccountProvider);
    final generation = ++_generation;
    state = StylistState(
      messages: [...state.messages, StylistMessage.user(prompt)],
      phase: StylistPhase.thinking,
      lastPrompt: prompt,
    );
    try {
      final reply = await ref.read(stylistRepositoryProvider).reply(prompt);
      if (!ref.mounted ||
          generation != _generation ||
          ref.read(stylistAccountProvider) != account) {
        return;
      }
      state = StylistState(
        messages: [...state.messages, StylistMessage.assistant(reply)],
        lastPrompt: prompt,
      );
    } catch (_) {
      if (!ref.mounted ||
          generation != _generation ||
          ref.read(stylistAccountProvider) != account) {
        return;
      }
      state = StylistState(
        messages: state.messages,
        phase: StylistPhase.error,
        lastPrompt: prompt,
      );
    }
  }

  Future<void> retry() async {
    final prompt = state.lastPrompt;
    if (prompt == null || state.phase != StylistPhase.error) return;
    state = StylistState(
      messages: state.messages.sublist(0, state.messages.length - 1),
      lastPrompt: prompt,
    );
    await send(prompt);
  }

  void reset() {
    _generation++;
    state = const StylistState();
  }
}

final stylistControllerProvider =
    NotifierProvider<StylistController, StylistState>(StylistController.new);
