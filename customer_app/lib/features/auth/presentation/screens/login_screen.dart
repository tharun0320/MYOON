import '../../domain/repositories/auth_repository.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/auth_state.dart';
import '../providers/auth_provider.dart';
import '../widgets/auth_preview_notice.dart';

import '../widgets/primary_auth_button.dart';
import '../widgets/legal_text.dart';

/// Login/Welcome landing, recreated from the owner-supplied reference
/// (docs/screenshots/login_reference/reference.png). Presentation only:
/// navigation and auth callbacks are unchanged.
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.appName = 'Myoon'});

  /// Wordmark text and the accessible app name announced for it.
  final String appName;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  Future<void> _handleGoogleSignIn() async {
    if (ref.read(authRepositoryProvider).isConfigured) {
      final consent = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Continue with Google?'),
          content: const Text(
            'Supabase may link Google to an existing account with the same verified email. Continue only if you intend to use that same account. No different customer accounts will be merged by this app.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Continue'),
            ),
          ],
        ),
      );
      if (consent != true || !mounted) return;
    }
    ref.read(authControllerProvider.notifier).signInWithGoogle();
  }

  void _navToPhone(BuildContext context) {
    HapticFeedback.lightImpact();
    final redirect = GoRouterState.of(context).uri.queryParameters['redirect'];
    if (redirect != null) {
      context.push('/login/phone?redirect=${Uri.encodeComponent(redirect)}');
    } else {
      context.push('/login/phone');
    }
  }

  void _navToEmail(BuildContext context) {
    HapticFeedback.lightImpact();
    final redirect = GoRouterState.of(context).uri.queryParameters['redirect'];
    if (redirect != null) {
      context.push('/login/email?redirect=${Uri.encodeComponent(redirect)}');
    } else {
      context.push('/login/email');
    }
  }

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authControllerProvider);
    final isLoading = authState is AuthLoading;

    ref.listen<AuthState>(authControllerProvider, (previous, next) {
      if (next is AuthPreviewNotice &&
          ModalRoute.of(context)?.isCurrent == true) {
        showAuthPreviewNotice(context, next.message);
      } else if (next is AuthAuthenticated) {
        // Router handles navigation
      } else if (next is AuthError &&
          ModalRoute.of(context)?.isCurrent == true) {
        // Steps opened above Login report their own errors.
        HapticFeedback.mediumImpact();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              next.message,
              style: GoogleFonts.plusJakartaSans(color: Colors.white),
            ),
            backgroundColor: AppColors.error,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        );
      }
    });

    final intro = Column(
      children: [
        _Wordmark(name: widget.appName),
        const SizedBox(height: 10),
        const _Headline(),
        const SizedBox(height: 10),
        ConstrainedBox(
          // Measure sized for two balanced lines with no orphaned last word.
          constraints: const BoxConstraints(maxWidth: 310),
          child: Text(
            'Discover standout styles, fresh finds, and everyday favourites, '
            'all in one place.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.45,
              color: AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );

    final actions = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PrimaryAuthButton(
          text: 'Continue with Mobile',
          leadingIcon: Icons.phone_rounded,
          isLoading: false,
          onPressed: isLoading ? null : () => _navToPhone(context),
        ),
        const SizedBox(height: 18),
        const _ContinueWithDivider(),
        const SizedBox(height: 14),
        // Only providers the app supports today. Apple Sign-In is not
        // implemented, so no Apple control is shown.
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 28,
          runSpacing: 12,
          children: [
            _ProviderCircle(
              key: const Key('login_google_button'),
              label: 'Continue with Google',
              isLoading: isLoading,
              onPressed: isLoading ? null : _handleGoogleSignIn,
              child: SvgPicture.asset(
                'assets/icons/google_logo.svg',
                width: 22,
                height: 22,
              ),
            ),
            _ProviderCircle(
              key: const Key('login_email_button'),
              label: 'Continue with Email',
              onPressed: isLoading ? null : () => _navToEmail(context),
              child: const Icon(
                Icons.mail_outline_rounded,
                size: 22,
                color: AppColors.secondary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        const LegalText(),
        if (kDebugMode) ...[
          const SizedBox(height: 4),
          Center(
            child: TextButton.icon(
              key: const Key('debug_explore_home_button'),
              icon: const Icon(Icons.explore_outlined, size: 16),
              label: const Text(
                'DEBUG: Explore Home Screen (Preview)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                ),
              ),
              onPressed: () => context.push('/home'),
            ),
          ),
        ],
      ],
    );

    return Scaffold(
      backgroundColor: _Palette.canvas,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            const padding = EdgeInsets.fromLTRB(20, 6, 20, 8);
            final textScale = MediaQuery.textScalerOf(context).scale(1);
            // Tall phones at moderate text sizes match the reference: the
            // hero fills whatever height the text and actions leave, so the
            // actions never scroll away. Otherwise the page scrolls and the
            // hero gets a fixed, width-based height.
            final fitsOneScreen =
                constraints.maxHeight >= 680 && textScale <= 1.3;
            if (fitsOneScreen) {
              return Padding(
                padding: padding,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    intro,
                    const SizedBox(height: 8),
                    const Expanded(child: _FashionHero()),
                    const SizedBox(height: 8),
                    actions,
                  ],
                ),
              );
            }
            final heroHeight = (constraints.maxWidth * 0.95).clamp(
              260.0,
              380.0,
            );
            return SingleChildScrollView(
              padding: padding,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  intro,
                  // Landscape phones have no height to spare: drop the
                  // decorative hero and keep the sign-in options in view.
                  if (constraints.maxWidth <= constraints.maxHeight) ...[
                    const SizedBox(height: 12),
                    SizedBox(height: heroHeight, child: const _FashionHero()),
                  ],
                  const SizedBox(height: 16),
                  actions,
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

abstract final class _Palette {
  static const canvas = AppColors.background;
}

class _Wordmark extends StatelessWidget {
  const _Wordmark({required this.name});
  final String name;

  @override
  Widget build(BuildContext context) => Semantics(
    header: true,
    label: name,
    child: ExcludeSemantics(
      child: Text.rich(
        TextSpan(
          text: name,
          children: const [
            TextSpan(
              text: '.',
              style: TextStyle(color: AppColors.primaryDark),
            ),
          ],
        ),
        textAlign: TextAlign.center,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -1,
          height: 1.1,
          color: AppColors.textPrimary,
        ),
      ),
    ),
  );
}

class _Headline extends StatelessWidget {
  const _Headline();

  @override
  Widget build(BuildContext context) {
    final style = GoogleFonts.plusJakartaSans(
      fontSize: 27,
      fontWeight: FontWeight.w800,
      letterSpacing: -0.6,
      height: 1.2,
      color: AppColors.textPrimary,
    );
    return Semantics(
      header: true,
      label: 'Find Your Next Favourite Look',
      child: ExcludeSemantics(
        child: Column(
          children: [
            Text('Find Your Next', textAlign: TextAlign.center, style: style),
            Text('Favourite Look', textAlign: TextAlign.center, style: style),
          ],
        ),
      ),
    );
  }
}

class _ContinueWithDivider extends StatelessWidget {
  const _ContinueWithDivider();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    // Lines stay equal on both sides; the label may wrap at large text
    // sizes instead of pushing the row past the screen edge.
    builder: (context, c) => Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        const Expanded(child: Divider(color: AppColors.border)),
        ConstrainedBox(
          constraints: BoxConstraints(maxWidth: c.maxWidth * 0.6),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Text(
              'or continue with',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: AppColors.textBody,
              ),
            ),
          ),
        ),
        const Expanded(child: Divider(color: AppColors.border)),
      ],
    ),
  );
}

/// Round provider control. The visible icon is the only content, so the
/// label is exposed to screen readers and as a long-press tooltip.
class _ProviderCircle extends StatelessWidget {
  const _ProviderCircle({
    super.key,
    required this.label,
    required this.onPressed,
    required this.child,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final Widget child;
  final bool isLoading;

  static const _size = 58.0;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      child: Material(
        color: AppColors.surface,
        shape: const CircleBorder(side: BorderSide(color: AppColors.border)),
        elevation: 3,
        shadowColor: AppColors.primaryShadowLg,
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox.square(
            dimension: _size,
            child: Center(
              child: isLoading
                  ? const SizedBox.square(
                      dimension: 22,
                      child: CircularProgressIndicator(strokeWidth: 2.5),
                    )
                  : ExcludeSemantics(child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Fashion hero displaying the owner-supplied fashion collage artwork.
/// Purely decorative: excluded from semantics.
class _FashionHero extends StatelessWidget {
  const _FashionHero();

  static const _asset = 'assets/images/auth/fashion_hero_collage.png';
  static const _aspectRatio = 819.0 / 1024.0;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Too little room for a composition: give the space back.
      if (box.maxHeight < 170) return const SizedBox.shrink();
      final maxW = box.maxWidth;
      final maxH = box.maxHeight;
      final h = maxH.clamp(0.0, maxW / _aspectRatio);
      final w = h * _aspectRatio;
      return ExcludeSemantics(
        child: Center(
          child: SizedBox(
            key: const Key('login_fashion_hero'),
            width: w,
            height: h,
            child: Image.asset(
              _asset,
              fit: BoxFit.contain,
              alignment: Alignment.center,
              filterQuality: FilterQuality.medium,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
          ),
        ),
      );
    },
  );
}
