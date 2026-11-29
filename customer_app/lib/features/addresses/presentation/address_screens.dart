import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../../../core/theme/app_colors.dart';
import '../domain/saved_address.dart';
import 'address_provider.dart';
import 'address_book_skeleton.dart';

const _persistentNote =
    'Saved to your account · address details do not confirm delivery availability.';

const _sessionNote =
    'Session preview only · addresses are not verified or saved to an online account. They are lost when the app restarts.';

final _addressActionStyle = FilledButton.styleFrom(
  backgroundColor: AppColors.primary,
  foregroundColor: AppColors.surface,
  minimumSize: const Size(48, 52),
  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
);

class SavedAddressesScreen extends ConsumerWidget {
  const SavedAddressesScreen({super.key, this.selecting = false});
  final bool selecting;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    backgroundColor: AppColors.background,
    appBar: AppBar(
      backgroundColor: AppColors.background,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 20,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
      title: Text(selecting ? 'Choose Saved Address' : 'Saved Addresses'),
      leading: IconButton(
        tooltip: 'Back',
        onPressed: () =>
            context.canPop() ? context.pop() : context.go('/account'),
        icon: const Icon(LucideIcons.chevronLeft),
      ),
    ),
    body: ref
        .watch(addressBookProvider)
        .when(
          loading: () => const AddressBookSkeleton(),
          error: (_, _) => Center(
            child: TextButton(
              onPressed: () => ref.invalidate(addressBookProvider),
              child: const Text('Addresses unavailable · Retry'),
            ),
          ),
          data: (book) => ListView(
            padding: const EdgeInsets.all(20),
            children: [
              _PreviewNote(
                persistent: ref.watch(addressPersistenceActiveProvider),
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                style: _addressActionStyle,
                onPressed: () => context.push('/account/addresses/new'),
                icon: const Icon(LucideIcons.plus, size: 18),
                label: const Text('Add New Address'),
              ),
              const SizedBox(height: 20),
              if (book.addresses.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 40),
                  child: Column(
                    children: [
                      Icon(
                        LucideIcons.mapPin,
                        size: 40,
                        color: AppColors.secondary,
                      ),
                      SizedBox(height: 16),
                      Text(
                        'No saved addresses',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      SizedBox(height: 8),
                      Text(
                        ref.watch(addressPersistenceActiveProvider)
                            ? 'Add a delivery address to your account.'
                            : 'Add an address to use during this preview session.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textBody),
                      ),
                    ],
                  ),
                ),
              for (final entry in book.addresses)
                Padding(
                  padding: const EdgeInsets.only(bottom: 16),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: entry.id == book.defaultId
                            ? AppColors.primary
                            : AppColors.border,
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            const Icon(
                              LucideIcons.mapPin,
                              color: AppColors.secondary,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                entry.type.name.toUpperCase(),
                                style: const TextStyle(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (entry.id == book.defaultId)
                              const Flexible(
                                child: Text(
                                  'Default',
                                  style: TextStyle(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Text(
                          entry.address.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          '${entry.address.line1}${entry.address.line2.isEmpty ? '' : '\n${entry.address.line2}'}\n${entry.address.city}, ${entry.address.region} ${entry.address.postalCode}\n${entry.address.phone}',
                          style: const TextStyle(
                            color: AppColors.textBody,
                            height: 1.6,
                          ),
                        ),
                        const SizedBox(height: 12),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            if (selecting)
                              FilledButton(
                                style: _addressActionStyle,
                                onPressed: () =>
                                    context.pop<DeliveryAddress>(entry.address),
                                child: const Text('Use this address'),
                              ),
                            TextButton(
                              onPressed: () => context.push(
                                '/account/addresses/${entry.id}/edit',
                              ),
                              child: const Text('Edit'),
                            ),
                            if (entry.id != book.defaultId)
                              TextButton(
                                onPressed: () async {
                                  try {
                                    await ref
                                        .read(addressBookProvider.notifier)
                                        .setDefault(entry.id);
                                  } catch (_) {
                                    if (context.mounted) _error(context);
                                  }
                                },
                                child: const Text('Set as Default'),
                              ),
                            TextButton(
                              onPressed: () async {
                                final confirmed = await showDialog<bool>(
                                  context: context,
                                  builder: (context) => AlertDialog(
                                    title: const Text('Delete address?'),
                                    content: Text(
                                      ref.read(addressPersistenceActiveProvider)
                                          ? 'This removes the saved address from your account.'
                                          : 'This removes the address from this preview session.',
                                    ),
                                    actions: [
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () =>
                                            Navigator.pop(context, true),
                                        child: const Text('Delete'),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirmed != true || !context.mounted) {
                                  return;
                                }
                                try {
                                  await ref
                                      .read(addressBookProvider.notifier)
                                      .delete(entry.id);
                                } catch (_) {
                                  if (context.mounted) _error(context);
                                }
                              },
                              child: const Text(
                                'Delete',
                                style: TextStyle(color: AppColors.primaryDark),
                              ),
                            ),
                          ],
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

void _error(BuildContext context) => ScaffoldMessenger.of(context).showSnackBar(
  const SnackBar(
    content: Text('Could not update addresses. Please try again.'),
  ),
);

class _PreviewNote extends StatelessWidget {
  const _PreviewNote({required this.persistent});
  final bool persistent;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.lavenderTint,
      borderRadius: BorderRadius.circular(16),
    ),
    child: Text(
      persistent ? _persistentNote : _sessionNote,
      style: const TextStyle(color: AppColors.primaryDark, height: 1.5),
    ),
  );
}

class AddressEditorScreen extends ConsumerWidget {
  const AddressEditorScreen({super.key, this.id});
  final String? id;
  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(addressBookProvider)
      .when(
        loading: () =>
            const Scaffold(body: Center(child: CircularProgressIndicator())),
        error: (_, _) => Scaffold(
          appBar: AppBar(title: const Text('Address unavailable')),
          body: Center(
            child: TextButton(
              onPressed: () => ref.invalidate(addressBookProvider),
              child: const Text('Retry'),
            ),
          ),
        ),
        data: (book) {
          final entry = book.addresses
              .where((entry) => entry.id == id)
              .firstOrNull;
          if (id != null && entry == null) {
            return Scaffold(
              appBar: AppBar(title: const Text('Address not found')),
              body: const Center(child: Text('This address no longer exists.')),
            );
          }
          return _AddressEditor(key: ValueKey(id), entry: entry);
        },
      );
}

class _AddressEditor extends ConsumerStatefulWidget {
  const _AddressEditor({super.key, this.entry});
  final SavedAddress? entry;
  @override
  ConsumerState<_AddressEditor> createState() => _AddressEditorState();
}

class _AddressEditorState extends ConsumerState<_AddressEditor> {
  final _form = GlobalKey<FormState>();
  late final List<TextEditingController> _fields;
  late AddressType _type;
  bool _busy = false, _exit = false, _asking = false;
  List<String> values(DeliveryAddress a) => [
    a.name,
    a.phone,
    a.line1,
    a.city,
    a.region,
    a.postalCode,
    a.line2,
  ];
  bool get _dirty =>
      _type != (widget.entry?.type ?? AddressType.home) ||
      List.generate(
        7,
        (i) =>
            _fields[i].text !=
            values(widget.entry?.address ?? const DeliveryAddress())[i],
      ).any((value) => value);
  DeliveryAddress get _address => DeliveryAddress(
    name: _fields[0].text.trim(),
    phone: _fields[1].text.trim(),
    line1: _fields[2].text.trim(),
    city: _fields[3].text.trim(),
    region: _fields[4].text.trim(),
    postalCode: _fields[5].text.trim(),
    line2: _fields[6].text.trim(),
  );
  void _changed() => setState(() {});
  @override
  void initState() {
    super.initState();
    _type = widget.entry?.type ?? AddressType.home;
    _fields = values(widget.entry?.address ?? const DeliveryAddress())
        .map(
          (value) => TextEditingController(text: value)..addListener(_changed),
        )
        .toList();
  }

  @override
  void dispose() {
    for (final field in _fields) {
      field.removeListener(_changed);
      field.dispose();
    }
    super.dispose();
  }

  Future<void> _back() async {
    if (_busy || _asking) return;
    if (_dirty) {
      _asking = true;
      final discard = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Discard address changes?'),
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
    _close();
  }

  void _close() {
    setState(() => _exit = true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/account/addresses');
        }
      }
    });
  }

  Future<void> _save() async {
    if (!_form.currentState!.validate() || _busy) return;
    setState(() => _busy = true);
    try {
      await ref
          .read(addressBookProvider.notifier)
          .save(_address, _type, id: widget.entry?.id);
      if (mounted) _close();
    } catch (_) {
      if (mounted) {
        setState(() => _busy = false);
        _error(context);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    const labels = [
      'Full name',
      'Mobile number',
      'House, building, street or area',
      'City',
      'State',
      'PIN code',
      'Address line 2 (optional)',
    ];
    const keys = [
      'name',
      'phone',
      'line1',
      'city',
      'region',
      'postalCode',
      'line2',
    ];
    return PopScope(
      canPop: _exit || (!_dirty && !_busy),
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _back();
      },
      child: Scaffold(
        backgroundColor: AppColors.background,
        appBar: AppBar(
          backgroundColor: AppColors.background,
          surfaceTintColor: Colors.transparent,
          titleTextStyle: const TextStyle(
            fontFamily: 'PlusJakartaSans',
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
          title: Text(widget.entry == null ? 'Add Address' : 'Edit Address'),
          leading: IconButton(
            tooltip: 'Back',
            onPressed: _back,
            icon: const Icon(LucideIcons.chevronLeft),
          ),
        ),
        body: SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: Form(
              key: _form,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _PreviewNote(
                    persistent: ref.watch(addressPersistenceActiveProvider),
                  ),
                  const SizedBox(height: 24),
                  for (var i = 0; i < 7; i++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 20),
                      child: TextFormField(
                        key: Key('saved-address-${keys[i]}'),
                        controller: _fields[i],
                        readOnly: _busy,
                        keyboardType: i == 1
                            ? TextInputType.phone
                            : i == 5
                            ? TextInputType.number
                            : i == 2
                            ? TextInputType.streetAddress
                            : TextInputType.name,
                        textInputAction: i == 6
                            ? TextInputAction.done
                            : TextInputAction.next,
                        maxLines: i == 2 ? 3 : 1,
                        validator: (_) => _address.errors[keys[i]],
                        decoration: InputDecoration(
                          labelText: labels[i],
                          floatingLabelBehavior: FloatingLabelBehavior.always,
                          filled: true,
                          fillColor: AppColors.surface,
                          contentPadding: const EdgeInsets.all(16),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: AppColors.border,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(16),
                            borderSide: const BorderSide(
                              color: AppColors.primary,
                              width: 2,
                            ),
                          ),
                        ),
                      ),
                    ),
                  DropdownButtonFormField<AddressType>(
                    initialValue: _type,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Address type',
                    ),
                    items: [
                      for (final type in AddressType.values)
                        DropdownMenuItem(
                          value: type,
                          child: Text(type.name.toUpperCase()),
                        ),
                    ],
                    onChanged: _busy
                        ? null
                        : (value) => setState(() => _type = value!),
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    style: _addressActionStyle,
                    onPressed: _busy ? null : _save,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        _busy
                            ? 'Saving address…'
                            : ref.watch(addressPersistenceActiveProvider)
                            ? 'Save address'
                            : 'Save for this session',
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: _busy ? null : _back,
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
