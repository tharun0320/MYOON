import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../providers/profile_completion_provider.dart';

/// One-time modal dialog prompting the customer to complete their display name.
///
/// Displayed after successful authentication only when no valid display name
/// exists in public.profiles or verified auth metadata.
class ProfileCompletionDialog extends ConsumerStatefulWidget {
  const ProfileCompletionDialog({super.key});

  @override
  ConsumerState<ProfileCompletionDialog> createState() =>
      _ProfileCompletionDialogState();
}

class _ProfileCompletionDialogState
    extends ConsumerState<ProfileCompletionDialog> {
  final _formKey = GlobalKey<FormState>();
  final _nameController = TextEditingController();
  bool _saving = false;
  String? _saveError;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _maybeLater() {
    if (_saving) return;
    ref.read(profileCompletionProvider.notifier).dismissForSession();
    Navigator.of(context, rootNavigator: true).pop();
  }

  Future<void> _submit() async {
    if (_saving) return;
    setState(() => _saveError = null);

    if (!_formKey.currentState!.validate()) return;

    setState(() => _saving = true);
    try {
      await ref
          .read(profileCompletionProvider.notifier)
          .submitName(_nameController.text);
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pop();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = e is StateError
              ? e.message
              : (e is ArgumentError
                    ? e.message?.toString()
                    : 'Could not save your name. Please check your connection and retry.');
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_saving,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) {
          ref.read(profileCompletionProvider.notifier).dismissForSession();
        }
      },
      child: Dialog(
        backgroundColor: AppColors.surface, // #F8F8FC Pearl White
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: const BorderSide(color: AppColors.border, width: 1),
        ),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // 1. Welcome Tag / Title
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.lavenderTint,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: AppColors.lavender.withValues(alpha: 0.5),
                        width: 1,
                      ),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          LucideIcons.sparkles,
                          size: 14,
                          color: AppColors.primary,
                        ),
                        SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            'Welcome to MYOON!',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color:
                                  AppColors.primary, // #433B88 Blueberry Purple
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 20),

                // 2. Heading
                const Text(
                  'What should we call you?',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textPrimary, // #462A20 Chocolate Brown
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    letterSpacing: -0.3,
                  ),
                ),
                const SizedBox(height: 8),

                // 3. Description
                const Text(
                  'Add your name to personalize your MYOON experience.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AppColors.textBody,
                    fontSize: 14,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 24),

                // Error banner if save fails
                if (_saveError != null) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDE8E8),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF8B4B4)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          LucideIcons.circleAlert,
                          size: 18,
                          color: Color(0xFF9B1C1C),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _saveError!,
                            style: const TextStyle(
                              color: Color(0xFF9B1C1C),
                              fontSize: 13,
                              height: 1.4,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // 4. Input Field
                TextFormField(
                  key: const Key('profile_completion_name_field'),
                  controller: _nameController,
                  autofocus: true,
                  textCapitalization: TextCapitalization.words,
                  textInputAction: TextInputAction.done,
                  onFieldSubmitted: (_) => _submit(),
                  decoration: InputDecoration(
                    labelText: 'Your name',
                    hintText: 'Your name',
                    prefixIcon: const Icon(
                      LucideIcons.userRound,
                      size: 20,
                      color: AppColors.secondary, // #00A8A8 Turquoise
                    ),
                    filled: true,
                    fillColor: AppColors.background, // #E9EDF8 Icy Glaze
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 16,
                    ),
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
                      borderSide: const BorderSide(
                        color: AppColors.primary,
                        width: 2,
                      ),
                    ),
                    errorBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: const BorderSide(color: Color(0xFFE02424)),
                    ),
                  ),
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.isEmpty) return 'Enter your name';
                    if (trimmed.characters.length > 120) {
                      return 'Use 120 characters or fewer';
                    }
                    if (RegExp(r'[\x00-\x1F\x7F]').hasMatch(trimmed)) {
                      return 'Remove unsupported control characters';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 24),

                // 5. Primary Action: Continue
                FilledButton(
                  key: const Key('profile_completion_continue_button'),
                  onPressed: _saving ? null : _submit,
                  style: FilledButton.styleFrom(
                    backgroundColor:
                        AppColors.primary, // #433B88 Blueberry Purple
                    foregroundColor: Colors.white,
                    minimumSize: const Size(double.infinity, 50),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    elevation: 0,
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
                      : const Text(
                          'Continue',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                ),
                const SizedBox(height: 8),

                // 6. Secondary Action: Maybe later
                TextButton(
                  key: const Key('profile_completion_maybe_later_button'),
                  onPressed: _saving ? null : _maybeLater,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.slate,
                    minimumSize: const Size(double.infinity, 44),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text(
                    'Maybe later',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
