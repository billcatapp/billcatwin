import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_service.dart';
import '../../widgets/auth_ui.dart';
import 'login_screen.dart';
import 'otp_verification_screen.dart';

class SignupScreen extends StatefulWidget {
  const SignupScreen({super.key});

  @override
  State<SignupScreen> createState() => _SignupScreenState();
}

class _SignupScreenState extends State<SignupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _passwordFocus = FocusNode();
  final _confirmFocus = FocusNode();
  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _agreedToTerms = false;
  bool _isLoading = false;

  @override
  void dispose() {
    _emailCtrl.dispose();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _passwordFocus.dispose();
    _confirmFocus.dispose();
    super.dispose();
  }

  void _signup() async {
    if (!_formKey.currentState!.validate()) return;
    if (!_agreedToTerms) {
      _showError('Please agree to the Terms of Service to continue.');
      return;
    }
    setState(() => _isLoading = true);

    try {
      final exists = await SupabaseService.emailExists(_emailCtrl.text);
      if (exists) {
        _showError('This email is already registered. Please sign in instead.');
        setState(() => _isLoading = false);
        return;
      }
    } catch (_) {}

    try {
      await SupabaseService.signUp(
        _emailCtrl.text.trim(),
        _passwordCtrl.text,
      );
      if (!mounted) return;
      // Email confirmation is required — verify the emailed OTP first. The
      // OTP screen continues to CompleteProfileScreen on success.
      Navigator.pushReplacement(
        context,
        // The panels swap sides on the way to the code screen.
        AuthSwapRoute(
          builder: (_) =>
              OtpVerificationScreen(email: _emailCtrl.text.trim()),
        ),
      );
    } on AuthException catch (e) {
      _showError(e.message.contains('already registered')
          ? 'This email is already registered. Please sign in instead.'
          : e.message);
    } catch (e) {
      _showError('Connection error. Please check your internet.');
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
      backgroundColor: Colors.white,
      // Mirrored split: the form on the left, the brand panel on the right.
      body: AuthSplitLayout(
        brandOnLeft: false,
        // Its panels swap sides with Sign in's on the way there and back.
        swap: true,
        form: AuthGradientPanel(
          animate: true,
          child: AuthCard(
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const AuthTitle('Create Account'),
                  const SizedBox(height: 26),
                  const AuthLabel('Email address'),
                  AuthTextField(
                    controller: _emailCtrl,
                    hint: 'goodname@mail.com',
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                    validator: (v) => v != null && v.contains('@')
                        ? null
                        : 'Enter a valid email',
                  ),
                  const SizedBox(height: 16),
                  const AuthLabel('Password'),
                  AuthTextField(
                    controller: _passwordCtrl,
                    hint: 'Min. 6 characters',
                    obscure: _obscurePassword,
                    focusNode: _passwordFocus,
                    textInputAction: TextInputAction.next,
                    onFieldSubmitted: (_) => _confirmFocus.requestFocus(),
                    suffixIcon: AuthEyeButton(
                      obscured: _obscurePassword,
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    validator: (v) => v != null && v.length >= 6
                        ? null
                        : 'Minimum 6 characters',
                  ),
                  const SizedBox(height: 16),
                  const AuthLabel('Confirm password'),
                  AuthTextField(
                    controller: _confirmCtrl,
                    hint: 'Re-enter your password',
                    obscure: _obscureConfirm,
                    focusNode: _confirmFocus,
                    textInputAction: TextInputAction.done,
                    onFieldSubmitted: (_) {
                      if (!_isLoading) _signup();
                    },
                    suffixIcon: AuthEyeButton(
                      obscured: _obscureConfirm,
                      onPressed: () =>
                          setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                    validator: (v) => v == _passwordCtrl.text
                        ? null
                        : 'Passwords do not match',
                  ),
                  const SizedBox(height: 16),
                  // Terms checkbox
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: Checkbox(
                          value: _agreedToTerms,
                          onChanged: (v) =>
                              setState(() => _agreedToTerms = v ?? false),
                          activeColor: AuthPalette.greenDark,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(5),
                          ),
                          side: const BorderSide(
                            color: AuthPalette.fieldBorder,
                            width: 1.5,
                          ),
                          materialTapTargetSize:
                              MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text.rich(
                          TextSpan(
                            style: AuthText.body.copyWith(fontSize: 13.5),
                            children: [
                              const TextSpan(text: 'I agree to the '),
                              TextSpan(
                                text: 'Terms of Service',
                                style: AuthText.link,
                              ),
                              const TextSpan(text: ' and '),
                              TextSpan(
                                text: 'Privacy Policy',
                                style: AuthText.link,
                              ),
                              const TextSpan(text: ' of BillCat.'),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  AuthPrimaryButton(
                    label: 'Create account',
                    onPressed: _isLoading ? null : _signup,
                    loading: _isLoading,
                  ),
                  const AuthOrDivider(),
                  AuthSecondaryButton(
                    label: 'Sign in to existing account',
                    onPressed: () => Navigator.pushReplacement(
                      context,
                      AuthSwapRoute(builder: (_) => const LoginScreen()),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        brand: const AuthBrandPanel(
          step: 1,
          mirrored: true,
          line1: 'Make running your',
          line2: 'shop simpler.',
          subline:
              'Manage your sales, inventory, and reports — all in one place.',
        ),
      ),
    );
  }
}
