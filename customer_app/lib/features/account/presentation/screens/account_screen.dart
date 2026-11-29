import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/providers/auth_provider.dart';
import '../../../orders/presentation/providers/orders_provider.dart';
import '../../../wishlist/presentation/providers/wishlist_provider.dart';
import '../providers/account_profile_provider.dart';
import '../widgets/account_components.dart';

/// WN_UI Account landing only. Profile subpages remain unavailable.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _signingOut = false;

  void _notice(String message) => ScaffoldMessenger.of(context)
    ..clearSnackBars()
    ..showSnackBar(SnackBar(content: Text(message)));

  Future<void> _logout() async {
    if (_signingOut) return;
    final repository = ref.read(authRepositoryProvider);
    if (repository.currentUser == null) {
      _notice(
        'Leaving development preview. No authenticated session was active. Local shopping data is retained.',
      );
      context.go('/login');
      return;
    }
    setState(() => _signingOut = true);
    try {
      await repository.signOut();
      if (mounted) context.go('/login');
    } catch (_) {
      if (mounted) _notice('Sign out is unavailable. Please try again.');
    } finally {
      if (mounted) setState(() => _signingOut = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(accountProfileProvider);
    final savedCount = ref.watch(wishlistProvider).length;
    final orders = ref.watch(ordersEntriesProvider(false));
    final orderCount = orders.asData?.value.length;
    AccountSettingRow row(
      IconData icon,
      String title, {
      String? subtitle,
      bool last = false,
      VoidCallback? action,
    }) => AccountSettingRow(
      icon: icon,
      title: title,
      subtitle: subtitle,
      hasBorder: !last,
      onTap:
          action ?? () => _notice('$title: coming soon. No changes were made.'),
    );
    return ColoredBox(
      color: AppColors.background,
      child: SafeArea(
        bottom: false,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.only(top: 16, bottom: 12),
              color: AppColors.background.withValues(alpha: .95),
              child: const Text(
                'Profile',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                key: const PageStorageKey('account-scroll'),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AccountProfileHeader(
                      user: ref.watch(authRepositoryProvider).currentUser,
                      profile: profile.asData?.value,
                      onEdit: () => context.push('/account/edit-profile'),
                    ),
                    if (profile.hasError)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: TextButton(
                          onPressed: () =>
                              ref.invalidate(accountProfileProvider),
                          child: const Text('Profile unavailable · Retry'),
                        ),
                      ),
                    AccountGroupCard(
                      title: 'Shopping & Activity',
                      children: [
                        row(
                          LucideIcons.shoppingBag,
                          'My Orders',
                          subtitle: orderCount == null
                              ? 'View order history'
                              : '$orderCount ${orderCount == 1 ? 'order' : 'orders'}',
                          action: () => context.go('/orders'),
                        ),
                        row(
                          LucideIcons.mapPin,
                          'Saved Addresses',
                          subtitle: 'Manage delivery locations',
                          action: () => context.push('/account/addresses'),
                        ),
                        row(
                          LucideIcons.heart,
                          'Wishlist',
                          subtitle:
                              '$savedCount ${savedCount == 1 ? 'saved item' : 'saved items'}',
                          action: () => context.push('/wishlist'),
                          last: true,
                        ),
                      ],
                    ),
                    AccountGroupCard(
                      title: 'Support & Privacy',
                      children: [
                        row(
                          LucideIcons.circleHelp,
                          'Help & Support',
                          subtitle: 'FAQs and customer support',
                          action: () => context.push('/account/help'),
                        ),
                        row(
                          LucideIcons.shieldCheck,
                          'Privacy and Account',
                          subtitle: 'Legal policies and account details',
                          action: () => context.push('/account/settings'),
                          last: true,
                        ),
                      ],
                    ),
                    Padding(
                      padding: const EdgeInsets.only(top: 16),
                      child: Center(
                        child: TextButton(
                          onPressed: _signingOut ? null : _logout,
                          style: TextButton.styleFrom(
                            foregroundColor: AccountStyle.logout,
                            minimumSize: const Size(48, 56),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 32,
                              vertical: 16,
                            ),
                            textStyle: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          child: Text(_signingOut ? 'Signing out…' : 'Log Out'),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
