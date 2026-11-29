import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/models/customer_profile.dart';
import '../providers/account_profile_provider.dart';

class EditProfileScreen extends ConsumerWidget {
  const EditProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(accountProfileProvider)
      .when(
        data: (profile) =>
            _ProfileForm(key: ValueKey(profile?.id), profile: profile),
        loading: () => Scaffold(
          appBar: AppBar(title: const Text('Edit Profile')),
          body: const Center(child: CircularProgressIndicator()),
        ),
        error: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('Edit Profile')),
          body: Center(
            child: TextButton(
              onPressed: () => ref.invalidate(accountProfileProvider),
              child: const Text('Profile unavailable · Retry'),
            ),
          ),
        ),
      );
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({super.key, this.profile});
  final CustomerProfile? profile;
  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name;
  late String _baseline;
  bool _allowExit = false;
  bool _asking = false;
  bool _saving = false;
  bool get _dirty => _name.text != _baseline;

  @override
  void initState() {
    super.initState();
    _baseline = widget.profile?.displayName ?? '';
    _name = TextEditingController(text: _baseline);
    _name.addListener(_refresh);
  }

  void _refresh() => setState(() {});
  @override
  void dispose() {
    _name.removeListener(_refresh);
    _name.dispose();
    super.dispose();
  }

  Future<void> _leave() async {
    if (_asking || _saving) return;
    if (_dirty) {
      _asking = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard unsaved changes?'),
          content: const Text('Your name edits have not been saved.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Keep editing'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Discard'),
            ),
          ],
        ),
      );
      _asking = false;
      if (!mounted || discard != true) return;
    }
    if (!mounted) return;
    setState(() => _allowExit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.pop();
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _saving) return;
    FocusScope.of(context).unfocus();
    final newName = _name.text.trim();
    setState(() => _saving = true);
    try {
      await ref
          .read(accountProfileProvider.notifier)
          .updateDisplayName(newName);
      if (!mounted) return;
      setState(() {
        _baseline = newName;
        _name.text = newName;
        _allowExit = true;
      });
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('Profile updated successfully')),
        );
      context.pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          SnackBar(
            content: Text('Failed to update profile: $e'),
            backgroundColor: AppColors.error,
          ),
        );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final photo = profile?.photoUrl;
    const fallback = Icon(LucideIcons.userRound, size: 30, color: Colors.white);
    InputDecoration field(String label, String hint) => InputDecoration(
      labelText: label,
      hintText: hint,
      filled: true,
      fillColor: AppColors.surface,
      hintStyle: const TextStyle(color: AppColors.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(16),
        borderSide: const BorderSide(color: AppColors.primary, width: 2),
      ),
    );
    return PopScope(
      canPop: (!_dirty || _allowExit) && !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _leave();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Back to Account',
            onPressed: _saving ? null : _leave,
            icon: const Icon(LucideIcons.chevronLeft),
          ),
          title: const Text(
            'Edit Profile',
            style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
          ),
          centerTitle: true,
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Center(
                    child: Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: AppColors.surface,
                        border: Border.all(
                          color: AppColors.lavenderBorder,
                          width: 2,
                        ),
                      ),
                      child: ClipOval(
                        child: Container(
                          width: 76,
                          height: 76,
                          color: AppColors.primary,
                          child: photo == null || photo.trim().isEmpty
                              ? fallback
                              : Image.network(
                                  photo,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => fallback,
                                ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Profile photo',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textBody, fontSize: 13),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderTint,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(
                      profile == null
                          ? 'You are currently signed out in development preview. Profile updates require an active signed-in session.'
                          : 'Your display name is shown on your profile and orders. Email and phone number are managed via verified sign-in.',
                      style: const TextStyle(
                        color: AppColors.primaryDark,
                        height: 1.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    key: const Key('profile-name'),
                    controller: _name,
                    decoration: field('Full name', 'Enter your name'),
                    textCapitalization: TextCapitalization.words,
                    textInputAction: TextInputAction.done,
                    autovalidateMode: AutovalidateMode.onUserInteraction,
                    validator: (value) {
                      final name = value?.trim() ?? '';
                      if (name.isEmpty) return 'Enter your name';
                      if (name.characters.length > 120) {
                        return 'Use 120 characters or fewer';
                      }
                      if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(name)) {
                        return 'Remove unsupported control characters';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: const Key('profile-email'),
                    initialValue: profile?.email ?? '',
                    readOnly: true,
                    keyboardType: TextInputType.emailAddress,
                    decoration: field('Email address', 'Not supplied'),
                  ),
                  const SizedBox(height: 20),
                  TextFormField(
                    key: const Key('profile-phone'),
                    initialValue: profile?.phoneNumber ?? '',
                    readOnly: true,
                    keyboardType: TextInputType.phone,
                    decoration: field('Phone number', 'Not supplied'),
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        LucideIcons.lockKeyhole,
                        size: 16,
                        color: AppColors.secondary,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Email and phone changes require a future verification flow. Photo editing is not available in this preview.',
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.5,
                            color: AppColors.textBody,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  FilledButton(
                    onPressed: (profile != null && _dirty && !_saving)
                        ? _save
                        : null,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      minimumSize: const Size(48, 52),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 16,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: _saving
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Text(
                            profile == null
                                ? 'Sign in to save'
                                : 'Save Changes',
                          ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: _saving ? null : _leave,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                    ),
                    child: const Text('Cancel'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
