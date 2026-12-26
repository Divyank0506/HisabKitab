import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/utils/form_helpers.dart';
import '../data/auth_repository.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _fullNameCtrl;
  late final TextEditingController _emailCtrl;
  late final TextEditingController _phoneCtrl;
  late final TextEditingController _photoCtrl;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    final session = ref.read(authSessionProvider);
    _fullNameCtrl = TextEditingController(text: session?.fullName ?? '');
    _emailCtrl = TextEditingController(text: session?.email ?? '');
    _phoneCtrl = TextEditingController(text: session?.phoneNumber ?? '');
    _photoCtrl = TextEditingController(text: session?.photoUrl ?? '');
  }

  @override
  void dispose() {
    _fullNameCtrl.dispose();
    _emailCtrl.dispose();
    _phoneCtrl.dispose();
    _photoCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveProfile() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _saving = true);
    try {
      await ref.read(authSessionProvider.notifier).updateProfile(
            fullName: _fullNameCtrl.text,
            email: _emailCtrl.text,
            phoneNumber: _phoneCtrl.text,
            photoUrl: _photoCtrl.text,
          );
      final normalized =
          AuthSessionNotifier.normalizePhotoUrl(_photoCtrl.text) ?? '';
      if (_photoCtrl.text.trim() != normalized) {
        _photoCtrl.text = normalized;
      }
      if (mounted) {
        setState(() {});
        showAppSnackBar(context, 'Profile updated');
      }
    } catch (e) {
      if (mounted) showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _showChangePasswordDialog() async {
    final formKey = GlobalKey<FormState>();
    final currCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confCtrl = TextEditingController();
    bool saving = false;

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Change Password'),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: currCtrl,
                    obscureText: true,
                    decoration: requiredInputDecoration('Current Password'),
                    validator: (v) => validateRequired(v, 'Current password'),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: newCtrl,
                    obscureText: true,
                    decoration: requiredInputDecoration('New Password'),
                    validator: (v) {
                      final r = validateRequired(v, 'New password');
                      if (r != null) return r;
                      if (v!.length < 6) return 'Minimum 6 characters';
                      return null;
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: confCtrl,
                    obscureText: true,
                    decoration: requiredInputDecoration('Confirm New Password'),
                    validator: (v) =>
                        v != newCtrl.text ? 'Passwords do not match' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: saving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: saving
                  ? null
                  : () async {
                      if (!(formKey.currentState?.validate() ?? false)) return;
                      setDialogState(() => saving = true);
                      try {
                        await ref
                            .read(authSessionProvider.notifier)
                            .changePassword(
                              currentPassword: currCtrl.text,
                              newPassword: newCtrl.text,
                            );
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          showAppSnackBar(context, 'Password changed');
                        }
                      } catch (e) {
                        setDialogState(() => saving = false);
                        if (mounted) {
                          showAppSnackBar(context, friendlyErrorMessage(e), isError: true);
                        }
                      }
                    },
              child: saving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Update'),
            ),
          ],
        ),
      ),
    );

    Future<void>.delayed(const Duration(milliseconds: 300), () {
      currCtrl.dispose();
      newCtrl.dispose();
      confCtrl.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: Card(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: _buildAvatarPreview(
                          session?.username ?? 'U',
                          AuthSessionNotifier.normalizePhotoUrl(
                            _photoCtrl.text,
                          ),
                        ),
                        title: Text('@${session?.username ?? ''}'),
                        subtitle: const Text('Personal Account'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _fullNameCtrl,
                        decoration: requiredInputDecoration('Full Name'),
                        validator: (v) => validateRequired(v, 'Full name'),
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _emailCtrl,
                        keyboardType: TextInputType.emailAddress,
                        decoration: const InputDecoration(labelText: 'Email'),
                        validator: validateEmailOptional,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _phoneCtrl,
                        keyboardType: TextInputType.phone,
                        decoration:
                            const InputDecoration(labelText: 'Phone Number'),
                        validator: validatePhoneOptional,
                      ),
                      const SizedBox(height: 12),
                      TextFormField(
                        controller: _photoCtrl,
                        keyboardType: TextInputType.url,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Photo URL',
                          helperText: 'Direct image link (https://...) or Google Drive share link',
                          suffixIcon: _photoCtrl.text.trim().isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Remove photo',
                                  icon: const Icon(Icons.clear),
                                  onPressed: () {
                                    setState(() => _photoCtrl.clear());
                                  },
                                ),
                        ),
                        validator: (v) {
                          final trimmed = v?.trim() ?? '';
                          if (trimmed.isEmpty) return null;
                          if (!trimmed.startsWith('http://') &&
                              !trimmed.startsWith('https://')) {
                            return 'Enter a valid http:// or https:// image link';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        onPressed: _saving ? null : _saveProfile,
                        child: _saving
                            ? const SizedBox(
                                height: 18,
                                width: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Save Profile'),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        onPressed: _showChangePasswordDialog,
                        icon: const Icon(Icons.lock_reset_outlined),
                        label: const Text('Change Password'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatarPreview(String username, String? url) {
    final fallback = Text(
      username.substring(0, 1).toUpperCase(),
      style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 20),
    );
    if (url == null ||
        (!url.startsWith('http://') && !url.startsWith('https://'))) {
      return CircleAvatar(radius: 26, child: fallback);
    }
    return SizedBox(
      width: 52,
      height: 52,
      child: ClipOval(
        child: Image.network(
          url,
          width: 52,
          height: 52,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) =>
              CircleAvatar(radius: 26, child: fallback),
        ),
      ),
    );
  }
}
