import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_motion.dart';
import '../../../addresses/domain/saved_address.dart';
import '../../../addresses/presentation/address_provider.dart';
import '../../../addresses/presentation/address_book_skeleton.dart';
import '../providers/checkout_draft_provider.dart';
import 'checkout_sections.dart';

bool _same(DeliveryAddress a, DeliveryAddress b) =>
    a.name.trim() == b.name.trim() &&
    a.phone.trim() == b.phone.trim() &&
    a.line1.trim() == b.line1.trim() &&
    a.line2.trim() == b.line2.trim() &&
    a.city.trim() == b.city.trim() &&
    a.region.trim() == b.region.trim() &&
    a.postalCode.trim() == b.postalCode.trim();

/// Home Delivery address: this app session's saved addresses first (select or
/// edit), then "Add New Address". The form opens only while adding or
/// editing, or when there is nothing saved yet. Addresses stay in this app
/// session only; nothing is verified or sent anywhere.
class CheckoutAddressSection extends ConsumerStatefulWidget {
  const CheckoutAddressSection({
    super.key,
    required this.draft,
    required this.onUpdate,
    required this.onChoose,
  });

  final CheckoutDraft draft;

  /// Typing into the form (no revision change).
  final ValueChanged<DeliveryAddress> onUpdate;

  /// Explicit selection of a complete address snapshot.
  final void Function(DeliveryAddress address, {String? savedAddressId})
  onChoose;

  @override
  ConsumerState<CheckoutAddressSection> createState() =>
      _CheckoutAddressSectionState();
}

class _CheckoutAddressSectionState
    extends ConsumerState<CheckoutAddressSection> {
  bool _autoSelectionPending = false;
  bool _adding = false;
  String? _editingId;
  AddressType _editingType = AddressType.home;
  DeliveryAddress? _restore;
  String? _restoreId;
  int _formSession = 0;
  bool _showErrors = false;
  bool _saving = false;
  String? _saveError;

  void _openNew() {
    _restore = widget.draft.address;
    _restoreId = widget.draft.savedAddressId;
    widget.onUpdate(const DeliveryAddress());
    setState(() {
      _adding = true;
      _editingId = null;
      _editingType = AddressType.home;
      _formSession++;
      _showErrors = false;
      _saveError = null;
    });
  }

  void _openEdit(SavedAddress entry) {
    _restore = widget.draft.address;
    _restoreId = widget.draft.savedAddressId;
    widget.onUpdate(entry.address);
    setState(() {
      _adding = false;
      _editingId = entry.id;
      _editingType = entry.type;
      _formSession++;
      _showErrors = false;
      _saveError = null;
    });
  }

  void _close() => setState(() {
    _adding = false;
    _editingId = null;
    _showErrors = false;
    _saveError = null;
    _formSession++;
  });

  void _cancel() {
    final previous = _restore ?? const DeliveryAddress();
    previous.errors.isEmpty
        ? widget.onChoose(previous, savedAddressId: _restoreId)
        : widget.onUpdate(previous);
    _close();
  }

  Future<void> _save() async {
    final address = widget.draft.address;
    if (address.errors.isNotEmpty) {
      setState(() => _showErrors = true);
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      final beforeIds =
          ref
              .read(addressBookProvider)
              .value
              ?.addresses
              .map((e) => e.id)
              .toSet() ??
          <String>{};
      await ref
          .read(addressBookProvider.notifier)
          .save(address, _editingType, id: _editingId);
      if (!mounted) return;
      final book = ref.read(addressBookProvider);
      if (book.isLoading || book.hasError) {
        throw StateError('Address unavailable');
      }
      final candidates =
          book.value?.addresses
              .where(
                (e) => _editingId == null
                    ? !beforeIds.contains(e.id)
                    : e.id == _editingId,
              )
              .toList() ??
          <SavedAddress>[];
      if (candidates.length != 1) {
        throw StateError('Address identity unavailable');
      }
      final saved = candidates.single;
      widget.onChoose(saved.address, savedAddressId: saved.id);
      _saving = false;
      _close();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _saveError = 'This address could not be saved. Try again.';
      });
    }
  }

  Future<void> _default(String id) async {
    try {
      await ref.read(addressBookProvider.notifier).setDefault(id);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Could not update default address. Try again.'),
          ),
        );
      }
    }
  }

  Future<void> _delete(SavedAddress entry) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete address?'),
        content: const Text('Remove this saved address?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await ref.read(addressBookProvider.notifier).delete(entry.id);
      if (mounted && widget.draft.savedAddressId == entry.id) {
        widget.onUpdate(const DeliveryAddress());
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Could not delete address. Try again.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final book = ref.watch(addressBookProvider);
    final persistent = ref.watch(addressPersistenceActiveProvider);
    if (book.isLoading && !book.hasValue) return const AddressBookSkeleton();
    if (book.hasError && !book.hasValue) {
      return CheckoutCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Saved addresses could not load.',
              style: TextStyle(color: AppColors.textBody),
            ),
            TextButton(
              key: const Key('checkout-address-retry'),
              onPressed: () => ref.invalidate(addressBookProvider),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }
    final saved = book.value?.addresses ?? const <SavedAddress>[];
    final loaded = book.hasValue || book.hasError;
    final draft = widget.draft;
    final formOpen = _adding || _editingId != null || (loaded && saved.isEmpty);
    final valid = saved.where((entry) => entry.address.errors.isEmpty).toList();
    if (!formOpen &&
        valid.length == 1 &&
        draft.address.errors.isNotEmpty &&
        !_autoSelectionPending) {
      _autoSelectionPending = true;
      final candidate = valid.single;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _autoSelectionPending = false;
        if (mounted &&
            !_adding &&
            _editingId == null &&
            widget.draft.address.errors.isNotEmpty) {
          final current = ref.read(addressBookProvider);
          if (!current.isLoading &&
              !current.hasError &&
              current.value?.addresses.any(
                    (e) =>
                        e.id == candidate.id &&
                        _same(e.address, candidate.address),
                  ) ==
                  true) {
            widget.onChoose(candidate.address, savedAddressId: candidate.id);
          }
        }
      });
    }
    final hasSelection =
        !formOpen &&
        saved.any(
          (entry) =>
              entry.id == draft.savedAddressId &&
              _same(entry.address, draft.address),
        );
    return CheckoutResize(
      alignment: Alignment.topCenter,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (book.hasError)
            const Padding(
              padding: EdgeInsets.only(bottom: 8, left: 4),
              child: Text(
                'Saved addresses could not load. You can still add an address.',
                style: TextStyle(fontSize: 12, color: AppColors.textBody),
              ),
            ),
          for (final entry in saved) ...[
            _SavedAddressCard(
              key: Key('checkout-saved-address-${entry.id}'),
              entry: entry,
              selected:
                  !formOpen &&
                  entry.id == draft.savedAddressId &&
                  _same(entry.address, draft.address),
              editing: _editingId == entry.id,
              enabled: !formOpen,
              onSelect: () =>
                  widget.onChoose(entry.address, savedAddressId: entry.id),
              onEdit: formOpen ? null : () => _openEdit(entry),
              isDefault: book.value?.defaultId == entry.id,
              onDefault: formOpen ? null : () => _default(entry.id),
              onDelete: formOpen ? null : () => _delete(entry),
            ),
            const SizedBox(height: 8),
          ],
          if (!formOpen && loaded)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                key: const Key('checkout-address-add'),
                onPressed: _openNew,
                style: TextButton.styleFrom(
                  foregroundColor: AppColors.primary,
                  minimumSize: const Size(48, 48),
                  textStyle: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                icon: const Icon(
                  LucideIcons.plus,
                  size: 18,
                  color: AppColors.secondary,
                ),
                label: const Text('Add New Address'),
              ),
            ),
          if (formOpen)
            _AddressForm(
              key: ValueKey((
                'checkout-address-form',
                draft.addressSelectionRevision,
                _formSession,
              )),
              title: _editingId != null ? 'Edit address' : 'New address',
              address: draft.address,
              persistent: persistent,
              showErrors: draft.attempted || _showErrors,
              onChanged: widget.onUpdate,
              canCancel: saved.isNotEmpty || _editingId != null,
              saving: _saving,
              saveLabel: _editingId != null ? 'Save changes' : 'Save address',
              saveError: _saveError,
              type: _editingType,
              onTypeChanged: (type) => setState(() => _editingType = type),
              onCancel: _cancel,
              onSave: _save,
            ),
          if (draft.attempted && !formOpen && !hasSelection)
            const CheckoutValidationText(
              'Select a delivery address or add a new one',
              key: Key('checkout-address-required'),
            ),
        ],
      ),
    );
  }
}

class _SavedAddressCard extends StatelessWidget {
  const _SavedAddressCard({
    super.key,
    required this.entry,
    required this.selected,
    required this.editing,
    required this.enabled,
    required this.onSelect,
    required this.onEdit,
    required this.isDefault,
    required this.onDefault,
    required this.onDelete,
  });
  final SavedAddress entry;
  final bool selected, editing, enabled;
  final VoidCallback onSelect;
  final VoidCallback? onEdit, onDefault, onDelete;
  final bool isDefault;

  @override
  Widget build(BuildContext context) {
    final a = entry.address;
    final line = [
      a.line1.trim(),
      a.line2.trim(),
      a.city.trim(),
      '${a.region.trim()} ${a.postalCode.trim()}'.trim(),
    ].where((part) => part.isNotEmpty).join(', ');
    final duration = AppMotion.of(context);
    return AnimatedOpacity(
      duration: duration,
      opacity: enabled || editing ? 1 : .5,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: enabled ? onSelect : null,
          borderRadius: BorderRadius.circular(16),
          child: AnimatedContainer(
            duration: duration,
            curve: AppMotion.curve,
            padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
            decoration: BoxDecoration(
              color: selected ? AppColors.lavenderTint : AppColors.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: selected || editing
                    ? AppColors.primary
                    : AppColors.border,
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Semantics(
                    inMutuallyExclusiveGroup: true,
                    selected: selected,
                    button: true,
                    label: 'Deliver to ${a.name.trim()}, $line',
                    child: CheckoutRadio(selected: selected),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: ExcludeSemantics(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (isDefault)
                          const Text(
                            'Default',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppColors.primary,
                            ),
                          ),
                        Text(
                          a.name.trim(),
                          style: const TextStyle(
                            fontSize: 14,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          line,
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.textBody,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          a.phone.trim(),
                          style: const TextStyle(
                            fontSize: 12,
                            height: 1.4,
                            color: AppColors.textBody,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                IconButton(
                  key: Key('checkout-address-edit-${entry.id}'),
                  tooltip: 'Edit address for ${a.name.trim()}',
                  onPressed: onEdit,
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(
                    LucideIcons.pencil,
                    size: 17,
                    color: AppColors.secondary,
                  ),
                ),
                PopupMenuButton<String>(
                  key: Key('checkout-address-options-${entry.id}'),
                  tooltip: 'Address options',
                  enabled: enabled,
                  icon: const Icon(
                    LucideIcons.ellipsisVertical,
                    size: 18,
                    color: AppColors.secondary,
                  ),
                  onSelected: (value) =>
                      value == 'delete' ? onDelete?.call() : onDefault?.call(),
                  itemBuilder: (_) => [
                    if (!isDefault)
                      const PopupMenuItem(
                        value: 'default',
                        child: Text('Set as Default'),
                      ),
                    const PopupMenuItem(
                      value: 'delete',
                      child: Text('Delete address'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _AddressForm extends StatelessWidget {
  const _AddressForm({
    super.key,
    required this.title,
    required this.address,
    required this.persistent,
    required this.showErrors,
    required this.onChanged,
    required this.canCancel,
    required this.saving,
    required this.saveLabel,
    required this.saveError,
    required this.type,
    required this.onTypeChanged,
    required this.onCancel,
    required this.onSave,
  });
  final String title;
  final DeliveryAddress address;
  final bool showErrors, canCancel, saving;
  final bool persistent;
  final ValueChanged<DeliveryAddress> onChanged;
  final String saveLabel;
  final String? saveError;
  final AddressType type;
  final ValueChanged<AddressType> onTypeChanged;
  final VoidCallback onCancel;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final errors = showErrors ? address.errors : const <String, String>{};
    Widget field(
      String key,
      String label,
      String value,
      ValueChanged<String> update, {
      required String hint,
      TextInputType? keyboard,
      bool last = false,
    }) => Padding(
      padding: EdgeInsets.only(bottom: last ? 0 : 12),
      child: TextFormField(
        key: Key('checkout-address-$key'),
        initialValue: value,
        onChanged: update,
        keyboardType: keyboard,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        style: const TextStyle(
          fontSize: 14,
          height: 1.5,
          color: AppColors.textPrimary,
        ),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          floatingLabelBehavior: FloatingLabelBehavior.always,
          labelStyle: const TextStyle(color: AppColors.textSecondary),
          floatingLabelStyle: WidgetStateTextStyle.resolveWith(
            (states) => TextStyle(
              color: states.contains(WidgetState.focused)
                  ? AppColors.primaryDark
                  : AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          hintStyle: const TextStyle(
            color: AppColors.textMuted,
            fontWeight: FontWeight.w400,
          ),
          errorText: errors[key],
          errorMaxLines: 3,
          filled: true,
          fillColor: AppColors.background,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.border),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(color: AppColors.primary, width: 1.6),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 15,
          ),
        ),
      ),
    );
    return CheckoutCard(
      key: const Key('checkout-address-form'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 15,
              height: 1.3,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            persistent
                ? 'Saved to your account · delivery availability is not confirmed'
                : 'Saved for this app session only · not verified',
            style: TextStyle(
              fontSize: 11,
              height: 1.4,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 14),
          field(
            'name',
            'Contact name',
            address.name,
            (v) => onChanged(address.copyWith(name: v)),
            hint: 'Full name',
          ),
          field(
            'phone',
            'Mobile number',
            address.phone,
            (v) => onChanged(address.copyWith(phone: v)),
            hint: '10-digit mobile number',
            keyboard: TextInputType.phone,
          ),
          field(
            'line1',
            'Street address',
            address.line1,
            (v) => onChanged(address.copyWith(line1: v)),
            hint: 'House number, street and area',
          ),
          field(
            'line2',
            'Address line 2 (optional)',
            address.line2,
            (v) => onChanged(address.copyWith(line2: v)),
            hint: 'Apartment, floor or landmark (optional)',
          ),
          field(
            'city',
            'City',
            address.city,
            (v) => onChanged(address.copyWith(city: v)),
            hint: 'City',
          ),
          field(
            'region',
            'State',
            address.region,
            (v) => onChanged(address.copyWith(region: v)),
            hint: 'State',
          ),
          field(
            'postalCode',
            'PIN code',
            address.postalCode,
            (v) => onChanged(address.copyWith(postalCode: v)),
            hint: '6-digit PIN code',
            keyboard: TextInputType.number,
            last: true,
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: [
              for (final option in AddressType.values)
                ChoiceChip(
                  label: Text(switch (option) {
                    AddressType.home => 'Home',
                    AddressType.work => 'Work',
                    AddressType.other => 'Other',
                  }),
                  selected: type == option,
                  onSelected: saving ? null : (_) => onTypeChanged(option),
                ),
            ],
          ),
          if (saveError != null) CheckoutValidationText(saveError!),
          const SizedBox(height: 12),
          Wrap(
            alignment: WrapAlignment.end,
            spacing: 8,
            runSpacing: 4,
            children: [
              if (canCancel)
                TextButton(
                  key: const Key('checkout-address-cancel'),
                  onPressed: saving ? null : onCancel,
                  style: TextButton.styleFrom(
                    foregroundColor: AppColors.textSecondary,
                    minimumSize: const Size(64, 48),
                  ),
                  child: const Text('Cancel'),
                ),
              FilledButton(
                key: const Key('checkout-address-save'),
                onPressed: saving ? null : onSave,
                style: FilledButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size(64, 48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                child: Text(saveLabel),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
