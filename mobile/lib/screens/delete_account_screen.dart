import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../components/global_snackbar.dart';
import '../data/app_exception.dart';
import '../providers/auth_provider.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

/// Permanently deletes the account. Asks for the password, then a final
/// confirmation, because this can't be undone.
class DeleteAccountScreen extends ConsumerStatefulWidget {
  const DeleteAccountScreen({super.key});

  @override
  ConsumerState<DeleteAccountScreen> createState() => _DeleteAccountScreenState();
}

class _DeleteAccountScreenState extends ConsumerState<DeleteAccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  bool _isDeleting = false;

  @override
  void dispose() {
    _passwordController.dispose();
    super.dispose();
  }

  Future<void> _delete() async {
    if (!_formKey.currentState!.validate()) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete your account?'),
        content: const Text("This can't be undone. Your account and everything in it will be gone."),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: AppTheme.coral),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _isDeleting = true);
    // Clearing the session makes the router jump to /login on its own, which
    // can dispose this screen before the call below returns. The app-wide
    // messenger and router outlive it, so grab them first.
    final messenger = ScaffoldMessenger.of(context);
    final router = GoRouter.of(context);
    try {
      await ref.read(authProvider.notifier).deleteAccount(password: _passwordController.text);
      messenger.showSnackBar(const SnackBar(
        content: Text('Your account has been deleted.'),
        backgroundColor: Colors.green,
      ));
      router.go('/login');
    } on AppException catch (error) {
      if (mounted) {
        setState(() => _isDeleting = false);
        GlobalSnackbar.show(context, error.message);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.textMuted(context, opacity: 0.7);
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Delete account'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'This permanently deletes:',
                        style: AppTextStyles.bodyBold(color: AppTheme.textPrimary(context)),
                      ),
                      const SizedBox(height: 10),
                      for (final item in const [
                        'Your account, email and password',
                        'All your trips, itineraries, packing lists and expenses',
                        'Your Nearby Travelers location and all chat messages, on both sides of each conversation',
                        'Travel documents and receipt photos saved on this phone',
                        'Your recovery codes',
                      ])
                        Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(LucideIcons.x, size: 16, color: AppTheme.coral),
                              ),
                              const SizedBox(width: 8),
                              Expanded(child: Text(item, style: AppTextStyles.body(color: muted))),
                            ],
                          ),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        "It can't be undone. Documents saved on another phone stay there until you "
                        'uninstall the app. Your SOS emergency contacts are a phone setting and stay too.',
                        style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.5)),
                      ),
                      const SizedBox(height: 20),
                      AppTextField(
                        controller: _passwordController,
                        label: 'Your password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lock,
                        textInputAction: TextInputAction.done,
                        validator: (value) => Validators.required(value, field: 'Password'),
                      ),
                      const SizedBox(height: 20),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: AppTheme.coral,
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(AppTheme.radiusLg),
                          ),
                        ),
                        onPressed: _isDeleting ? null : _delete,
                        child: _isDeleting
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'Delete my account',
                                style: AppTextStyles.bodyBold(color: Colors.white),
                              ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
