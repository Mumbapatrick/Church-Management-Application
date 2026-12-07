import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart' as fbAuth;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:fluttertoast/fluttertoast.dart';

import 'otp.dart';
import 'dashboard.dart';
import 'model/user.dart';

// Google OAuth Web Client ID is supplied at build time using --dart-define.
const String webClientId = String.fromEnvironment('WEB_CLIENT_ID');

// ============================================================
// COLORS — MATCHED TO APP THEME
// ============================================================

const Color purple = Color(0xFF6A0DAD);
const Color purpleLight = Color(0xFF8B5CF6);
const Color purpleDark = Color(0xFF4C087A);
const Color gold = Color(0xFFFFD700);

// ============================================================
// AUTH SCREEN
// ============================================================

class AuthScreen extends StatefulWidget {
  final Function(User) onLogin;

  const AuthScreen({
    super.key,
    required this.onLogin,
  });

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen>
    with SingleTickerProviderStateMixin {
  late TabController _tabController;

  bool isLoading = false;

  static bool _googleSignInInitialized = false;

  // Password visibility states
  bool _obscureLoginPassword = true;
  bool _obscureSignupPassword = true;
  bool _obscureConfirmPassword = true;

  final _auth = fbAuth.FirebaseAuth.instance;
  final _firestore = FirebaseFirestore.instance;

  // Text Controllers
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _signupNameController = TextEditingController();
  final _signupEmailController = TextEditingController();
  final _signupPhoneController = TextEditingController();
  final _signupLocationController = TextEditingController();
  final _signupPasswordController = TextEditingController();
  final _signupConfirmPasswordController = TextEditingController();

  static const Set<String> _validRoles = {
    'user',
    'member',
    'admin',
  };

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();

    _emailController.dispose();
    _passwordController.dispose();
    _signupNameController.dispose();
    _signupEmailController.dispose();
    _signupPhoneController.dispose();
    _signupLocationController.dispose();
    _signupPasswordController.dispose();
    _signupConfirmPasswordController.dispose();

    super.dispose();
  }

  // ============================================================
  // TOAST HELPERS
  // ============================================================

  void _showError(String msg) {
    Fluttertoast.showToast(
      msg: msg,
      backgroundColor: Colors.red.shade700,
      textColor: Colors.white,
    );
  }

  void _showSuccess(String msg) {
    Fluttertoast.showToast(
      msg: msg,
      backgroundColor: purple,
      textColor: Colors.white,
    );
  }

  // ============================================================
  // ROLE VALIDATION
  // ============================================================

  String _normaliseRole(dynamic value) {
    final role = (value ?? '').toString().trim().toLowerCase();

    if (!_validRoles.contains(role)) {
      throw Exception(
        'This account has an invalid role. '
            'Please contact the administrator.',
      );
    }

    return role;
  }

  // ============================================================
  // LOAD OR CREATE AUTHENTICATED USER PROFILE
  //
  // Account priority:
  // 1. users/{uid}
  // 2. Legacy members/{uid}
  // 3. Create a new users/{uid} with role=user
  //
  // IMPORTANT:
  // A member is recognised from members/{uid} only when the
  // document ID is the Firebase Authentication UID.
  // ============================================================

  Future<User?> _loadUserFromFirebase(
      String uid, {
        bool createIfMissing = false,
      }) async {
    try {
      final firebaseUser = _auth.currentUser;

      if (firebaseUser == null || firebaseUser.uid != uid) {
        throw Exception(
          'Authenticated account could not be verified.',
        );
      }

      // --------------------------------------------------------
      // 1. Check the primary users collection.
      // --------------------------------------------------------

      final userRef = _firestore.collection('users').doc(uid);

      final userDoc = await userRef.get(
        const GetOptions(source: Source.server),
      );

      if (userDoc.exists) {
        final data = userDoc.data();

        if (data == null) {
          throw Exception('User profile is empty.');
        }

        final role = _normaliseRole(data['role']);

        final normalisedData = {
          ...data,
          'role': role,
        };

        return User.fromMap(normalisedData, uid);
      }

      // --------------------------------------------------------
      // 2. Check legacy members collection.
      //
      // This supports existing member records whose document ID
      // is exactly the Firebase Authentication UID.
      // --------------------------------------------------------

      final memberRef = _firestore.collection('members').doc(uid);

      final memberDoc = await memberRef.get(
        const GetOptions(source: Source.server),
      );

      if (memberDoc.exists) {
        final memberData = memberDoc.data();

        if (memberData == null) {
          throw Exception('Member profile is empty.');
        }

        // A record in the members collection represents a
        // member, regardless of whether the old document has
        // a missing or outdated role field.
        final normalisedData = {
          ...memberData,
          'id': uid,
          'role': 'member',
        };

        return User.fromMap(normalisedData, uid);
      }

      // --------------------------------------------------------
      // 3. No existing profile found.
      //
      // Only create a normal user account when explicitly
      // requested by signup or social/phone authentication.
      // --------------------------------------------------------

      if (!createIfMissing) {
        return null;
      }

      final newUser = User(
        id: uid,
        name: firebaseUser.displayName ?? 'New User',
        email: firebaseUser.email ?? '',
        phone: firebaseUser.phoneNumber ?? '',
        location: '',
        role: 'user',
      );

      await userRef.set({
        ...newUser.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      return newUser;
    } catch (e) {
      debugPrint('Profile loading error: $e');
      rethrow;
    }
  }

  // ============================================================
  // NAVIGATE TO THE CORRECT DASHBOARD
  // ============================================================

  Future<bool> _navigateToDashboard(
      fbAuth.User firebaseUser, {
        bool createIfMissing = false,
        bool suppressSuccessToast = false,
      }) async {
    if (!mounted) return false;

    try {
      final user = await _loadUserFromFirebase(
        firebaseUser.uid,
        createIfMissing: createIfMissing,
      );

      if (user == null) {
        _showError(
          'No account record was found. '
              'Please contact the administrator.',
        );
        return false;
      }

      final role = _normaliseRole(user.role);

      // Ensure the app receives a recognised role.
      final authenticatedUser = User(
        id: user.id,
        name: user.name,
        email: user.email,
        phone: user.phone,
        location: user.location,
        role: role,
      );

      // Notify the parent application exactly once.
      widget.onLogin(authenticatedUser);

      if (!suppressSuccessToast) {
        _showSuccess('Welcome, ${authenticatedUser.name}!');
      }

      if (!mounted) return false;

      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => Dashboard(user: authenticatedUser),
        ),
      );

      return true;
    } catch (e) {
      debugPrint('Dashboard navigation error: $e');

      _showError(
        e.toString().replaceFirst('Exception: ', ''),
      );

      return false;
    }
  }

  // ============================================================
  // LOGIN
  // ============================================================

  Future<void> _handleLogin() async {
    final email = _emailController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || !email.contains('@')) {
      _showError('Enter a valid email address');
      return;
    }

    if (password.isEmpty || password.length < 6) {
      _showError('Password must be at least 6 characters');
      return;
    }

    setState(() => isLoading = true);

    try {
      final credential = await _auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );

      final firebaseUser = credential.user;

      if (firebaseUser == null) {
        _showError('Authentication failed. Please try again.');
        return;
      }

      final success = await _navigateToDashboard(
        firebaseUser,
        suppressSuccessToast: true,
      );

      if (success) {
        _showSuccess('Login successful!');
      } else {
        await _auth.signOut();
      }
    } on fbAuth.FirebaseAuthException catch (e) {
      switch (e.code) {
        case 'user-not-found':
          _showError('No user found for that email.');
          break;

        case 'wrong-password':
          _showError('Incorrect password.');
          break;

        case 'invalid-email':
          _showError('Invalid email format.');
          break;

        case 'invalid-credential':
          _showError('Incorrect email or password.');
          break;

        default:
          _showError(e.message ?? 'Login failed.');
      }
    } catch (e) {
      _showError(
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // ============================================================
  // SIGNUP
  // ============================================================

  Future<void> _handleSignup() async {
    final name = _signupNameController.text.trim();
    final email = _signupEmailController.text.trim();
    final phone = _signupPhoneController.text.trim();
    final location = _signupLocationController.text.trim();
    final password = _signupPasswordController.text;
    final confirmPassword = _signupConfirmPasswordController.text;

    if (name.isEmpty ||
        email.isEmpty ||
        phone.isEmpty ||
        location.isEmpty ||
        password.isEmpty ||
        confirmPassword.isEmpty) {
      _showError('Please fill all fields');
      return;
    }

    if (!email.contains('@')) {
      _showError('Enter a valid email address');
      return;
    }

    if (password != confirmPassword) {
      _showError('Passwords do not match');
      return;
    }

    if (password.length < 6) {
      _showError('Password must be at least 6 characters');
      return;
    }

    setState(() => isLoading = true);

    try {
      final credential = await _auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );

      final firebaseUser = credential.user;

      if (firebaseUser == null) {
        throw Exception('Account creation failed.');
      }

      final newUser = User(
        id: firebaseUser.uid,
        name: name,
        email: email,
        phone: phone,
        location: location,
        role: 'user',
      );

      // Every new public signup starts with the user role.
      // Member/admin roles must be assigned through an
      // authorised administrative process.
      await _firestore
          .collection('users')
          .doc(firebaseUser.uid)
          .set({
        ...newUser.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      _showSuccess('Signup successful!');

      // This method calls widget.onLogin once.
      await _navigateToDashboard(
        firebaseUser,
        suppressSuccessToast: true,
      );
    } on fbAuth.FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Signup failed');
    } catch (e) {
      _showError(
        e.toString().replaceFirst('Exception: ', ''),
      );
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // ============================================================
  // RESET PASSWORD
  // ============================================================

  Future<void> _resetPassword() async {
    final email = _emailController.text.trim();

    if (email.isEmpty || !email.contains('@')) {
      _showError('Enter a valid email address');
      return;
    }

    try {
      await _auth.sendPasswordResetEmail(email: email);
      _showSuccess('Password reset email sent!');
    } on fbAuth.FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Failed to send reset email');
    }
  }

  // ============================================================
  // GOOGLE LOGIN
  // ============================================================

  Future<void> _handleGoogleLogin() async {
    if (isLoading) return;

    setState(() => isLoading = true);

    try {
      fbAuth.User? firebaseUser;

      if (kIsWeb) {
        // Web uses Firebase's Google popup.
        final googleProvider = fbAuth.GoogleAuthProvider();

        final userCredential = await _auth.signInWithPopup(
          googleProvider,
        );

        firebaseUser = userCredential.user;
      } else {
        // Android/iOS native Google Sign-In.
        if (webClientId.isEmpty) {
          throw Exception(
            'WEB_CLIENT_ID is missing. ',
          );
        }

        if (!_googleSignInInitialized) {
          await GoogleSignIn.instance.initialize(
            serverClientId: webClientId,
          );

          _googleSignInInitialized = true;
        }

        final googleUser =
        await GoogleSignIn.instance.authenticate();

        final googleAuth = googleUser.authentication;

        final idToken = googleAuth.idToken;

        if (idToken == null || idToken.isEmpty) {
          throw Exception(
            'Google did not return an ID token. Check your '
                'Web Client ID  fingerprints',
          );
        }

        final credential = fbAuth.GoogleAuthProvider.credential(
          idToken: idToken,
        );

        final userCredential = await _auth.signInWithCredential(
          credential,
        );

        firebaseUser = userCredential.user;
      }

      if (firebaseUser == null) {
        throw Exception(
          'Google authentication did not return a user.',
        );
      }

      // Resolve the account once.
      // Existing members are not automatically downgraded to user.
      final success = await _navigateToDashboard(
        firebaseUser,
        createIfMissing: true,
        suppressSuccessToast: true,
      );

      if (success) {
        _showSuccess('Google login successful!');
      } else {
        await _auth.signOut();
      }
    } on fbAuth.FirebaseAuthException catch (e) {
      _showError(
        e.message ?? 'Google authentication failed (${e.code}).',
      );
    } catch (e) {
      _showError(
        'Google login failed: '
            '${e.toString().replaceFirst('Exception: ', '')}',
      );
    } finally {
      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // ============================================================
  // PHONE LOGIN
  // ============================================================

  void _goToPhoneInput() {
    showDialog(
      context: context,
      builder: (ctx) {
        String phone = '';

        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Enter Phone Number',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
          content: TextField(
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(
              hintText: '+254700000000',
              filled: true,
              fillColor: const Color(0xFFF4ECFA),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: BorderSide.none,
              ),
            ),
            onChanged: (v) => phone = v,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text(
                'Cancel',
                style: TextStyle(
                  color: Colors.grey,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              onPressed: () {
                if (phone.isEmpty || !phone.startsWith('+')) {
                  _showError('Please enter a valid phone number');
                } else {
                  Navigator.pop(ctx);
                  _startPhoneVerification(phone);
                }
              },
              child: const Text(
                'Next',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        );
      },
    );
  }

  Future<void> _startPhoneVerification(String phone) async {
    if (isLoading) return;

    setState(() => isLoading = true);

    try {
      await _auth.verifyPhoneNumber(
        phoneNumber: phone,

        // Automatic verification.
        verificationCompleted: (credential) async {
          try {
            final userCredential = await _auth.signInWithCredential(
              credential,
            );

            final firebaseUser = userCredential.user;

            if (firebaseUser == null) {
              throw Exception(
                'Phone authentication did not return a user.',
              );
            }

            final success = await _navigateToDashboard(
              firebaseUser,
              createIfMissing: true,
              suppressSuccessToast: true,
            );

            if (success) {
              _showSuccess('Phone login successful!');
            } else {
              await _auth.signOut();
            }
          } catch (e) {
            _showError(
              'Phone login failed: '
                  '${e.toString().replaceFirst('Exception: ', '')}',
            );
          } finally {
            if (mounted) {
              setState(() => isLoading = false);
            }
          }
        },

        verificationFailed: (e) {
          _showError(e.message ?? 'Verification failed');

          if (mounted) {
            setState(() => isLoading = false);
          }
        },

        codeSent: (verificationId, resendToken) {
          if (!mounted) return;

          setState(() => isLoading = false);

          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => OtpVerifyScreen(
                verificationId: verificationId,
                phone: phone,
              ),
            ),
          );
        },

        codeAutoRetrievalTimeout: (_) {
          if (mounted) {
            setState(() => isLoading = false);
          }
        },
      );
    } on fbAuth.FirebaseAuthException catch (e) {
      _showError(e.message ?? 'Phone verification failed');

      if (mounted) {
        setState(() => isLoading = false);
      }
    } catch (e) {
      _showError(
        'Phone verification failed: '
            '${e.toString().replaceFirst('Exception: ', '')}',
      );

      if (mounted) {
        setState(() => isLoading = false);
      }
    }
  }

  // ============================================================
  // UI
  // ============================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF4C087A),
              Color(0xFF6A0DAD),
              Color(0xFF8B5CF6),
              Color(0xFFFFD700),
            ],
            stops: [0.0, 0.35, 0.70, 1.0],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(
                horizontal: 20,
                vertical: 24,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: 420,
                ),
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(24),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.18),
                        blurRadius: 24,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 52,
                        height: 52,
                        decoration: BoxDecoration(
                          color: purple.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: const Icon(
                          Icons.church_rounded,
                          color: purple,
                          size: 26,
                        ),
                      ),
                      const SizedBox(height: 14),
                      const Text(
                        'Word & Prayer for All Nations',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF202124),
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Sign in or create an account to continue',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.grey,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 18),
                      Container(
                        height: 48,
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF4ECFA),
                          borderRadius: BorderRadius.circular(25),
                        ),
                        child: TabBar(
                          controller: _tabController,
                          indicator: BoxDecoration(
                            color: purple,
                            borderRadius: BorderRadius.circular(22),
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          labelColor: Colors.white,
                          unselectedLabelColor: purple,
                          labelStyle: const TextStyle(
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          tabs: const [
                            Tab(text: 'Login'),
                            Tab(text: 'Sign Up'),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        height: 480,
                        child: TabBarView(
                          controller: _tabController,
                          children: [
                            _buildLoginTab(),
                            _buildSignupTab(),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ============================================================
  // CUSTOM TEXT FIELD HELPER
  // ============================================================

  Widget _buildTextField({
    required TextEditingController controller,
    required String label,
    bool obscureText = false,
    Widget? suffixIcon,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscureText,
      style: const TextStyle(
        fontSize: 14,
        fontWeight: FontWeight.w600,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(
          fontSize: 13,
          color: Colors.grey,
        ),
        filled: true,
        fillColor: const Color(0xFFF9F6FC),
        suffixIcon: suffixIcon,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: const BorderSide(
            color: purple,
            width: 1.5,
          ),
        ),
      ),
    );
  }

  // ============================================================
  // LOGIN TAB
  // ============================================================

  Widget _buildLoginTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 12),

          _buildTextField(
            controller: _emailController,
            label: 'Email',
          ),

          const SizedBox(height: 12),

          _buildTextField(
            controller: _passwordController,
            label: 'Password',
            obscureText: _obscureLoginPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureLoginPassword
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                color: Colors.grey,
                size: 20,
              ),
              onPressed: () {
                setState(() {
                  _obscureLoginPassword =
                  !_obscureLoginPassword;
                });
              },
            ),
          ),

          const SizedBox(height: 2),

          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _resetPassword,
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
              ),
              child: const Text(
                'Forgot Password?',
                style: TextStyle(
                  color: purple,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),

          const SizedBox(height: 6),

          ElevatedButton(
            onPressed: isLoading ? null : _handleLogin,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                48,
              ),
              backgroundColor: purple,
              foregroundColor: Colors.white,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              isLoading ? 'Logging in...' : 'Login',
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 14,
              ),
            ),
          ),

          const SizedBox(height: 18),

          Row(
            children: [
              Expanded(
                child: Divider(
                  color: Colors.grey.shade300,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                ),
                child: Text(
                  'Or continue with',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: Colors.grey.shade300,
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _socialButton(
                FontAwesomeIcons.google,
                Colors.red,
                _handleGoogleLogin,
              ),
              const SizedBox(width: 16),
              _socialButton(
                FontAwesomeIcons.phone,
                Colors.green,
                _goToPhoneInput,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SIGNUP TAB
  // ============================================================

  Widget _buildSignupTab() {
    return SingleChildScrollView(
      child: Column(
        children: [
          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupNameController,
            label: 'Full Name',
          ),

          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupEmailController,
            label: 'Email',
          ),

          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupPhoneController,
            label: 'Phone Number',
          ),

          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupLocationController,
            label: 'Location',
          ),

          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupPasswordController,
            label: 'Password',
            obscureText: _obscureSignupPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureSignupPassword
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                color: Colors.grey,
                size: 20,
              ),
              onPressed: () {
                setState(() {
                  _obscureSignupPassword =
                  !_obscureSignupPassword;
                });
              },
            ),
          ),

          const SizedBox(height: 10),

          _buildTextField(
            controller: _signupConfirmPasswordController,
            label: 'Confirm Password',
            obscureText: _obscureConfirmPassword,
            suffixIcon: IconButton(
              icon: Icon(
                _obscureConfirmPassword
                    ? Icons.visibility_off_rounded
                    : Icons.visibility_rounded,
                color: Colors.grey,
                size: 20,
              ),
              onPressed: () {
                setState(() {
                  _obscureConfirmPassword =
                  !_obscureConfirmPassword;
                });
              },
            ),
          ),

          const SizedBox(height: 14),

          ElevatedButton(
            onPressed: isLoading ? null : _handleSignup,
            style: ElevatedButton.styleFrom(
              minimumSize: const Size(
                double.infinity,
                48,
              ),
              backgroundColor: gold,
              foregroundColor: purpleDark,
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: Text(
              isLoading ? 'Creating...' : 'Sign Up',
              style: const TextStyle(
                fontWeight: FontWeight.w900,
                fontSize: 14,
              ),
            ),
          ),

          const SizedBox(height: 14),

          Row(
            children: [
              Expanded(
                child: Divider(
                  color: Colors.grey.shade300,
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                ),
                child: Text(
                  'Or sign up with',
                  style: TextStyle(
                    fontSize: 11,
                    color: Colors.grey.shade600,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Expanded(
                child: Divider(
                  color: Colors.grey.shade300,
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _socialButton(
                FontAwesomeIcons.google,
                Colors.red,
                _handleGoogleLogin,
              ),
              const SizedBox(width: 16),
              _socialButton(
                FontAwesomeIcons.phone,
                Colors.green,
                _goToPhoneInput,
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ============================================================
  // SOCIAL BUTTON
  // ============================================================

  Widget _socialButton(
      dynamic iconData,
      Color color,
      VoidCallback onPressed,
      ) {
    return InkWell(
      onTap: isLoading ? null : onPressed,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        width: 46,
        height: 46,
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: color.withValues(alpha: 0.2),
          ),
        ),
        child: Center(
          child: FaIcon(
            iconData,
            color: color,
            size: 20,
          ),
        ),
      ),
    );
  }
}