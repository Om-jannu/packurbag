import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../components/global_snackbar.dart';
import '../data/app_exception.dart';
import '../providers/repository_providers.dart';
import '../theme/app_theme.dart';
import '../widgets/app_text_field.dart';
import '../widgets/sub_screen_header.dart';

class ChangePasswordScreen extends ConsumerStatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  ConsumerState<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends ConsumerState<ChangePasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _currentController = TextEditingController();
  final _newController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _currentController.dispose();
    _newController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      await ref.read(accountRepositoryProvider).changePassword(
            currentPassword: _currentController.text,
            newPassword: _newController.text,
          );
      if (!mounted) return;
      GlobalSnackbar.show(
        context,
        'Password changed. Any other devices have been signed out.',
        success: true,
      );
      context.pop();
    } on AppException catch (error) {
      if (mounted) GlobalSnackbar.show(context, error.message);
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(
          children: [
            const SubScreenHeader(title: 'Change password'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      AppTextField(
                        controller: _currentController,
                        label: 'Current password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lock,
                        textInputAction: TextInputAction.next,
                        validator: (value) =>
                            Validators.required(value, field: 'Current password'),
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _newController,
                        label: 'New password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lockKeyhole,
                        textInputAction: TextInputAction.next,
                        validator: Validators.password,
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _confirmController,
                        label: 'Confirm new password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lockKeyhole,
                        textInputAction: TextInputAction.done,
                        validator: (value) =>
                            value == _newController.text ? null : 'Passwords do not match',
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Changing your password signs you out on every other device.',
                        style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.5)),
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: 'Change password',
                        busy: _isSubmitting,
                        onPressed: _submit,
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
