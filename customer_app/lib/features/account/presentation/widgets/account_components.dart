import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/press_effect.dart';
import '../../../auth/domain/models/auth_user.dart';
import '../../domain/models/customer_profile.dart';

// Exact AccountScreen.jsx surface/icon tones, scoped to this source component.
abstract final class AccountStyle {
  static const iconSurface = AppColors.lavenderTint;
  static const divider = AppColors.surfaceSubtle;
  static const chevron = AppColors.borderStrong;
  static const logout = AppColors.error;
}

class AccountProfileHeader extends StatelessWidget {
  const AccountProfileHeader({
    super.key,
    this.user,
    this.profile,
    required this.onEdit,
  });
  final AuthUser? user;
  final CustomerProfile? profile;
  final VoidCallback onEdit;

  static String? supplied(String? value) =>
      value == null || value.trim().isEmpty ? null : value.trim();

  @override
  Widget build(BuildContext context) {
    final effectiveUser = profile?.toAuthUser() ?? user;
    final name = supplied(effectiveUser?.displayName);
    final phone = supplied(effectiveUser?.phoneNumber);
    final email = supplied(effectiveUser?.email);
    final photo = supplied(effectiveUser?.photoUrl);
    final initials = name
        ?.split(RegExp(r'\s+'))
        .take(2)
        .map((word) => word.characters.first.toUpperCase())
        .join();
    final fallback = initials == null
        ? const Icon(LucideIcons.userRound, color: Colors.white, size: 30)
        : Text(
            initials,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          );
    final reduced = MediaQuery.disableAnimationsOf(context);
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: reduced ? 1 : 0, end: 1),
      duration: reduced ? Duration.zero : const Duration(milliseconds: 250),
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, 4 * (1 - value)),
          child: child,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.only(top: 8, bottom: 32),
        child: Column(
          children: [
            SizedBox(
              height: 96,
              width: 132,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 120,
                    height: 120,
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        colors: [
                          AppColors.primary.withValues(alpha: .08),
                          AppColors.primary.withValues(alpha: 0),
                        ],
                        stops: const [0, .7],
                      ),
                    ),
                  ),
                  Container(
                    width: 88,
                    height: 88,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: AppColors.primary.withValues(alpha: .15),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: .06),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surface,
                      ),
                      child: ClipOval(
                        child: ColoredBox(
                          color: AppColors.primary,
                          child: Center(
                            child: photo == null
                                ? fallback
                                : Image.network(
                                    photo,
                                    width: 76,
                                    height: 76,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, _, _) => fallback,
                                  ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 4),
            Text(
              name ?? (effectiveUser == null ? 'Signed out' : 'Customer'),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            for (final contact in [?phone, ?email])
              Text(
                contact,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
              ),
            if (phone == null && email == null)
              Text(
                effectiveUser == null
                    ? 'No authenticated profile'
                    : 'No contact details supplied',
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: AppColors.textBody,
                ),
              ),
            const SizedBox(height: 10),
            if (effectiveUser == null) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: AccountStyle.iconSurface,
                  borderRadius: BorderRadius.circular(99),
                  border: Border.all(color: AppColors.lavenderBorder),
                ),
                child: const Text(
                  'Development preview · Signed out',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
              const SizedBox(height: 16),
            ],
            TextButton(
              onPressed: onEdit,
              style: TextButton.styleFrom(
                foregroundColor: AppColors.primaryDark,
                minimumSize: const Size(48, 48),
                textStyle: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
              child: const Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: Text('Edit Profile')),
                  SizedBox(width: 6),
                  Icon(LucideIcons.pencil, size: 14),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AccountGroupCard extends StatelessWidget {
  const AccountGroupCard({
    super.key,
    required this.title,
    required this.children,
  });
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 24),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 16, bottom: 10),
          child: Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: AppColors.textBody,
            ),
          ),
        ),
        Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(20),
            boxShadow: [
              BoxShadow(
                color: AppColors.textPrimary.withValues(alpha: .03),
                blurRadius: 12,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ],
    ),
  );
}

class AccountSettingRow extends StatefulWidget {
  const AccountSettingRow({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
    this.hasBorder = true,
  });
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final bool hasBorder;

  @override
  State<AccountSettingRow> createState() => _AccountSettingRowState();
}

class _AccountSettingRowState extends State<AccountSettingRow> {
  final _focus = FocusNode();
  bool _showFocus = false;
  IconData get icon => widget.icon;
  String get title => widget.title;
  String? get subtitle => widget.subtitle;
  VoidCallback get onTap => widget.onTap;
  bool get hasBorder => widget.hasBorder;

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    focusable: true,
    focused: _focus.hasFocus,
    onFocus: _focus.requestFocus,
    label: subtitle == null ? title : '$title, $subtitle',
    onTap: onTap,
    child: FocusableActionDetector(
      focusNode: _focus,
      onFocusChange: (_) => setState(() {}),
      onShowFocusHighlight: (value) => setState(() => _showFocus = value),
      shortcuts: const {
        SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
        SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
      },
      actions: {
        ActivateIntent: CallbackAction<ActivateIntent>(
          onInvoke: (_) {
            onTap();
            return null;
          },
        ),
      },
      child: PressEffect(
        onTap: onTap,
        scale: .98,
        child: ExcludeSemantics(
          child: Container(
            constraints: const BoxConstraints(minHeight: 60),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: _showFocus ? AppColors.lavenderTint : null,
              border: hasBorder
                  ? const Border(
                      bottom: BorderSide(color: AccountStyle.divider),
                    )
                  : null,
            ),
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: AccountStyle.iconSurface,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: AppColors.secondary),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          height: 1.4,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          subtitle!,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            fontWeight: FontWeight.w500,
                            color: AppColors.textBody,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  LucideIcons.chevronRight,
                  size: 16,
                  color: AccountStyle.chevron,
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
