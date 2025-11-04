// lib/sign_in_up_page.dart
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:mailer/mailer.dart';
import 'package:mailer/smtp_server.dart';
import 'package:mailer/smtp_server/gmail.dart';
import 'main.dart'; // REQUIRED: HomePage is here

enum AuthStep {
  initial,
  emailPasswordSignup,
  emailOtpVerificationSignup,
  phoneVerificationSignup,
  signInChoice,
  signInEmailPassword,
  signInEmailOtp
}

class SignInUpPage extends StatefulWidget {
  final VoidCallback? onLoginSuccess;
  const SignInUpPage({super.key, this.onLoginSuccess});

  @override
  State<SignInUpPage> createState() => _SignInUpPageState();
}

class _SignInUpPageState extends State<SignInUpPage>
    with SingleTickerProviderStateMixin {
  AuthStep _currentStep = AuthStep.initial;

  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();
  final TextEditingController _confirmPasswordController = TextEditingController();
  final TextEditingController _emailOtpController = TextEditingController();
  final TextEditingController _phoneController = TextEditingController();
  final TextEditingController _phoneOtpController = TextEditingController();

  late String _generatedEmailOtp; // NON-NULLABLE
  String? _phoneVerificationId;
  bool _isLoading = false;
  bool _codeSent = false;

  int _resendCooldown = 0;
  Timer? _cooldownTimer;

  late AnimationController _animCtrl;
  late Animation<double> _fadeAnim;

  final String _gmailUser = 'masakarobert966@gmail.com';
  final String _gmailAppPassword = 'cjgqyedodispdozs';

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
        vsync: this, duration: const Duration(milliseconds: 600));
    _fadeAnim = Tween<double>(begin: 0.0, end: 1.0)
        .animate(CurvedAnimation(parent: _animCtrl, curve: Curves.easeInOut));
    _animCtrl.forward();

    _phoneController.text = '+';
    _phoneController.selection = const TextSelection.collapsed(offset: 1);
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    _emailOtpController.dispose();
    _phoneController.dispose();
    _phoneOtpController.dispose();
    _cooldownTimer?.cancel();
    super.dispose();
  }

  void _moveToStep(AuthStep step) {
    setState(() {
      _currentStep = step;
      _isLoading = false;
      _codeSent = false;
      _phoneOtpController.clear();
      _emailOtpController.clear();

      if (step != AuthStep.emailPasswordSignup &&
          step != AuthStep.signInEmailPassword) {
        _passwordController.clear();
        _confirmPasswordController.clear();
      }
    });
  }

  void _goBack() {
    switch (_currentStep) {
      case AuthStep.emailPasswordSignup:
      case AuthStep.signInChoice:
        _moveToStep(AuthStep.initial);
        break;
      case AuthStep.emailOtpVerificationSignup:
        _moveToStep(AuthStep.emailPasswordSignup);
        FirebaseAuth.instance.currentUser?.delete();
        FirebaseAuth.instance.signOut();
        break;
      case AuthStep.phoneVerificationSignup:
        final user = FirebaseAuth.instance.currentUser;
        if (user != null) {
          user.delete();
          FirebaseAuth.instance.signOut();
        }
        _moveToStep(AuthStep.initial);
        break;
      case AuthStep.signInEmailPassword:
        _moveToStep(AuthStep.signInChoice);
        break;
      case AuthStep.signInEmailOtp:
        _moveToStep(AuthStep.signInEmailPassword);
        break;
      default:
        Navigator.of(context).pop();
    }
  }

  // Google Sign-In
  Future<void> _handleGoogleSignIn({bool isSignInFlow = false}) async {
    if (_currentStep == AuthStep.phoneVerificationSignup && _codeSent) {
      _showError("Please verify your phone first.");
      return;
    }

    setState(() => _isLoading = true);
    try {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) {
        setState(() => _isLoading = false);
        return;
      }
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );

      UserCredential userCredential =
          await FirebaseAuth.instance.signInWithCredential(credential);
      bool isNewUser = userCredential.additionalUserInfo?.isNewUser ?? false;

      if (isSignInFlow || !isNewUser) {
        _navigateToHome();
      } else {
        _moveToStep(AuthStep.phoneVerificationSignup);
      }
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? "Google Sign-In failed");
    } catch (e) {
      _showError("Error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // EMAIL SIGN-UP
  Future<void> _handleEmailPasswordSignUp() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final confirmPassword = _confirmPasswordController.text;

    if (email.isEmpty ||
        !RegExp(r'^[\w-\.]+@([\w-]+\.)+[\w-]{2,4}$').hasMatch(email)) {
      _showError("Enter a valid email address.");
      return;
    }
    if (password.isEmpty || password.length < 6) {
      _showError("Password must be at least 6 characters.");
      return;
    }
    if (password != confirmPassword) {
      _showError("Passwords do not match.");
      return;
    }

    setState(() => _isLoading = true);

    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      _generatedEmailOtp =
          (100000 + DateTime.now().millisecondsSinceEpoch % 900000)
              .toString()
              .substring(0, 6);

      await _sendOtpEmail(email, _generatedEmailOtp, isResend: false);

      _moveToStep(AuthStep.emailOtpVerificationSignup);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
            content: Text("OTP sent to $email!"),
            backgroundColor: Colors.blue),
      );
    } on FirebaseAuthException catch (e) {
      if (e.code == 'email-already-in-use') {
        _showError("Email already registered. Please sign in.");
      } else {
        _showError(e.message ?? "Sign up failed.");
      }
    } on MailerException catch (e) {
      _showError("Failed to send OTP. Check internet or app password.");
      FirebaseAuth.instance.currentUser?.delete();
      FirebaseAuth.instance.signOut();
    } catch (e) {
      _showError("Error: $e");
      FirebaseAuth.instance.currentUser?.delete();
      FirebaseAuth.instance.signOut();
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // RESEND OTP
  Future<void> _resendEmailOtp() async {
    if (_resendCooldown > 0) {
      _showError("Wait $_resendCooldown seconds.");
      return;
    }

    setState(() => _isLoading = true);
    _resendCooldown = 30;

    try {
      _generatedEmailOtp =
          (100000 + DateTime.now().millisecondsSinceEpoch % 900000)
              .toString()
              .substring(0, 6);

      await _sendOtpEmail(
          _emailController.text.trim(), _generatedEmailOtp,
          isResend: true);

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
            content: Text("OTP resent!"), backgroundColor: Colors.green),
      );

      _cooldownTimer?.cancel();
      _cooldownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
        if (!mounted) {
          timer.cancel();
          return;
        }
        setState(() {
          _resendCooldown--;
          if (_resendCooldown <= 0) {
            timer.cancel();
          }
        });
      });
    } on MailerException catch (e) {
      _showError("Failed to resend OTP.");
    } catch (e) {
      _showError("Error: $e");
    } finally {
      // FIX: Check if the widget is mounted before calling setState to avoid
      // "Null check operator used on a null value" if the page is popped.
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Shared email sender
  Future<void> _sendOtpEmail(String email, String otp,
      {required bool isResend}) async {
    final smtpServer = gmail(_gmailUser, _gmailAppPassword);
    final message = Message()
      ..from = Address(_gmailUser, 'Accommodation App')
      ..recipients.add(email)
      ..subject =
          isResend ? 'Your Verification Code (Resent)' : 'Your Verification Code'
      ..text = '''
Hello!

Your 6-digit verification code is:

$otp

It expires in 5 minutes.

If you did not request this, ignore this email.

— Accommodation App
''';

    await send(message, smtpServer);
  }

  // Verify Email OTP (Sign-up)
  Future<void> _handleVerifyEmailOtpSignUp() async {
    final entered = _emailOtpController.text.trim();
    if (entered.isEmpty || entered.length != 6) {
      _showError("Enter 6-digit code.");
      return;
    }

    if (entered != _generatedEmailOtp) {
      _showError("Invalid OTP. Try again.");
      return;
    }

    _moveToStep(AuthStep.phoneVerificationSignup);
  }

  // EMAIL SIGN-IN
  Future<void> _handleEmailPasswordSignIn() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      _showError("Fill all fields.");
      return;
    }

    setState(() => _isLoading = true);
    try {
      await FirebaseAuth.instance
          .signInWithEmailAndPassword(email: email, password: password);

      _generatedEmailOtp =
          (100000 + DateTime.now().millisecondsSinceEpoch % 900000)
              .toString()
              .substring(0, 6);
      await _sendOtpEmail(email, _generatedEmailOtp, isResend: false);

      _moveToStep(AuthStep.signInEmailOtp);
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? "Sign in failed.");
    } catch (e) {
      _showError("Error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Verify Email OTP (Sign-in)
  Future<void> _handleVerifyEmailOtpSignIn() async {
    final entered = _emailOtpController.text.trim();
    if (entered.isEmpty || entered.length != 6) {
      _showError("Enter 6-digit code.");
      return;
    }

    if (entered != _generatedEmailOtp) {
      _showError("Invalid OTP.");
      return;
    }

    _navigateToHome();
  }

  // PHONE VERIFICATION — 100% NULL-SAFE
  Future<void> _sendPhoneOtpSignUp() async {
    final phone = _phoneController.text.trim();
    if (phone.isEmpty || !phone.startsWith('+')) {
      _showError("Enter valid phone with country code (e.g., +254)");
      return;
    }

    setState(() => _isLoading = true);
    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber: phone,
      verificationCompleted: (PhoneAuthCredential credential) async {
        await FirebaseAuth.instance.signInWithCredential(credential);
        _navigateToHome();
        setState(() => _isLoading = false);
      },
      verificationFailed: (FirebaseAuthException e) {
        _showError(e.message ?? "Verification failed");
        setState(() => _isLoading = false);
      },
      codeSent: (String verificationId, int? resendToken) {
        setState(() {
          _phoneVerificationId = verificationId;
          _codeSent = true;
          _isLoading = false;
          _phoneOtpController.clear();
        });
      },
      codeAutoRetrievalTimeout: (String verificationId) {
        _phoneVerificationId = verificationId;
      },
    );
  }

  Future<void> _verifyPhoneOtpAndCompleteSignUp() async {
    final otp = _phoneOtpController.text.trim();
    if (otp.length != 6) {
      _showError("Enter 6-digit code.");
      return;
    }

    final verificationId = _phoneVerificationId;
    if (verificationId == null) {
      _showError("Verification failed. Please request a new code.");
      setState(() {
        _codeSent = false;
        _phoneOtpController.clear();
      });
      return;
    }

    setState(() => _isLoading = true);
    try {
      final credential = PhoneAuthProvider.credential(
        verificationId: verificationId,
        smsCode: otp,
      );
      await FirebaseAuth.instance.signInWithCredential(credential);
      _navigateToHome();
    } on FirebaseAuthException catch (e) {
      _showError(e.message ?? "Invalid or expired code");
      setState(() {
        _codeSent = false;
        _phoneOtpController.clear();
      });
    } catch (e) {
      _showError("Error: $e");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // NAVIGATION
  void _navigateToHome() {
    widget.onLoginSuccess?.call();
    Navigator.pushAndRemoveUntil(
      context,
      MaterialPageRoute(builder: (_) => const HomePage()),
      (route) => false,
    );
  }

  void _showError(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: Colors.red),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: _currentStep != AuthStep.initial
            ? IconButton(
                icon: const Icon(Icons.arrow_back, color: Colors.black87),
                onPressed: _goBack,
              )
            : null,
      ),
      body: FadeTransition(
        opacity: _fadeAnim,
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: _buildStepContent(),
        ),
      ),
    );
  }

  Widget _buildStepContent() {
    switch (_currentStep) {
      case AuthStep.initial:
        return _buildInitialStep();
      case AuthStep.emailPasswordSignup:
        return _buildEmailPasswordSignupStep();
      case AuthStep.emailOtpVerificationSignup:
        return _buildEmailOtpVerificationSignupStep();
      case AuthStep.phoneVerificationSignup:
        return _buildPhoneVerificationSignupStep();
      case AuthStep.signInChoice:
        return _buildSignInChoiceStep();
      case AuthStep.signInEmailPassword:
        return _buildSignInEmailPasswordStep();
      case AuthStep.signInEmailOtp:
        return _buildSignInEmailOtpStep();
    }
  }

  Widget _buildInitialStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Image.asset('assets/padlock.png',
              height: 100, width: 100, errorBuilder: _assetErrorBuilder),
          const SizedBox(height: 24),
          Text("Welcome!",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text("Create an account or sign in",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 16, color: Colors.grey[600])),
          const SizedBox(height: 32),
          _buildGoogleButton(isSignInFlow: false),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.email_outlined, size: 20),
            label: Text("Sign up with Email",
                style: GoogleFonts.lato(
                    fontWeight: FontWeight.bold, fontSize: 15)),
            onPressed: () => _moveToStep(AuthStep.emailPasswordSignup),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
          ),
          const SizedBox(height: 24),
          TextButton(
              onPressed: () => _moveToStep(AuthStep.signInChoice),
              child: Text("Already have an account? Sign In",
                  style: GoogleFonts.lato(
                      color: Colors.orange, fontWeight: FontWeight.w600))),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildEmailPasswordSignupStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Create Account",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          _buildTextField(_emailController, "Email Address",
              Icons.email_outlined,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _buildTextField(
              _passwordController, "Password", Icons.lock_outline,
              obscureText: true),
          const SizedBox(height: 16),
          _buildTextField(_confirmPasswordController, "Confirm Password",
              Icons.lock_outline,
              obscureText: true),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleEmailPasswordSignUp,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text("Continue",
                    style: GoogleFonts.lato(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildEmailOtpVerificationSignupStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Verify Email",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text("Enter code sent to ${_emailController.text}",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 16, color: Colors.grey[600])),
          const SizedBox(height: 32),
          _buildTextField(
              _emailOtpController, "6-Digit Code", Icons.pin_outlined,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleVerifyEmailOtpSignUp,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text("Verify Email",
                    style: GoogleFonts.lato(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: _isLoading || _resendCooldown > 0 ? null : _resendEmailOtp,
            child: Text(
              _resendCooldown > 0
                  ? "Resend in $_resendCooldown"
                  : "Resend Code",
              style: GoogleFonts.lato(
                  color: _resendCooldown > 0 ? Colors.grey : Colors.orange),
            ),
          ),
          const Spacer(flex: 2),
        ],
      );

  // PHONE VERIFICATION — ONLY ONE + & NULL-SAFE
  Widget _buildPhoneVerificationSignupStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Verify Phone",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text("We need to verify your phone number",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 16, color: Colors.grey[600])),
          const SizedBox(height: 32),
          TextField(
            controller: _phoneController,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: "254123456789",
              counterText: "",
              prefixIcon: const Icon(Icons.phone, size: 20, color: Colors.grey),
              border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey[300] ?? Colors.grey)),
              enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide(color: Colors.grey[300] ?? Colors.grey)),
              focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: const BorderSide(color: Colors.orange, width: 1.5)),
              filled: true,
              fillColor: Colors.grey[50],
              contentPadding:
                  const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
            ),
            onChanged: (value) {
              if (value.isEmpty) {
                _phoneController.text = '+';
                _phoneController.selection =
                    const TextSelection.collapsed(offset: 1);
              } else if (!value.startsWith('+')) {
                final newText = '+$value';
                _phoneController.text = newText;
                _phoneController.selection = TextSelection.collapsed(
                    offset: newText.length);
              } else if (value.length > 1 && value[1] == '+') {
                final cleaned = '+' + value.substring(2);
                _phoneController.text = cleaned;
                _phoneController.selection = TextSelection.collapsed(
                    offset: cleaned.length);
              }
            },
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: _isLoading || _codeSent ? null : _sendPhoneOtpSignUp,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text("Send Code",
                    style: GoogleFonts.lato(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          if (_codeSent)
            _buildTextField(
                _phoneOtpController, "6-Digit Code", Icons.pin_outlined,
                keyboardType: TextInputType.number,
                maxLength: 6,
                textAlign: TextAlign.center),
          if (_codeSent) const SizedBox(height: 16),
          if (_codeSent)
            ElevatedButton(
              onPressed: _isLoading ? null : _verifyPhoneOtpAndCompleteSignUp,
              style: ElevatedButton.styleFrom(
                  backgroundColor: Colors.teal,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(8))),
              child: _isLoading
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(
                          color: Colors.white, strokeWidth: 2.5))
                  : Text("Verify Phone",
                      style: GoogleFonts.lato(
                          color: Colors.white, fontWeight: FontWeight.bold)),
            ),
          if (_codeSent)
            TextButton(
                onPressed: _isLoading ? null : _sendPhoneOtpSignUp,
                child: Text("Resend Code",
                    style: GoogleFonts.lato(color: Colors.orange))),
          TextButton(
              onPressed: _isLoading
                  ? null
                  : () {
                      FirebaseAuth.instance.signOut();
                      _moveToStep(AuthStep.initial);
                    },
              child: Text("Cancel Setup",
                  style: GoogleFonts.lato(color: Colors.grey))),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildSignInChoiceStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Image.asset('assets/padlock.png',
              height: 100, width: 100, errorBuilder: _assetErrorBuilder),
          const SizedBox(height: 24),
          Text("Sign In",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text("Choose your sign in method",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 16, color: Colors.grey[600])),
          const SizedBox(height: 32),
          _buildGoogleButton(isSignInFlow: true),
          const SizedBox(height: 16),
          ElevatedButton.icon(
            icon: const Icon(Icons.email_outlined, size: 20),
            label: Text("Sign in with Email",
                style: GoogleFonts.lato(
                    fontWeight: FontWeight.bold, fontSize: 15)),
            onPressed: () => _moveToStep(AuthStep.signInEmailPassword),
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
          ),
          const SizedBox(height: 24),
          TextButton(
              onPressed: () => _moveToStep(AuthStep.initial),
              child: Text("Don't have an account? Sign Up",
                  style: GoogleFonts.lato(
                      color: Colors.orange, fontWeight: FontWeight.w600))),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildSignInEmailPasswordStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Sign in with Email",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 24),
          _buildTextField(_emailController, "Email Address",
              Icons.email_outlined,
              keyboardType: TextInputType.emailAddress),
          const SizedBox(height: 16),
          _buildTextField(
              _passwordController, "Password", Icons.lock_outline,
              obscureText: true),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleEmailPasswordSignIn,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.orange,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text("Send OTP",
                    style: GoogleFonts.lato(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          TextButton(
              onPressed: () => _showError("Forgot Password not implemented."),
              child: Text("Forgot Password?",
                  style: GoogleFonts.lato(color: Colors.orange))),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildSignInEmailOtpStep() => Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Spacer(),
          Text("Verify Sign In",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                  fontSize: 24, fontWeight: FontWeight.bold)),
          const SizedBox(height: 12),
          Text("Enter code sent to ${_emailController.text}",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 16, color: Colors.grey[600])),
          const SizedBox(height: 32),
          _buildTextField(
              _emailOtpController, "6-Digit Code", Icons.pin_outlined,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center),
          const SizedBox(height: 32),
          ElevatedButton(
            onPressed: _isLoading ? null : _handleVerifyEmailOtpSignIn,
            style: ElevatedButton.styleFrom(
                backgroundColor: Colors.teal,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8))),
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                        color: Colors.white, strokeWidth: 2.5))
                : Text("Verify & Sign In",
                    style: GoogleFonts.lato(
                        color: Colors.white, fontWeight: FontWeight.bold)),
          ),
          TextButton(
            onPressed: _isLoading || _resendCooldown > 0 ? null : _resendEmailOtp,
            child: Text(
              _resendCooldown > 0
                  ? "Resend in $_resendCooldown"
                  : "Resend Code",
              style: GoogleFonts.lato(
                  color: _resendCooldown > 0 ? Colors.grey : Colors.orange),
            ),
          ),
          const Spacer(flex: 2),
        ],
      );

  Widget _buildGoogleButton({required bool isSignInFlow}) => OutlinedButton.icon(
        onPressed: _isLoading ? null : () => _handleGoogleSignIn(isSignInFlow: isSignInFlow),
        icon: _isLoading
            ? const SizedBox(
                height: 18,
                width: 18,
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: Colors.grey))
            : Image.asset('assets/google_logo.png',
                height: 18, width: 18, errorBuilder: _assetErrorBuilder),
        label: Text("Continue with Google",
            style: GoogleFonts.lato(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: Colors.black87)),
        style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
            side: BorderSide(color: Colors.grey[300] ?? Colors.grey),
            backgroundColor: Colors.white),
      );

  Widget _buildTextField(
    TextEditingController controller,
    String hint,
    IconData icon, {
    bool obscureText = false,
    TextInputType keyboardType = TextInputType.text,
    int? maxLength,
    TextAlign textAlign = TextAlign.start,
  }) =>
      TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        maxLength: maxLength,
        textAlign: textAlign,
        decoration: InputDecoration(
          hintText: hint,
          counterText: "",
          prefixIcon: Icon(icon, size: 20, color: Colors.grey[600]),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[300] ?? Colors.grey)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: BorderSide(color: Colors.grey[300] ?? Colors.grey)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(8),
              borderSide: const BorderSide(color: Colors.orange, width: 1.5)),
          filled: true,
          fillColor: Colors.grey[50],
          contentPadding:
              const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        ),
      );

  Widget _assetErrorBuilder(
      BuildContext context, Object error, StackTrace? stackTrace) {
    return const Icon(Icons.image_not_supported, color: Colors.grey, size: 40);
  }
}