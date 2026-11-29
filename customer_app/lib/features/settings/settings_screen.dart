import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../account/presentation/widgets/account_components.dart';

/// Privacy and Account landing for policies, profile settings, and data retention rules.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  void _information(BuildContext context, String title, String message) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(message)),
        actions: [
          TextButton(
            onPressed: () => context.pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showDeletionInfo(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Account Deletion & Data Retention'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Under Indian commercial and taxation regulations, financial transaction records and completed order invoices must be retained for statutory compliance (up to 7 years).',
                style: TextStyle(height: 1.5),
              ),
              SizedBox(height: 12),
              Text(
                'Personal information such as your delivery addresses and profile details can be removed upon closing your account. To protect customer privacy and prevent accidental account loss, account closure requires a verified support request.',
                style: TextStyle(height: 1.5),
              ),
              SizedBox(height: 12),
              Text(
                'In-app self-service deletion is not yet available in this preview version. To close your account, please reach out to customer support.',
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: AppColors.primaryDark,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => context.pop(),
            child: const Text('Understood'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final termsSubtitle = AppConfig.termsUrl.isNotEmpty
        ? AppConfig.termsUrl
        : 'Provided upon official launch';
    final privacySubtitle = AppConfig.privacyUrl.isNotEmpty
        ? AppConfig.privacyUrl
        : 'Provided upon official launch';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: AppColors.background,
        surfaceTintColor: Colors.transparent,
        title: const Text(
          'Privacy and Account',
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
        key: const PageStorageKey('settings'),
        padding: const EdgeInsets.all(20),
        children: [
          AccountGroupCard(
            title: 'Legal & Policies',
            children: [
              AccountSettingRow(
                icon: LucideIcons.fileText,
                title: 'Terms of Service',
                subtitle: termsSubtitle,
                onTap: () => _information(
                  context,
                  'Terms of Service',
                  AppConfig.termsUrl.isNotEmpty
                      ? 'Official Terms of Service location:\n\n${AppConfig.termsUrl}\n\nBy using ${AppConfig.appName}, you agree to our standard customer terms and conditions.'
                      : 'The official Terms of Service document will be published prior to commercial launch.\n\nBy using this preview build of ${AppConfig.appName}, you agree to standard customer service guidelines.',
                ),
              ),
              AccountSettingRow(
                icon: LucideIcons.shieldCheck,
                title: 'Privacy Policy',
                subtitle: privacySubtitle,
                onTap: () => _information(
                  context,
                  'Privacy Policy',
                  AppConfig.privacyUrl.isNotEmpty
                      ? 'Official Privacy Policy location:\n\n${AppConfig.privacyUrl}\n\nWe protect customer data using strict access controls and do not sell your personal information.'
                      : 'The official Privacy Policy document will be published prior to commercial launch.\n\nWe protect customer data using strict access controls and do not sell your personal information.',
                ),
              ),
              AccountSettingRow(
                icon: LucideIcons.lock,
                title: 'Data Privacy & Protection',
                subtitle: 'How your account information is secured',
                hasBorder: false,
                onTap: () => _information(
                  context,
                  'Data Privacy & Protection',
                  'Your personal information and customer profile are encrypted and protected by strict account isolation. Only your authenticated sign-in can view or update your details, and we do not sell your personal data.',
                ),
              ),
            ],
          ),
          AccountGroupCard(
            title: 'Account Management',
            children: [
              AccountSettingRow(
                icon: LucideIcons.userRound,
                title: 'Manage Profile',
                subtitle: 'Update display name and view verified details',
                onTap: () => context.push('/account/edit-profile'),
              ),
              AccountSettingRow(
                icon: LucideIcons.trash2,
                title: 'Account Deletion & Data Rights',
                subtitle: 'Account closure and retention rules',
                hasBorder: false,
                onTap: () => _showDeletionInfo(context),
              ),
            ],
          ),
          AccountGroupCard(
            title: 'About ${AppConfig.appName}',
            children: [
              AccountSettingRow(
                icon: LucideIcons.info,
                title: 'App Information',
                subtitle: '${AppConfig.appName} Customer App · V1',
                hasBorder: false,
                onTap: () => _information(
                  context,
                  'About ${AppConfig.appName}',
                  '${AppConfig.appName} Customer App V1.\n\nCrafted with Flutter & Supabase.\nDesigned for Chennai boutiques and fashion delivery.',
                ),
              ),
            ],
          ),
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
            child: Text(
              'Your personal information is securely encrypted and protected. For questions or support, visit Help & Support.',
              style: TextStyle(
                color: AppColors.textBody,
                fontSize: 12,
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
