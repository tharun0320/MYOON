import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../account/presentation/widgets/account_components.dart';

class HelpSupportScreen extends StatelessWidget {
  const HelpSupportScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      title: const Text(
        'Help & Support',
        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
      ),
      leading: IconButton(
        tooltip: 'Back',
        icon: const Icon(LucideIcons.chevronLeft),
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/account'),
      ),
    ),
    body: ListView(
      key: const PageStorageKey('help-support-scroll'),
      padding: const EdgeInsets.all(20),
      children: [
        const AccountGroupCard(
          title: 'Frequently asked questions',
          children: [
            _Faq(
              id: 'boutiques',
              question: 'Can I shop from multiple boutiques?',
              answer: 'Yes. Items from different boutiques are kept in separate carts. Selecting another boutique lets you view its saved cart for this app session.',
            ),
            _Faq(
              id: 'checkout',
              question: 'Can I check out from multiple boutiques together?',
              answer: 'Each checkout is for one boutique only. Other boutique carts stay separate.',
            ),
            _Faq(
              id: 'location',
              question: 'Is my shopping area my delivery address?',
              answer: 'No. Your shopping area and saved delivery addresses are separate. Preview area choices do not confirm delivery coverage.',
            ),
            _Faq(
              id: 'preview',
              question: 'Does this preview place real orders?',
              answer: 'No. Checkout is a frontend preview. Payments and order submission are not connected.',
              last: true,
            ),
          ],
        ),
        AccountGroupCard(
          title: 'Contact Support',
          children: [
            if (AppConfig.supportEmail.isNotEmpty)
              AccountSettingRow(
                icon: LucideIcons.mail,
                title: 'Email Customer Support',
                subtitle: AppConfig.supportEmail,
                hasBorder: false,
                onTap: () => showDialog<void>(
                  context: context,
                  builder: (context) => AlertDialog(
                    title: const Text('Contact Customer Support'),
                    content: Text(
                      'You can email our customer support team at:\n\n${AppConfig.supportEmail}\n\nOur team typically responds within 24 hours during business days.',
                    ),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.of(context).pop(),
                        child: const Text('Close'),
                      ),
                    ],
                  ),
                ),
              )
            else
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      children: [
                        Icon(
                          LucideIcons.circleHelp,
                          color: AppColors.secondary,
                          size: 20,
                        ),
                        SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Support contact unavailable',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    const Text(
                      'No verified support email or phone number is configured. Contact support is not available in this build.',
                      style: TextStyle(
                        fontSize: 13,
                        height: 1.5,
                        color: AppColors.textBody,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.lavenderTint,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Text(
                        'Launch blocker · A verified support contact must be configured before customer launch.',
                        style: TextStyle(
                          fontSize: 12,
                          height: 1.5,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
        AccountGroupCard(
          title: 'Your orders',
          children: [
            AccountSettingRow(
              icon: LucideIcons.shoppingBag,
              title: 'My Orders',
              subtitle: 'View existing order history',
              hasBorder: false,
              onTap: () => context.go('/orders'),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Faq extends StatelessWidget {
  const _Faq({
    required this.id,
    required this.question,
    required this.answer,
    this.last = false,
  });
  final String id, question, answer;
  final bool last;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      border: last
          ? null
          : const Border(bottom: BorderSide(color: AccountStyle.divider)),
    ),
    child: ExpansionTile(
      key: PageStorageKey('help-faq-$id'),
      tilePadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      shape: const Border(),
      collapsedShape: const Border(),
      iconColor: AppColors.primary,
      collapsedIconColor: AppColors.textMuted,
      title: Text(
        question,
        style: const TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          color: AppColors.textPrimary,
        ),
      ),
      children: [
        Text(
          answer,
          style: const TextStyle(
            fontSize: 13,
            height: 1.5,
            color: AppColors.textBody,
          ),
        ),
      ],
    ),
  );
}
