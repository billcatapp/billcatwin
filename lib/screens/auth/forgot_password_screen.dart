import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../constants/app_colors.dart';
import '../../services/supabase_service.dart';
import '../../widgets/auth_ui.dart';
import 'login_screen.dart';
import 'otp_verification_screen.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  bool _isLoading = false;

  @override
  void dispose() {
    _emailController.dispose();
    super.dispose();
  }

  /// The reset email carries a 6-digit code; it is entered on the next
  /// screen, which then leads on to setting the new password.
  void _goToCode() {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => OtpVerificationScreen(
          email: _emailController.text.trim().toLowerCase(),
          passwordReset: true,
        ),
      ),
    );
  }

  void _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _isLoading = true);

    try {
      final exists = await SupabaseService.emailExists(_emailController.text);
      if (!exists) {
        _showError('No account found with this email.');
        return;
      }
      await SupabaseService.resetPassword(_emailController.text);
      _goToCode();
    } on AuthException catch (e) {
      _showError(e.message);
    } catch (_) {
      // If RPC not set up, try sending reset anyway
      try {
        await SupabaseService.resetPassword(_emailController.text);
        _goToCode();
      } catch (e) {
        _showError('Failed to send reset email. Please try again.');
      }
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
          line1: 'Forgot your',
          line2: 'password?',
          subline: "We'll email you a 6-digit code to set a new one.",
        ),
        form: AuthGradientPanel(
          child: AuthCard(child: _buildFormState()),
        ),
      ),
    );
  }

  Widget _buildFormState() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AuthTitle('Forgot password?'),
          const SizedBox(height: 10),
          Text('Enter your email and we\'ll send you a 6-digit code.',
              style: AuthText.body),
          const SizedBox(height: 28),
          const AuthLabel('Email address'),
          AuthTextField(
            controller: _emailController,
            hint: 'you@example.com',
            // Enter sends the code, as Send Code does.
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) {
              if (!_isLoading) _submit();
            },
            validator: (v) =>
                v != null && v.contains('@') ? null : 'Enter a valid email',
          ),
          const SizedBox(height: 24),
          AuthPrimaryButton(
            label: 'Send Code',
            loading: _isLoading,
            onPressed: _submit,
          ),
          const SizedBox(height: 20),
          Center(
            child: AuthLink(
              '← Back to Sign In',
              onTap: () => Navigator.pushReplacement(context,
                  MaterialPageRoute(builder: (_) => const LoginScreen())),
            ),
          ),
        ],
      ),
    );
  }
}
