import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../constants/app_colors.dart';
import '../../widgets/auth_ui.dart';
import 'login_screen.dart';

class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmController = TextEditingController();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmController.dispose();
    super.dispose();
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);
    try {
      await Supabase.instance.client.auth.updateUser(
        UserAttributes(password: _passwordController.text),
      );
      // The reset code (or link) signed the user in only to change the
      // password: sign out, so they come back in with the new one. The
      // password is already saved, so a failed sign-out isn't reported as
      // a failed update.
      try {
        await Supabase.instance.client.auth.signOut();
      } catch (_) {}
      if (!mounted) return;
      // Shown at the top, and still there on the Sign in screen.
      showAuthBanner(
        context,
        'Password updated. Sign in with your new password.',
        success: true,
      );
      Navigator.pushAndRemoveUntil(
        context,
        MaterialPageRoute(builder: (_) => const LoginScreen()),
        (route) => false,
      );
    } on AuthException catch (e) {
      _showError(e.message);
    } catch (_) {
      _showError('Failed to update password. Please try again.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    // At the top of the window, as Sign in shows its errors.
    showAuthBanner(context, message);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      body: AuthSplitLayout(
        brand: const AuthBrandPanel(
          step: 0,
          line1: 'Almost',
          line2: 'there.',
          subline: 'Choose a new password for your account.',
        ),
        form: AuthGradientPanel(
          child: AuthCard(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AuthTitle('New Password'),
                  const SizedBox(height: 12),
                  Text(
                    'Choose a strong password for your account.',
                    style: AuthText.body,
                  ),
                  const SizedBox(height: 24),
                  const AuthLabel('New Password'),
                  _inputField(
                    controller: _passwordController,
                    hint: '••••••••',
                    obscure: _obscurePassword,
                    toggle: () =>
                        setState(() => _obscurePassword = !_obscurePassword),
                    validator: (v) => v != null && v.length >= 6
                        ? null
                        : 'Minimum 6 characters',
                  ),
                  const SizedBox(height: 18),
                  const AuthLabel('Confirm Password'),
                  _inputField(
                    controller: _confirmController,
                    hint: '••••••••',
                    obscure: _obscureConfirm,
                    toggle: () =>
                        setState(() => _obscureConfirm = !_obscureConfirm),
                    validator: (v) => v == _passwordController.text
                        ? null
                        : 'Passwords do not match',
                  ),
                  const SizedBox(height: 24),
                  AuthPrimaryButton(
                    label: 'Update Password',
                    loading: _isLoading,
                    onPressed: _submit,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// A password field with the eye that shows or hides it.
  Widget _inputField({
    required TextEditingController controller,
    required String hint,
    required bool obscure,
    required VoidCallback toggle,
    String? Function(String?)? validator,
  }) {
    return AuthTextField(
      controller: controller,
      hint: hint,
      obscure: obscure,
      validator: validator,
      suffixIcon: AuthEyeButton(obscured: obscure, onPressed: toggle),
    );
  }
}
