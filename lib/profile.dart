// lib/profile.dart
import 'dart:io';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:flutter_feather_icons/flutter_feather_icons.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'sign_in_up_page.dart';
import 'my_listings.dart';

// ==================================================================
// ===== 1. NEW: Reusable Error Bottom Sheet Function =====
// ==================================================================
void showErrorBottomSheet(BuildContext context, String message) {
  showModalBottomSheet(
    context: context,
    backgroundColor:
        Colors.transparent, // Make modal background transparent
    builder: (context) {
      return Container(
        padding:
            const EdgeInsets.only(top: 12, left: 24, right: 24, bottom: 40),
        decoration: BoxDecoration(
          color: Colors.grey[900], // Dark container for the "alert" feel
          borderRadius: const BorderRadius.only(
            topLeft: Radius.circular(20),
            topRight: Radius.circular(20),
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min, // Take only needed height
          children: [
            // Handle for dragging
            Container(
              width: 50,
              height: 5,
              decoration: BoxDecoration(
                color: Colors.grey[700],
                borderRadius: BorderRadius.circular(2.5),
              ),
            ),
            const SizedBox(height: 24),
            // Icon
            const Icon(
              FeatherIcons.alertTriangle,
              color: Colors.orange, // Use an alert color
              size: 40,
            ),
            const SizedBox(height: 16),
            // Message
            Text(
              message,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(
                color: Colors.white,
                fontSize: 16,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    },
  );
}

class ProfilePage extends StatelessWidget {
  const ProfilePage({super.key});

  Future<void> _signOut(BuildContext context) async {
    await FirebaseAuth.instance.signOut();
    if (!context.mounted) return;
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    // We use a StreamBuilder to listen for auth changes
    // This ensures the profile page rebuilds when the user (e.g. photoURL) changes
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        final user = snapshot.data;

        // --------------------------------------------------------------
        // GUEST (not logged in)
        // --------------------------------------------------------------
        if (user == null) {
          return Scaffold(
            appBar: AppBar(),
            body: Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(FeatherIcons.lock, size: 64, color: Colors.orange),
                  const SizedBox(height: 16),
                  Text("Please Log In",
                      style: GoogleFonts.lato(
                          fontSize: 20, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  Text("You need to log in to view your profile.",
                      style: GoogleFonts.lato(color: Colors.grey[600])),
                  const SizedBox(height: 24),
                  ElevatedButton(
                    onPressed: () => Navigator.pushReplacement(
                        context,
                        MaterialPageRoute(
                            builder: (_) => SignInUpPage(
                                  onLoginSuccess: () =>
                                      Navigator.pushReplacement(
                                          context,
                                          MaterialPageRoute(
                                              builder: (_) =>
                                                  const ProfilePage())),
                                ))),
                    style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.orange),
                    child: Text("Log In",
                        style: GoogleFonts.lato(color: Colors.white)),
                  ),
                ],
              ),
            ),
          );
        }

        // --------------------------------------------------------------
        // LOGGED-IN USER
        // --------------------------------------------------------------
        final String email = user.email ?? "No e-mail";
        final String username = user.displayName ?? email.split('@').first;
        final String photoUrl = user.photoURL ?? '';

        return Scaffold(
          backgroundColor: Colors.grey[100],
          appBar: AppBar(
            title: Text("Profile",
                style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
            backgroundColor: Colors.white,
            elevation: 0,
            centerTitle: true,
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              // ---------- PROFILE CARD ----------
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                          color: Colors.grey.withOpacity(0.1),
                          spreadRadius: 2,
                          blurRadius: 10)
                    ]),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 45,
                      backgroundColor: Colors.orange,
                      backgroundImage:
                          photoUrl.isNotEmpty ? NetworkImage(photoUrl) : null,
                      child: photoUrl.isEmpty
                          ? const Icon(Icons.person,
                              size: 45, color: Colors.white)
                          : null,
                    ),
                    const SizedBox(height: 16),
                    Text(username,
                        style: GoogleFonts.lato(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                    const SizedBox(height: 4),
                    Text(email,
                        style: GoogleFonts.lato(
                            fontSize: 16, color: Colors.grey[600])),
                    const SizedBox(height: 8),
                    Text("Joined October 2025",
                        style: GoogleFonts.lato(
                            fontSize: 14,
                            color: Colors.grey[500],
                            fontStyle: FontStyle.italic)),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // ---------- ACCOUNT ----------
              _sectionTitle("Account"),
              _menuTile(
                icon: FeatherIcons.list,
                title: "My Listings",
                onTap: () => Navigator.push(context,
                    MaterialPageRoute(builder: (_) => const MyListingsPage())),
              ),
              _menuTile(
                icon: FeatherIcons.edit,
                title: "Edit Profile",
                onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                        builder: (_) => EditProfilePage(user: user))),
              ),
              _menuTile(
                icon: FeatherIcons.settings,
                title: "Settings",
                onTap: () {},
              ),

              const SizedBox(height: 24),

              // ---------- SUPPORT ----------
              _sectionTitle("Support"),
              _menuTile(
                  icon: FeatherIcons.helpCircle,
                  title: "Help & Support",
                  onTap: () {}),
              _menuTile(
                  icon: FeatherIcons.info, title: "About Us", onTap: () {}),

              const SizedBox(height: 32),

              // ---------- LOGOUT ----------
              ElevatedButton.icon(
                icon: const Icon(FeatherIcons.logOut, size: 18),
                label: const Text("Logout"),
                onPressed: () => _signOut(context),
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.red[400],
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _sectionTitle(String txt) => Padding(
        padding: const EdgeInsets.only(bottom: 8, left: 4),
        child: Text(txt.toUpperCase(),
            style: GoogleFonts.lato(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: Colors.grey[500])),
      );

  Widget _menuTile(
          {required IconData icon,
          required String title,
          required VoidCallback onTap}) =>
      Container(
        margin: const EdgeInsets.only(bottom: 8),
        decoration: BoxDecoration(
            color: Colors.white, borderRadius: BorderRadius.circular(12)),
        child: ListTile(
          leading: Icon(icon, color: Colors.grey[700]),
          title: Text(title,
              style:
                  GoogleFonts.lato(fontSize: 16, fontWeight: FontWeight.w600)),
          trailing: Icon(Icons.chevron_right, color: Colors.grey[400]),
          onTap: onTap,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        ),
      );
}

// ==================================================================
// EDIT PROFILE PAGE
// ==================================================================
class EditProfilePage extends StatefulWidget {
  final User user;
  const EditProfilePage({super.key, required this.user});

  @override
  State<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends State<EditProfilePage> {
  late TextEditingController _usernameCtrl;
  late TextEditingController _phoneCtrl;
  File? _pickedImage;
  bool _saving = false;
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    _usernameCtrl =
        TextEditingController(text: widget.user.displayName ?? '');
    _phoneCtrl = TextEditingController(text: widget.user.phoneNumber ?? '');
  }

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _phoneCtrl.dispose();
    super.dispose();
  }

  // --------------------------------------------------------------
  // Pick image from gallery
  // --------------------------------------------------------------
  Future<void> _pickPhoto() async {
    final picked = await _picker.pickImage(
        source: ImageSource.gallery, imageQuality: 80);
    if (picked != null) {
      setState(() => _pickedImage = File(picked.path));
    }
  }

  // --------------------------------------------------------------
  // Upload photo + update profile
  // --------------------------------------------------------------
  Future<void> _saveProfile() async {
    if (_usernameCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Username is required")));
      return;
    }

    setState(() => _saving = true);
    try {
      // ----- 1. Handle Username and Photo -----
      String? photoUrl;
      if (_pickedImage != null) {
        final ref = FirebaseStorage.instance
            .ref()
            .child('profile_photos/${widget.user.uid}.jpg');
        final uploadTask = ref.putFile(_pickedImage!);
        final snapshot = await uploadTask;
        photoUrl = await snapshot.ref.getDownloadURL();
      }

      await widget.user.updateProfile(
        displayName: _usernameCtrl.text.trim(),
        photoURL: photoUrl ?? widget.user.photoURL,
      );
      await FirebaseAuth.instance.currentUser?.reload();

      // ----- 2. Handle Phone Number -----
      final newPhone = _phoneCtrl.text.trim();
      if (newPhone.isNotEmpty && newPhone != widget.user.phoneNumber) {
        // Phone number IS new. Start verification.
        // We'll navigate, so stop the spinner here.
        setState(() => _saving = false);
        _verifyNewPhoneNumber(newPhone);
        // We DON'T pop or show "updated" here. The OTP page will handle it.
      } else {
        // Phone number is NOT new. We are done.
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text("Profile updated!")));
          Navigator.of(context).pop();
        }
      }
    } catch (e) {
      // This catch block is for general errors (like storage permission)
      // We can use our new bottom sheet here too.
      showErrorBottomSheet(
          context, "An error occurred: ${e.toString()}");
      if (mounted) setState(() => _saving = false);
    }
  }

  // --------------------------------------------------------------
  // Start Phone Verification
  // --------------------------------------------------------------
  Future<void> _verifyNewPhoneNumber(String phoneNumber) async {
    // Show a loading dialog while Firebase connects
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(child: CircularProgressIndicator()),
    );

    await FirebaseAuth.instance.verifyPhoneNumber(
      phoneNumber:
          phoneNumber, // REMEMBER: Must be in E.164 format (e.g., +123456)

      verificationCompleted: (PhoneAuthCredential credential) async {
        // Auto-verification (Android only)
        Navigator.of(context).pop(); // Dismiss loading dialog
        await _linkCredentialToUser(credential);
      },

      verificationFailed: (FirebaseAuthException e) {
        Navigator.of(context).pop(); // Dismiss loading dialog

        // ==========================================================
        // ===== 2. UPDATE: Use Bottom Sheet for Phone Error =====
        // ==========================================================
        String errorMessage = e.message ?? "Unknown error";
        if (e.code == 'invalid-phone-number') {
          errorMessage =
              "The phone number format is invalid. Please use the E.164 format (e.g., +254712345678).";
        }
        // Use our new function instead of the SnackBar
        showErrorBottomSheet(context, errorMessage);
      },

      codeSent: (String verificationId, int? resendToken) {
        Navigator.of(context).pop(); // Dismiss loading dialog

        // Navigate to the new OTP page
        Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => VerifyOtpPage(
              verificationId: verificationId,
              phoneNumber: phoneNumber,
            ),
          ),
        );
      },

      codeAutoRetrievalTimeout: (String verificationId) {
        // (Handle timeout if needed, not critical for this flow)
      },
    );
  }

  // --------------------------------------------------------------
  // Link Credential to User
  // --------------------------------------------------------------
  Future<void> _linkCredentialToUser(PhoneAuthCredential credential) async {
    try {
      await widget.user.updatePhoneNumber(credential);

      // Success!
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text("Phone number updated successfully!")));

        // Pop back two screens (this page and EditProfilePage)
        // to return to the main ProfilePage.
        int popCount = 0;
        Navigator.of(context).popUntil((_) => ++popCount >= 2);
      }
    } on FirebaseAuthException catch (e) {
      // ==========================================================
      // ===== 3. UPDATE: Use Bottom Sheet for Credential Error =====
      // ==========================================================
      String errorMessage;
      if (e.code == 'credential-already-in-use') {
        errorMessage =
            "This phone number is already associated with another account.";
      } else if (e.code == 'invalid-verification-code') {
        errorMessage = "The code you entered is incorrect. Please try again.";
      } else {
        errorMessage = e.message ?? "An error occurred.";
      }
      // Use our new function instead of the SnackBar
      showErrorBottomSheet(context, errorMessage);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Edit Profile",
            style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          children: [
            // ---- Photo ----
            Center(
              child: Stack(
                children: [
                  CircleAvatar(
                    radius: 60,
                    backgroundImage: _pickedImage != null
                        ? FileImage(_pickedImage!)
                        : (widget.user.photoURL != null
                            ? NetworkImage(widget.user.photoURL!)
                            : null) as ImageProvider?,
                    child: (widget.user.photoURL == null && _pickedImage == null)
                        ? const Icon(Icons.person,
                            size: 60, color: Colors.white)
                        : null,
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: InkWell(
                      onTap: _pickPhoto,
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                            shape: BoxShape.circle, color: Colors.orange),
                        child:
                            const Icon(Icons.camera_alt, color: Colors.white),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),

            // ---- Username ----
            TextField(
              controller: _usernameCtrl,
              decoration: InputDecoration(
                labelText: "Username",
                prefixIcon: const Icon(FeatherIcons.user),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.grey[50],
              ),
            ),
            const SizedBox(height: 20),

            // ---- Phone ----
            TextField(
              controller: _phoneCtrl,
              keyboardType: TextInputType.phone,
              decoration: InputDecoration(
                labelText: "Phone Number",
                hintText: "+254712345678", // Hint for E.164 format
                prefixIcon: const Icon(FeatherIcons.phone),
                border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.grey[50],
              ),
            ),
            const SizedBox(height: 40),

            // ---- Save button ----
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _saving ? null : _saveProfile,
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text("Save Changes",
                        style: GoogleFonts.lato(
                            color: Colors.white,
                            fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ==================================================================
// VERIFY OTP PAGE
// ==================================================================
class VerifyOtpPage extends StatefulWidget {
  final String verificationId;
  final String phoneNumber;
  const VerifyOtpPage({
    super.key,
    required this.verificationId,
    required this.phoneNumber,
  });

  @override
  State<VerifyOtpPage> createState() => _VerifyOtpPageState();
}

class _VerifyOtpPageState extends State<VerifyOtpPage> {
  final _otpCtrl = TextEditingController();
  bool _isVerifying = false;

  Future<void> _verifyOtp() async {
    if (_otpCtrl.text.trim().length != 6) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text("Please enter a 6-digit code.")),
      );
      return;
    }

    setState(() => _isVerifying = true);

    try {
      // Create the credential
      final credential = PhoneAuthProvider.credential(
        verificationId: widget.verificationId,
        smsCode: _otpCtrl.text.trim(),
      );

      // Get the current user
      final user = FirebaseAuth.instance.currentUser;
      if (user == null) {
        if (mounted) setState(() => _isVerifying = false);
        return;
      }

      // Link the new phone number
      await user.updatePhoneNumber(credential);

      // Success!
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text("Phone number updated successfully!")),
        );

        // Pop back two screens (this page and EditProfilePage)
        // to return to the main ProfilePage.
        int popCount = 0;
        Navigator.of(context).popUntil((_) => ++popCount >= 2);
      }
    } on FirebaseAuthException catch (e) {
      // ==========================================================
      // ===== 4. UPDATE: Use Bottom Sheet for OTP Page Errors =====
      // ==========================================================
      String errorMessage;
      if (e.code == 'credential-already-in-use') {
        errorMessage =
            "This phone number is already associated with another account.";
      } else if (e.code == 'invalid-verification-code') {
        errorMessage = "The code you entered is incorrect. Please try again.";
      } else {
        errorMessage = e.message ?? "An error occurred.";
      }
      // Use our new function instead of the SnackBar
      showErrorBottomSheet(context, errorMessage);
    } finally {
      if (mounted) setState(() => _isVerifying = false);
    }
  }

  @override
  void dispose() {
    _otpCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text("Verify Phone Number",
            style: GoogleFonts.lato(fontWeight: FontWeight.bold)),
        backgroundColor: Colors.white,
        elevation: 0,
      ),
      backgroundColor: Colors.grey[100],
      body: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            const SizedBox(height: 24),
            Text(
              "Enter the 6-digit code sent to ${widget.phoneNumber}",
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 18, color: Colors.grey[700]),
            ),
            const SizedBox(height: 32),
            TextField(
              controller: _otpCtrl,
              keyboardType: TextInputType.number,
              maxLength: 6,
              textAlign: TextAlign.center,
              style: GoogleFonts.lato(fontSize: 24, letterSpacing: 8),
              decoration: InputDecoration(
                counterText: "",
                labelText: "6-Digit Code",
                border:
                    OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 32),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton(
                onPressed: _isVerifying ? null : _verifyOtp,
                style: ElevatedButton.styleFrom(
                    backgroundColor: Colors.orange,
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12))),
                child: _isVerifying
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(
                            color: Colors.white, strokeWidth: 2))
                    : Text("Verify and Save",
                        style: GoogleFonts.lato(
                            color: Colors.white,
                            fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}