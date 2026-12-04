import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/connectivity_service.dart';
import '../../services/local_db_service.dart';
import '../../services/supabase_service.dart';
import '../../widgets/auth_ui.dart';
import 'signup_screen.dart';
import 'forgot_password_screen.dart';
import '../billing/billing_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscurePassword = true;
  bool _isLoading = false;
  String? _errorMessage;

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  void _login() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final exists = await SupabaseService.emailExists(_emailController.text);
      if (!exists) {
        _showError('No account found for this email. Please sign up first.');
        setState(() => _isLoading = false);
        return;
      }
    } catch (_) {}

    try {
      final response = await SupabaseService.signIn(
        _emailController.text.trim(),
        _passwordController.text,
      );
      if (!mounted) return;
      final userId = response.user?.id;
      if (userId != null) {
        // No clearAll: the DB file is per-user and may hold offline work
        // (unsynced sales, pending deletions) from a previous session that
        // must be pushed, not wiped. Pull merges around it.
        await LocalDbService.initForUser(userId);
        await ConnectivityService.instance.pullFromCloud();
        await ConnectivityService.instance.syncNow();
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => const BillingScreen()),
      );
    } on AuthException catch (e) {
      _showError(
        e.message.contains('Invalid login credentials')
            ? 'Incorrect password. Please try again.'
            : e.message,
      );
    } catch (e) {
      _showError('Connection error. Please check your internet.');
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String message) {
    if (!mounted) return;
    // Offline, a plain no-internet message instead of the raw network error.
    setState(() => _errorMessage = authErrorText(message));
  }

  Widget _buildErrorBanner() {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, anim) => FadeTransition(
        opacity: anim,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0, -0.3),
            end: Offset.zero,
          ).animate(CurvedAnimation(parent: anim, curve: Curves.easeOut)),
          child: child,
        ),
      ),
      child: _errorMessage == null
          ? const SizedBox.shrink(key: ValueKey('empty'))
          : ConstrainedBox(
              key: ValueKey(_errorMessage),
              constraints: const BoxConstraints(maxWidth: 460),
              child: Container(
                padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: AuthPalette.error.withValues(alpha: 0.3),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AuthPalette.ink.withValues(alpha: 0.12),
                      blurRadius: 28,
                      offset: const Offset(0, 10),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: AuthPalette.error.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.error_outline_rounded,
                        color: AuthPalette.error,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Flexible(
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.inter(
                          color: AuthPalette.ink,
                          fontSize: 14.5,
                          fontWeight: FontWeight.w500,
                          height: 1.4,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    GestureDetector(
                      onTap: () => setState(() => _errorMessage = null),
                      child: const Icon(
                        Icons.close_rounded,
                        color: AuthPalette.hint,
                        size: 18,
                      ),
                    ),
                  ],
                ),
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          AuthSplitLayout(
            // Its panels swap sides with Create Account's on the way there.
            swap: true,
            brand: const AuthBrandPanel(
              step: 0,
              line1: 'Billing made simple.',
              line2: 'Business made clear.',
              subline:
                  'Manage your sales, inventory, and reports — all in one place.',
            ),
            form: AuthGradientPanel(
              animate: true,
              child: AuthCard(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const AuthTitle('Welcome back!'),
                      const SizedBox(height: 28),
                      const AuthLabel('Email address'),
                      AuthTextField(
                        controller: _emailController,
                        hint: 'manager@business.com',
                        textInputAction: TextInputAction.next,
                        onFieldSubmitted: (_) => _passwordFocus.requestFocus(),
                        validator: (v) => v != null && v.contains('@')
                            ? null
                            : 'Enter a valid email',
                      ),
                      const SizedBox(height: 18),
                      AuthLabel(
                        'Password',
                        trailing: AuthLink(
                          'Forgot password?',
                          onTap: () => Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => const ForgotPasswordScreen(),
                            ),
                          ),
                        ),
                      ),
                      AuthTextField(
                        controller: _passwordController,
                        hint: '••••••••',
                        obscure: _obscurePassword,
                        focusNode: _passwordFocus,
                        textInputAction: TextInputAction.done,
                        onFieldSubmitted: (_) {
                          if (!_isLoading) _login();
                        },
                        suffixIcon: AuthEyeButton(
                          obscured: _obscurePassword,
                          onPressed: () => setState(
                            () => _obscurePassword = !_obscurePassword,
                          ),
                        ),
                        validator: (v) => v != null && v.length >= 6
                            ? null
                            : 'Minimum 6 characters',
                      ),
                      const SizedBox(height: 24),
                      AuthPrimaryButton(
                        label: 'Sign in',
                        onPressed: _isLoading ? null : _login,
                        loading: _isLoading,
                      ),
                      const AuthOrDivider(),
                      AuthSecondaryButton(
                        label: 'Create new account',
                        onPressed: () => Navigator.push(
                          context,
                          AuthSwapRoute(builder: (_) => const SignupScreen()),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          // The error banner floats over both panels instead of pushing
          // them down.
          Positioned(
            top: 24,
            left: 0,
            right: 0,
            child: Center(child: _buildErrorBanner()),
          ),
        ],
      ),
    );
  }
}
