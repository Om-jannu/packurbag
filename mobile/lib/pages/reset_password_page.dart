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

/// "Forgot password?" — resets the password with one of the recovery codes
/// the user saved earlier (Profile → Recovery codes). There's no email
/// reset: the app has no free way to send email reliably.
class ResetPasswordPage extends ConsumerStatefulWidget {
  const ResetPasswordPage({super.key, this.initialEmail});

  final String? initialEmail;

  @override
  ConsumerState<ResetPasswordPage> createState() => _ResetPasswordPageState();
}

class _ResetPasswordPageState extends ConsumerState<ResetPasswordPage> {
  final _formKey = GlobalKey<FormState>();
  late final _emailController = TextEditingController(text: widget.initialEmail);
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isSubmitting = true);
    try {
      final remaining = await ref.read(accountRepositoryProvider).resetPassword(
            userEmail: _emailController.text.trim(),
            recoveryCode: _codeController.text.trim(),
            newPassword: _passwordController.text,
          );
      if (!mounted) return;
      final codesNote = remaining <= 2
          ? ' You have $remaining recovery ${remaining == 1 ? 'code' : 'codes'} left. Create new ones in Profile.'
          : '';
      GlobalSnackbar.show(
        context,
        'Password reset. Sign in with your new password.$codesNote',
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
            const SubScreenHeader(title: 'Reset password'),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Enter one of the recovery codes you saved when you set up account '
                        'recovery. Each code works once.',
                        style: AppTextStyles.body(color: AppTheme.textMuted(context, opacity: 0.7)),
                      ),
                      const SizedBox(height: 20),
                      AppTextField(
                        controller: _emailController,
                        label: 'Email',
                        keyboardType: TextInputType.emailAddress,
                        prefixIcon: LucideIcons.mail,
                        textInputAction: TextInputAction.next,
                        validator: Validators.email,
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _codeController,
                        label: 'Recovery code (e.g. ABCDE-FGHJK)',
                        prefixIcon: LucideIcons.keyRound,
                        textInputAction: TextInputAction.next,
                        validator: (value) {
                          final cleaned = (value ?? '').replaceAll(RegExp(r'[\s-]'), '');
                          if (cleaned.isEmpty) return 'Recovery code is required';
                          if (cleaned.length != 10) return 'Recovery codes have 10 letters and numbers';
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _passwordController,
                        label: 'New password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lock,
                        textInputAction: TextInputAction.next,
                        validator: Validators.password,
                      ),
                      const SizedBox(height: 12),
                      AppTextField(
                        controller: _confirmController,
                        label: 'Confirm new password',
                        obscureText: true,
                        showVisibilityToggle: true,
                        prefixIcon: LucideIcons.lock,
                        textInputAction: TextInputAction.done,
                        validator: (value) => value == _passwordController.text
                            ? null
                            : 'Passwords do not match',
                      ),
                      const SizedBox(height: 20),
                      PrimaryButton(
                        label: 'Reset password',
                        busy: _isSubmitting,
                        onPressed: _submit,
                      ),
                      const SizedBox(height: 24),
                      Text(
                        "Lost your recovery codes? We can't reset your password without one. "
                        'Contact us through the Privacy page on packurbag.vercel.app and we\'ll '
                        'help you get back in.',
                        textAlign: TextAlign.center,
                        style: AppTextStyles.caption(color: AppTheme.textMuted(context, opacity: 0.5)),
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
