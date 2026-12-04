import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../services/supabase_service.dart';
import '../../widgets/auth_ui.dart';
import 'complete_profile_screen.dart';
import 'forgot_password_screen.dart';
import 'login_screen.dart';
import 'reset_password_screen.dart';

class OtpVerificationScreen extends StatefulWidget {
  final String? email;
  final String? phone;
  /// The code is from a password-reset email: a right code leads on to
  /// setting a new password instead of finishing sign-up.
  final bool passwordReset;
  const OtpVerificationScreen({
    super.key,
    this.email,
    this.phone,
    this.passwordReset = false,
  }) : assert(email != null || phone != null,
            'Either email or phone must be provided');

  bool get isPhone => phone != null;

  @override
  State<OtpVerificationScreen> createState() => _OtpVerificationScreenState();
}

class _OtpVerificationScreenState extends State<OtpVerificationScreen> {
  final List<TextEditingController> _ctrl =
      List.generate(6, (_) => TextEditingController());
  final List<FocusNode> _focus = List.generate(6, (_) => FocusNode());

  bool _isLoading = false;
  bool _canResend = false;
  int _countdown = 60;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _startCountdown();
  }

  @override
  void dispose() {
    for (final c in _ctrl) {
      c.dispose();
    }
    for (final f in _focus) {
      f.dispose();
    }
    _timer?.cancel();
    super.dispose();
  }

  void _startCountdown() {
    _countdown = 60;
    _canResend = false;
    _timer?.cancel();
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() {
        _countdown--;
        if (_countdown <= 0) {
          _canResend = true;
          t.cancel();
        }
      });
    });
  }

  String get _otpCode => _ctrl.map((c) => c.text).join();

  void _verify() async {
    final code = _otpCode;
    if (code.length < 6) {
      _showError('Please enter the complete 6-digit code.');
      return;
    }
    setState(() => _isLoading = true);
    try {
      if (widget.isPhone) {
        await SupabaseService.verifyPhoneOtp(widget.phone!, code);
      } else if (widget.passwordReset) {
        await SupabaseService.verifyRecoveryOtp(widget.email!, code);
      } else {
        await SupabaseService.verifyOtp(widget.email!, code);
      }
      if (!mounted) return;
      Navigator.pushAndRemoveUntil(
        context,
        // Into Setup the panels morph across; a password reset keeps the
        // ordinary page change.
        widget.passwordReset
            ? MaterialPageRoute(builder: (_) => const ResetPasswordScreen())
            : AuthSwapRoute(builder: (_) => const CompleteProfileScreen()),
        (route) => false,
      );
    } on AuthException catch (e) {
      _showError(e.message.contains('expired') || e.message.contains('invalid')
          ? 'Invalid or expired code. Please try again.'
          : e.message);
      _clearBoxes();
    } catch (_) {
      _showError('Verification failed. Please try again.');
      _clearBoxes();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _resend() async {
    if (!_canResend) return;
    try {
      if (widget.isPhone) {
        await SupabaseService.resendPhoneOtp(widget.phone!);
      } else if (widget.passwordReset) {
        // A reset code is resent by asking for a new reset email.
        await SupabaseService.resetPassword(widget.email!);
      } else {
        await SupabaseService.resendOtp(widget.email!);
      }
      _startCountdown();
      _clearBoxes();
      if (!mounted) return;
      final dest = widget.isPhone ? widget.phone! : widget.email!;
      showAuthBanner(context, 'Code resent to $dest', success: true);
    } catch (_) {
      _showError('Could not resend code. Please try again.');
    }
  }

  void _clearBoxes() {
    for (final c in _ctrl) {
      c.clear();
    }
    _focus[0].requestFocus();
  }

  void _showError(String msg) {
    if (!mounted) return;
    // At the top of the window, as Sign in shows its errors.
    showAuthBanner(context, msg);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: AuthSplitLayout(
        // From Create Account the panels swap in; on to Setup they morph.
        swap: true,
        brand: AuthBrandPanel(
          step: widget.passwordReset ? 0 : 1,
          line1: widget.passwordReset ? 'Reset your' : 'Check your',
          line2: widget.passwordReset ? 'password.' : 'inbox.',
          subline: 'Enter the 6-digit code we emailed you.',
        ),
        form: AuthGradientPanel(
          child: AuthCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                AuthTitle(
                    widget.passwordReset ? 'Reset Password' : 'Verification'),
                const SizedBox(height: 12),
                Text.rich(
                  TextSpan(
                    style: AuthText.body,
                    children: [
                      TextSpan(
                          text: widget.isPhone
                              ? "We've sent a 6-digit code via SMS to\n"
                              : "We've sent a 6-digit code to your email\n"),
                      TextSpan(
                          text: widget.isPhone
                              ? widget.phone!
                              : widget.email!,
                          style: GoogleFonts.inter(
                            fontWeight: FontWeight.w700,
                            color: AuthPalette.ink,
                          )),
                      const TextSpan(
                          text: '. Enter it below to continue.'),
                    ],
                  ),
                ),
                const SizedBox(height: 26),
                // OTP boxes
                Row(
                  children: [
                    for (var i = 0; i < 6; i++) ...[
                      if (i > 0) const SizedBox(width: 10),
                      Expanded(child: _digitBox(i)),
                    ],
                  ],
                ),
                const SizedBox(height: 24),
                // Verify button
                AuthPrimaryButton(
                  label: 'Verify & Continue',
                  loading: _isLoading,
                  onPressed: _verify,
                ),
                const SizedBox(height: 20),
                // Resend row
                Center(
                  child: Wrap(
                    alignment: WrapAlignment.center,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text("Didn't receive the code?  ",
                          style: GoogleFonts.inter(
                            fontSize: 13.5,
                            color: AuthPalette.muted,
                          )),
                      if (_canResend)
                        AuthLink('Resend Code', onTap: _resend)
                      else
                        Text(
                          'Resend code in 0:${_countdown.toString().padLeft(2, '0')}',
                          style:
                              AuthText.link.copyWith(color: AuthPalette.hint),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                // Change Email / Number
                Center(
                  child: AuthLink(
                    widget.isPhone ? 'Change Number' : 'Change Email',
                    // A password reset goes back to entering the email.
                    onTap: () => Navigator.pushAndRemoveUntil(
                      context,
                      // Back to Sign in the panels cross-fade in place.
                      widget.passwordReset
                          ? MaterialPageRoute(
                              builder: (_) => const ForgotPasswordScreen())
                          : AuthSwapRoute(builder: (_) => const LoginScreen()),
                      (route) => false,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _digitBox(int index) {
    return Focus(
      onKeyEvent: (node, event) {
        if (event is KeyDownEvent &&
            event.logicalKey == LogicalKeyboardKey.backspace &&
            _ctrl[index].text.isEmpty &&
            index > 0) {
          _focus[index - 1].requestFocus();
          _ctrl[index - 1].clear();
          return KeyEventResult.handled;
        }
        return KeyEventResult.ignored;
      },
      child: TextField(
        controller: _ctrl[index],
        focusNode: _focus[index],
        textAlign: TextAlign.center,
        keyboardType: TextInputType.number,
        maxLength: 1,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly],
        style: GoogleFonts.inter(
          fontSize: 20,
          fontWeight: FontWeight.w700,
          color: AuthPalette.ink,
        ),
        cursorColor: AuthPalette.greenDark,
        onChanged: (v) {
          if (v.isNotEmpty) {
            if (index < 5) {
              _focus[index + 1].requestFocus();
            } else {
              _focus[index].unfocus();
              _verify();
            }
          }
        },
        // The field look. The padding, not a fixed height, sizes the box,
        // so the digit stays centred in it.
        decoration: authInputDecoration().copyWith(
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(vertical: 15),
        ),
      ),
    );
  }
}
