import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:cloud_firestore/cloud_firestore.dart';

import 'model/user.dart' as app_model;
import 'model/member.dart';

const Color _purple = Color(0xFF6A0DAD);
const Color _purpleLight = Color(0xFF8B5CF6);
const Color _purpleDark = Color(0xFF4C087A);
const Color _purpleAccent = Color(0xFF7C3AED);
const Color _gold = Color(0xFFFFD700);
const Color _dark = Color(0xFF1E293B);
const Color _grey = Color(0xFF64748B);
const Color _success = Color(0xFF15803D);
const Color _error = Color(0xFFB91C1C);
const Color _info = Color(0xFF2563EB);

const LinearGradient _appGradient = LinearGradient(
  colors: [_purpleDark, _purple, _purpleAccent],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

enum _FeedbackType { success, error, info }

class ProfileScreen extends StatefulWidget {
  final app_model.User user;
  final VoidCallback? onBack;

  const ProfileScreen({
    super.key,
    required this.user,
    this.onBack,
  });

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with WidgetsBindingObserver {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();

  final fb.FirebaseAuth _auth = fb.FirebaseAuth.instance;
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;

  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  late final TextEditingController _phoneController;
  late final TextEditingController _locationController;
  late final TextEditingController _departmentController;
  late final TextEditingController _memberRoleController;
  late final TextEditingController _genderController;

  bool _loading = true;
  bool _saving = false;
  bool _emailUpdating = false;
  bool _phoneUpdating = false;
  bool _emailSyncing = false;

  String _role = 'user';
  String? _photoUrl;
  String? _memberDocumentId;

  Member? _member;

  @override
  void initState() {
    super.initState();

    WidgetsBinding.instance.addObserver(this);

    _nameController = TextEditingController();
    _emailController = TextEditingController();
    _phoneController = TextEditingController();
    _locationController = TextEditingController();
    _departmentController = TextEditingController();
    _memberRoleController = TextEditingController();
    _genderController = TextEditingController();

    _loadProfile();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);

    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _departmentController.dispose();
    _memberRoleController.dispose();
    _genderController.dispose();

    super.dispose();
  }

  // =========================================================
  // AUTOMATIC EMAIL SYNCHRONIZATION WHEN APP RESUMES
  // =========================================================

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _synchronizeEmailAutomatically();
    }
  }

  Future<void> _synchronizeEmailAutomatically() async {
    if (_emailSyncing || !mounted) return;

    final currentUser = _auth.currentUser;
    if (currentUser == null) return;

    _emailSyncing = true;

    try {
      await currentUser.reload();

      final refreshedUser = _auth.currentUser;
      if (refreshedUser == null) return;

      final authEmail = _normalizeEmail(
        refreshedUser.email ?? '',
      );

      if (authEmail.isEmpty) return;

      final userSnapshot = await _userReference(
        refreshedUser.uid,
      ).get();

      if (!userSnapshot.exists) return;

      final userData = userSnapshot.data() ?? {};

      final storedUserEmail = _normalizeEmail(
        _value(userData['email']),
      );

      var storedMemberEmail = '';

      if (_role == 'member') {
        final memberRef = _memberReference;

        if (memberRef != null) {
          final memberSnapshot = await memberRef.get();

          if (memberSnapshot.exists) {
            storedMemberEmail = _normalizeEmail(
              _value(memberSnapshot.data()?['email']),
            );
          }
        }
      }

      final userNeedsUpdate = authEmail != storedUserEmail;

      final memberNeedsUpdate = _role == 'member' &&
          authEmail != storedMemberEmail;

      if (userNeedsUpdate || memberNeedsUpdate) {
        await _syncEmailToFirestore(authEmail);

        if (mounted) {
          setState(() {});
          _showMessage(
            'Your verified email address has been synchronized.',
            type: _FeedbackType.success,
          );
        }
      }
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Automatic email synchronization Auth error: ${e.code}');
    } on FirebaseException catch (e) {
      debugPrint(
        'Automatic email synchronization Firestore error: ${e.code}',
      );
    } catch (e) {
      debugPrint('Automatic email synchronization error: $e');
    } finally {
      _emailSyncing = false;
    }
  }

  // =========================================================
  // GENERAL HELPERS
  // =========================================================

  String _value(dynamic value, {String fallback = ''}) {
    if (value == null) return fallback;

    final result = value.toString().trim();
    return result.isEmpty ? fallback : result;
  }

  String _displayValue(String value) {
    return value.trim().isEmpty ? 'Not provided' : value.trim();
  }

  void _showMessage(
      String message, {
        _FeedbackType type = _FeedbackType.error,
      }) {
    if (!mounted) return;

    final Color background;
    final IconData icon;

    switch (type) {
      case _FeedbackType.success:
        background = _success;
        icon = Icons.check_circle_outline_rounded;
        break;
      case _FeedbackType.info:
        background = _info;
        icon = Icons.info_outline_rounded;
        break;
      case _FeedbackType.error:
        background = _error;
        icon = Icons.error_outline_rounded;
        break;
    }

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          backgroundColor: background,
          duration: const Duration(seconds: 4),
          margin: const EdgeInsets.all(16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          content: Row(
            children: [
              Icon(icon, color: Colors.white, size: 22),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: GoogleFonts.plusJakartaSans(
                    color: Colors.white,
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
  }

  DocumentReference<Map<String, dynamic>> _userReference(String uid) {
    return _firestore.collection('users').doc(uid);
  }

  DocumentReference<Map<String, dynamic>>? get _memberReference {
    final id = _memberDocumentId;

    if (id == null || id.isEmpty) return null;

    return _firestore.collection('members').doc(id);
  }

  // =========================================================
  // EMAIL VALIDATION
  // =========================================================

  String _normalizeEmail(String value) {
    return value.trim().toLowerCase();
  }

  String? _validateEmail(String? value) {
    final email = _normalizeEmail(value ?? '');

    if (email.isEmpty) {
      return 'Email address is required';
    }

    if (email.contains(RegExp(r'\s'))) {
      return 'Email address cannot contain spaces';
    }

    final emailRegex = RegExp(
      r"^[a-zA-Z0-9.!#$%&'*+/=?^_`{|}~-]+@"
      r"[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?"
      r"(?:\.[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?)+$",
    );

    if (!emailRegex.hasMatch(email)) {
      return 'Enter a valid email address';
    }

    return null;
  }

  // =========================================================
  // ATOMIC FIRESTORE SYNCHRONIZATION
  // =========================================================

  Future<void> _syncUserAndMember({
    required String uid,
    required Map<String, dynamic> userUpdates,
    Map<String, dynamic>? memberUpdates,
  }) async {
    final userRef = _userReference(uid);
    final userSnapshot = await userRef.get(
      const GetOptions(source: Source.server),
    );

    if (!userSnapshot.exists) {
      throw Exception('Your user profile could not be found.');
    }

    final batch = _firestore.batch();

    batch.update(userRef, {
      ...userUpdates,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    if (_role == 'member') {
      final memberRef = _memberReference;

      if (memberRef == null) {
        throw Exception(
          'Your account is not linked to a member record. '
              'Please contact an administrator.',
        );
      }

      final memberSnapshot = await memberRef.get(
        const GetOptions(source: Source.server),
      );

      if (!memberSnapshot.exists) {
        throw Exception(
          'Your linked member record could not be found. '
              'Please contact an administrator.',
        );
      }

      batch.update(memberRef, {
        ...?memberUpdates,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }

    await batch.commit();
  }

  // =========================================================
  // LOAD PROFILE
  // =========================================================

  Future<void> _loadProfile() async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      if (!mounted) return;

      setState(() => _loading = false);

      _showMessage(
        'Your session has expired. Please sign in again.',
      );
      return;
    }

    try {
      await firebaseUser.reload();

      final refreshedUser = _auth.currentUser;

      if (refreshedUser == null) {
        throw Exception('Unable to retrieve your account.');
      }

      final userSnapshot = await _userReference(
        refreshedUser.uid,
      ).get();

      if (!userSnapshot.exists) {
        throw Exception('Your user profile could not be found.');
      }

      final data = userSnapshot.data() ?? <String, dynamic>{};

      _role = _value(
        data['role'],
        fallback: widget.user.role,
      ).toLowerCase();

      _nameController.text = _value(
        data['name'],
        fallback: _value(
          refreshedUser.displayName,
          fallback: widget.user.name,
        ),
      );

      // Firebase Authentication is the source of truth for email.
      _emailController.text = _value(
        refreshedUser.email,
        fallback: _value(
          data['email'],
          fallback: widget.user.email,
        ),
      );

      _phoneController.text = _value(
        refreshedUser.phoneNumber,
        fallback: _value(
          data['phone'],
          fallback: widget.user.phone,
        ),
      );

      _locationController.text = _value(
        data['location'],
        fallback: widget.user.location,
      );

      _photoUrl = _value(
        data['profilePhoto'],
        fallback: _value(refreshedUser.photoURL),
      );

      if (_role == 'member') {
        await _loadMemberRecord(
          uid: refreshedUser.uid,
          userData: data,
        );
      }

      // Synchronize Auth email with both Firestore records.
      final authEmail = _normalizeEmail(
        refreshedUser.email ?? '',
      );

      final firestoreEmail = _normalizeEmail(
        _value(data['email']),
      );

      final memberEmail = _normalizeEmail(
        _value(_member?.email),
      );

      final userEmailOutdated =
          authEmail.isNotEmpty && authEmail != firestoreEmail;

      final memberEmailOutdated = _role == 'member' &&
          authEmail.isNotEmpty &&
          authEmail != memberEmail;

      if (userEmailOutdated || memberEmailOutdated) {
        try {
          await _syncEmailToFirestore(authEmail);
        } catch (e) {
          debugPrint('Email synchronization failed: $e');

          if (mounted) {
            _showMessage(
              'Your Firebase email is current, but your Firestore '
                  'profile could not be synchronized. $e',
            );
          }
        }
      }

      if (mounted) {
        setState(() => _loading = false);
      }
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Profile authentication error: ${e.code}');

      if (mounted) {
        setState(() => _loading = false);
        _showMessage(_authError(e));
      }
    } on FirebaseException catch (e) {
      debugPrint(
        'Profile Firestore error: ${e.code} ${e.message}',
      );

      if (mounted) {
        setState(() => _loading = false);
        _showMessage(
          'Unable to load your profile: ${e.message ?? e.code}',
        );
      }
    } catch (e) {
      debugPrint('Profile loading error: $e');

      if (mounted) {
        setState(() => _loading = false);
        _showMessage('Unable to load your profile. $e');
      }
    }
  }

  // =========================================================
  // LOAD LINKED MEMBER RECORD
  // =========================================================

  Future<void> _loadMemberRecord({
    required String uid,
    required Map<String, dynamic> userData,
  }) async {
    DocumentSnapshot<Map<String, dynamic>>? memberSnapshot;

    // 1. Resolve using users/{uid}.memberId.
    final memberId = _value(userData['memberId']);

    if (memberId.isNotEmpty) {
      final snapshot = await _firestore
          .collection('members')
          .doc(memberId)
          .get();

      if (snapshot.exists) {
        memberSnapshot = snapshot;
      }
    }

    // 2. Resolve using members.userId.
    if (memberSnapshot == null) {
      final query = await _firestore
          .collection('members')
          .where('userId', isEqualTo: uid)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        memberSnapshot = query.docs.first;
      }
    }

    // 3. Resolve using members.authUid.
    if (memberSnapshot == null) {
      final query = await _firestore
          .collection('members')
          .where('authUid', isEqualTo: uid)
          .limit(1)
          .get();

      if (query.docs.isNotEmpty) {
        memberSnapshot = query.docs.first;
      }
    }

    // 4. Legacy fallback: members/{uid}.
    if (memberSnapshot == null) {
      final snapshot = await _firestore
          .collection('members')
          .doc(uid)
          .get();

      if (snapshot.exists) {
        memberSnapshot = snapshot;
      }
    }

    if (memberSnapshot == null || !memberSnapshot.exists) {
      _memberDocumentId = null;
      _member = null;

      debugPrint('No linked member record found for UID: $uid');
      return;
    }

    _memberDocumentId = memberSnapshot.id;

    final memberData = memberSnapshot.data();

    if (memberData == null) {
      _member = null;
      return;
    }

    _member = Member.fromMap(
      memberSnapshot.id,
      memberData,
    );

    final member = _member!;

    _nameController.text = _value(
      member.name,
      fallback: _nameController.text,
    );

    _departmentController.text = member.department;
    _memberRoleController.text = member.role;
    _genderController.text = member.gender;

    // Firebase Auth takes priority for phone.
    if (_auth.currentUser?.phoneNumber == null &&
        member.phone.trim().isNotEmpty &&
        member.phone.trim().toLowerCase() != 'unknown' &&
        _phoneController.text.trim().isEmpty) {
      _phoneController.text = member.phone.trim();
    }

    // Do not overwrite the user's location with potentially stale
    // member data. Location in users/{uid} is the profile source.
    if (_locationController.text.trim().isEmpty &&
        member.location.trim().isNotEmpty) {
      _locationController.text = member.location.trim();
    }

    // Do not copy member.email into _emailController.
    // Firebase Authentication is the email source of truth.
  }

  // =========================================================
  // SYNCHRONIZE VERIFIED EMAIL
  // =========================================================

  Future<void> _syncEmailToFirestore(String email) async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      throw Exception('Please sign in again.');
    }

    final normalizedEmail = _normalizeEmail(email);

    await _syncUserAndMember(
      uid: firebaseUser.uid,
      userUpdates: {
        'email': normalizedEmail,
        'emailLower': normalizedEmail,
      },
      memberUpdates: {
        'email': normalizedEmail,
      },
    );

    _emailController.text = normalizedEmail;
  }

  // =========================================================
  // SAVE PROFILE / LOCATION
  // =========================================================

  Future<void> _saveProfile() async {
    FocusScope.of(context).unfocus();

    if (!_formKey.currentState!.validate()) {
      _showMessage(
        'Please correct the highlighted fields before saving.',
      );
      return;
    }

    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      _showMessage('Please sign in again.');
      return;
    }

    setState(() => _saving = true);

    try {
      final location = _locationController.text.trim();

      await _syncUserAndMember(
        uid: firebaseUser.uid,
        userUpdates: {
          'location': location,
        },
        memberUpdates: {
          'location': location,
        },
      );

      if (!mounted) return;

      _showMessage(
        _role == 'member'
            ? 'Your profile and Member Directory location have been updated.'
            : 'Your profile has been updated successfully.',
        type: _FeedbackType.success,
      );
    } on fb.FirebaseAuthException catch (e) {
      _showMessage(_authError(e));
    } on FirebaseException catch (e) {
      debugPrint(
        'Profile save Firebase error: ${e.code} ${e.message}',
      );

      _showMessage(
        e.code == 'permission-denied'
            ? 'Permission denied. Check your Firestore security rules.'
            : 'Unable to save your profile: ${e.message ?? e.code}',
      );
    } catch (e) {
      _showMessage('Unable to save your profile: $e');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  // =========================================================
  // CHANGE EMAIL
  // =========================================================

  Future<void> _changeEmail() async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      _showMessage('Please sign in again.');
      return;
    }

    FocusScope.of(context).unfocus();

    final enteredEmail = _emailController.text.trim();
    final validationError = _validateEmail(enteredEmail);

    if (validationError != null) {
      _formKey.currentState?.validate();
      _showMessage(validationError);
      return;
    }

    final newEmail = _normalizeEmail(enteredEmail);
    final currentEmail = _normalizeEmail(
      firebaseUser.email ?? '',
    );

    if (newEmail == currentEmail) {
      _showMessage(
        'This is already your current email address.',
        type: _FeedbackType.info,
      );
      return;
    }

    final confirmed = await _confirmAction(
      title: 'Change email address',
      message: 'A verification link will be sent to $newEmail. '
          'Your email will change after you open that link.',
      action: 'Send verification',
    );

    if (!confirmed || !mounted) return;

    setState(() => _emailUpdating = true);

    try {
      await firebaseUser.verifyBeforeUpdateEmail(newEmail);

      if (!mounted) return;

      _showMessage(
        'Verification email sent to $newEmail. '
            'Check your inbox and spam folder, then open the verification link. '
            'Your profile will synchronize automatically after verification.',
        type: _FeedbackType.success,
      );
    } on fb.FirebaseAuthException catch (e) {
      debugPrint('Email update error: ${e.code} ${e.message}');
      _showMessage(_authError(e));
    } catch (e) {
      debugPrint('Unexpected email update error: $e');
      _showMessage('Unable to send verification email: $e');
    } finally {
      if (mounted) {
        setState(() => _emailUpdating = false);
      }
    }
  }

  // =========================================================
  // PHONE NORMALIZATION
  // =========================================================

  String? _normalisePhone(String input) {
    var value = input.replaceAll(RegExp(r'[\s()-]'), '');

    if (value.startsWith('0')) {
      value = '+254${value.substring(1)}';
    } else if (value.startsWith('254')) {
      value = '+$value';
    } else if (!value.startsWith('+')) {
      value = '+$value';
    }

    if (!RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(value)) {
      return null;
    }

    return value;
  }

  // =========================================================
  // CHANGE PHONE
  // =========================================================

  Future<void> _changePhone() async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      _showMessage('Please sign in again.');
      return;
    }

    final newPhone = _normalisePhone(
      _phoneController.text.trim(),
    );

    if (newPhone == null) {
      _showMessage(
        'Enter a valid phone number, for example +254712345678.',
      );
      return;
    }

    if (newPhone == firebaseUser.phoneNumber) {
      _showMessage(
        'This is already your current phone number.',
        type: _FeedbackType.info,
      );
      return;
    }

    if (kIsWeb) {
      _showMessage(
        'Phone number changes on the web require Firebase phone '
            'verification with reCAPTCHA. Please use the mobile app '
            'or implement the web phone verification flow.',
        type: _FeedbackType.info,
      );
      return;
    }

    final confirmed = await _confirmAction(
      title: 'Verify new phone number',
      message: 'Send a verification code to $newPhone?',
      action: 'Send OTP',
    );

    if (!confirmed || !mounted) return;

    setState(() => _phoneUpdating = true);

    try {
      final completer = Completer<bool>();

      await _auth.verifyPhoneNumber(
        phoneNumber: newPhone,
        timeout: const Duration(seconds: 60),

        verificationCompleted: (credential) async {
          try {
            final currentUser = _auth.currentUser;

            if (currentUser == null) {
              throw Exception('Your session has expired.');
            }

            await currentUser.updatePhoneNumber(credential);
            await _syncPhoneToFirestore(newPhone);

            if (!completer.isCompleted) {
              completer.complete(true);
            }
          } catch (e) {
            if (!completer.isCompleted) {
              completer.completeError(e);
            }
          }
        },

        verificationFailed: (exception) {
          if (!completer.isCompleted) {
            completer.completeError(exception);
          }
        },

        codeSent: (verificationId, resendToken) async {
          try {
            if (!mounted) {
              if (!completer.isCompleted) {
                completer.complete(false);
              }
              return;
            }

            final code = await _askForOtp();

            if (code == null || code.isEmpty) {
              if (!completer.isCompleted) {
                completer.complete(false);
              }
              return;
            }

            if (!RegExp(r'^\d{6}$').hasMatch(code)) {
              throw Exception(
                'Enter the six-digit verification code.',
              );
            }

            final credential = fb.PhoneAuthProvider.credential(
              verificationId: verificationId,
              smsCode: code,
            );

            final currentUser = _auth.currentUser;

            if (currentUser == null) {
              throw Exception('Your session has expired.');
            }

            await currentUser.updatePhoneNumber(credential);
            await _syncPhoneToFirestore(newPhone);

            if (!completer.isCompleted) {
              completer.complete(true);
            }
          } catch (e) {
            if (!completer.isCompleted) {
              completer.completeError(e);
            }
          }
        },

        codeAutoRetrievalTimeout: (_) {},
      );

      final success = await completer.future.timeout(
        const Duration(minutes: 3),
        onTimeout: () => false,
      );

      if (success && mounted) {
        _phoneController.text = newPhone;

        _showMessage(
          'Phone number and Member Directory have been updated successfully.',
          type: _FeedbackType.success,
        );

        setState(() {});
      } else if (mounted) {
        _showMessage(
          'Phone verification was not completed. Please try again.',
          type: _FeedbackType.info,
        );
      }
    } on fb.FirebaseAuthException catch (e) {
      _showMessage(_authError(e));
    } on FirebaseException catch (e) {
      debugPrint(
        'Phone Firestore synchronization error: ${e.code}',
      );

      _showMessage(
        'Your phone number may already have changed in Firebase '
            'Authentication, but Firestore synchronization failed: '
            '${e.message ?? e.code}',
      );
    } catch (e) {
      _showMessage('Unable to update phone number: $e');
    } finally {
      if (mounted) {
        setState(() => _phoneUpdating = false);
      }
    }
  }

  // =========================================================
  // SYNCHRONIZE PHONE
  // =========================================================

  Future<void> _syncPhoneToFirestore(String phone) async {
    final firebaseUser = _auth.currentUser;

    if (firebaseUser == null) {
      throw Exception('Please sign in again.');
    }

    await _syncUserAndMember(
      uid: firebaseUser.uid,
      userUpdates: {
        'phone': phone,
      },
      memberUpdates: {
        'phone': phone,
      },
    );

    _phoneController.text = phone;
  }

  // =========================================================
  // OTP DIALOG
  // =========================================================

  Future<String?> _askForOtp() async {
    final controller = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            'Phone verification',
            style: GoogleFonts.plusJakartaSans(
              color: _purpleDark,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: TextField(
            controller: controller,
            keyboardType: TextInputType.number,
            maxLength: 6,
            autofocus: true,
            decoration: InputDecoration(
              labelText: 'Six-digit verification code',
              prefixIcon: const Icon(
                Icons.lock_outline,
                color: _purple,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
                borderSide: const BorderSide(
                  color: _purple,
                  width: 1.5,
                ),
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  controller.text.trim(),
                );
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: const Text('Verify'),
            ),
          ],
        );
      },
    );

    controller.dispose();
    return result;
  }

  // =========================================================
  // CONFIRMATION DIALOG
  // =========================================================

  Future<bool> _confirmAction({
    required String title,
    required String message,
    required String action,
  }) async {
    return await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
          ),
          title: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              color: _purpleDark,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            message,
            style: GoogleFonts.plusJakartaSans(
              color: _grey,
              fontSize: 13,
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () {
                Navigator.pop(dialogContext, false);
              },
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(dialogContext, true);
              },
              style: ElevatedButton.styleFrom(
                backgroundColor: _purple,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
              child: Text(action),
            ),
          ],
        );
      },
    ) ??
        false;
  }

  // =========================================================
  // FIREBASE AUTH ERROR MESSAGES
  // =========================================================

  String _authError(fb.FirebaseAuthException e) {
    switch (e.code) {
      case 'email-already-in-use':
        return 'This email address is already linked to another account.';
      case 'invalid-email':
        return 'Firebase rejected this email address. Check the address and try again.';
      case 'requires-recent-login':
        return 'For security, sign out and sign in again before changing this information.';
      case 'provider-already-linked':
        return 'This sign-in method is already linked to your account.';
      case 'invalid-verification-code':
        return 'The verification code is incorrect. Please try again.';
      case 'session-expired':
        return 'The verification code has expired. Request another code.';
      case 'credential-already-in-use':
        return 'This phone number is already linked to another account.';
      case 'too-many-requests':
        return 'Too many attempts. Please wait before trying again.';
      case 'operation-not-allowed':
        return 'This authentication method is not enabled in Firebase.';
      case 'network-request-failed':
        return 'Network error. Check your internet connection and try again.';
      case 'user-disabled':
        return 'This account has been disabled. Contact an administrator.';
      case 'user-token-expired':
      case 'invalid-user-token':
        return 'Your sign-in session is no longer valid. Please sign out and sign in again.';
      default:
        return e.message ?? 'Authentication error. Please try again.';
    }
  }

  // =========================================================
  // SECTION CARD
  // =========================================================

  Widget _section({
    required String title,
    required IconData icon,
    required List<Widget> children,
  }) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 18),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: _gold.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.12),
            blurRadius: 17,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: _purple.withValues(alpha: 0.09),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: _purple, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    color: _purpleDark,
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          ...children,
        ],
      ),
    );
  }

  // =========================================================
  // FORM FIELD
  // =========================================================

  Widget _field({
    required String label,
    required String hint,
    required IconData icon,
    required TextEditingController controller,
    bool readOnly = false,
    TextInputType keyboardType = TextInputType.text,
    String? Function(String?)? validator,
    String? helperText,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: TextFormField(
        controller: controller,
        readOnly: readOnly,
        keyboardType: keyboardType,
        validator: validator,
        autocorrect: false,
        enableSuggestions: !readOnly,
        style: GoogleFonts.plusJakartaSans(
          color: readOnly ? _grey : _dark,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
        decoration: InputDecoration(
          labelText: label,
          hintText: hint,
          helperText: helperText,
          prefixIcon: Icon(icon, color: _purple),
          filled: true,
          fillColor: readOnly
              ? const Color(0xFFF1EDF5)
              : const Color(0xFFF9F6FC),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 17,
          ),
          labelStyle: GoogleFonts.plusJakartaSans(
            color: _grey,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          helperStyle: GoogleFonts.plusJakartaSans(
            color: _grey,
            fontSize: 10,
          ),
          errorStyle: GoogleFonts.plusJakartaSans(
            color: _error,
            fontSize: 11,
            fontWeight: FontWeight.w600,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: Color(0xFFE9DDF4),
            ),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: Color(0xFFE9DDF4),
            ),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _purple,
              width: 1.6,
            ),
          ),
          errorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _error,
            ),
          ),
          focusedErrorBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(14),
            borderSide: const BorderSide(
              color: _error,
              width: 1.5,
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // CHANGE BUTTON
  // =========================================================

  Widget _changeButton({
    required String label,
    required bool loading,
    required VoidCallback onPressed,
    IconData icon = Icons.verified_user_outlined,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: SizedBox(
        width: double.infinity,
        height: 46,
        child: OutlinedButton.icon(
          onPressed: loading ? null : onPressed,
          icon: loading
              ? const SizedBox(
            height: 17,
            width: 17,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: _purple,
            ),
          )
              : Icon(icon, size: 18),
          label: Text(
            loading ? 'Please wait...' : label,
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 12,
            ),
          ),
          style: OutlinedButton.styleFrom(
            foregroundColor: _purple,
            disabledForegroundColor: _grey,
            side: const BorderSide(color: _purple),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(13),
            ),
          ),
        ),
      ),
    );
  }

  // =========================================================
  // READ-ONLY INFORMATION
  // =========================================================

  Widget _readOnlyInformation(
      String label,
      String value,
      IconData icon,
      ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 14),
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFFF9F6FC),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(
          color: const Color(0xFFE9DDF4),
        ),
      ),
      child: Row(
        children: [
          Icon(icon, color: _purple),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: GoogleFonts.plusJakartaSans(
                    color: _grey,
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _displayValue(value),
                  style: GoogleFonts.plusJakartaSans(
                    color: _dark,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // PROFILE HEADER
  // =========================================================

  Widget _buildHeader() {
    final name = _nameController.text.trim();

    final initial = name.isNotEmpty
        ? name[0].toUpperCase()
        : 'U';

    final roleLabel = _role.isEmpty
        ? 'USER'
        : _role.toUpperCase();

    final department = _role == 'member'
        ? (_member?.department.trim() ?? '')
        : '';

    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 20),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        gradient: _appGradient,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: _gold.withValues(alpha: 0.75),
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.2),
            blurRadius: 20,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 104,
            height: 104,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: _gold,
                width: 3,
              ),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.2),
                  blurRadius: 15,
                  offset: const Offset(0, 5),
                ),
              ],
            ),
            child: ClipOval(
              child: _photoUrl != null && _photoUrl!.isNotEmpty
                  ? Image.network(
                _photoUrl!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) {
                  return _initialAvatar(initial);
                },
              )
                  : _initialAvatar(initial),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            name.isEmpty ? 'My Profile' : name,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white,
              fontSize: 21,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 5),
          Text(
            _emailController.text,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 15),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 10,
            runSpacing: 10,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: _gold.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: _gold),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _role == 'admin'
                          ? Icons.admin_panel_settings_rounded
                          : _role == 'member'
                          ? Icons.person_rounded
                          : Icons.account_circle_rounded,
                      color: _gold,
                      size: 15,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      roleLabel,
                      style: GoogleFonts.plusJakartaSans(
                        color: _gold,
                        fontWeight: FontWeight.w900,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
              if (_role == 'member' && department.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(30),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.75),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.groups_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        department.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          color: Colors.white,
                          fontWeight: FontWeight.w900,
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            width: 55,
            height: 3,
            decoration: BoxDecoration(
              color: _gold,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'WORD & PRAYER FOR ALL NATIONS',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              color: Colors.white.withValues(alpha: 0.85),
              fontSize: 10,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.2,
            ),
          ),
        ],
      ),
    );
  }

  Widget _initialAvatar(String initial) {
    return Container(
      color: _purpleLight,
      alignment: Alignment.center,
      child: Text(
        initial,
        style: GoogleFonts.plusJakartaSans(
          color: Colors.white,
          fontSize: 38,
          fontWeight: FontWeight.w900,
        ),
      ),
    );
  }

  // =========================================================
  // MEMBER INFORMATION
  // =========================================================

  Widget _buildMemberInformation() {
    if (_role != 'member') {
      return const SizedBox.shrink();
    }

    if (_member == null) {
      return _section(
        title: 'Church Membership',
        icon: Icons.church_outlined,
        children: [
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFFFF7ED),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFFED7AA),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.info_outline_rounded,
                  color: Color(0xFFC2410C),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Membership information is unavailable. '
                        'Please contact an administrator to link your account.',
                    style: GoogleFonts.plusJakartaSans(
                      color: const Color(0xFF9A3412),
                      fontSize: 12,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return _section(
      title: 'Church Membership',
      icon: Icons.church_outlined,
      children: [
        _field(
          label: 'Department',
          hint: '',
          icon: Icons.groups_outlined,
          controller: _departmentController,
          readOnly: true,
        ),
        _field(
          label: 'Membership role',
          hint: '',
          icon: Icons.badge_outlined,
          controller: _memberRoleController,
          readOnly: true,
        ),
        if (_genderController.text.trim().isNotEmpty)
          _readOnlyInformation(
            'Gender',
            _genderController.text,
            Icons.person_outline,
          ),
      ],
    );
  }

  // =========================================================
  // BUILD SCREEN
  // =========================================================

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: DecoratedBox(
          decoration: BoxDecoration(
            gradient: _appGradient,
          ),
          child: Center(
            child: CircularProgressIndicator(
              color: _gold,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: _appGradient,
        ),
        child: SafeArea(
          child: Column(
            children: [
              _buildAppBar(),
              Expanded(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: 720,
                    ),
                    child: Form(
                      key: _formKey,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(
                          20,
                          12,
                          20,
                          25,
                        ),
                        children: [
                          _buildHeader(),

                          // ACCOUNT INFORMATION
                          _section(
                            title: 'Account Information',
                            icon: Icons.account_circle_outlined,
                            children: [
                              _field(
                                label: 'Full name',
                                hint: '',
                                icon: Icons.person_outline,
                                controller: _nameController,
                                readOnly: true,
                              ),
                              _field(
                                label: 'Email address',
                                hint: 'Enter your email address',
                                icon: Icons.email_outlined,
                                controller: _emailController,
                                keyboardType: TextInputType.emailAddress,
                                validator: _validateEmail,
                                helperText:
                                'You can change your email address. Verification is required.',
                              ),
                              _changeButton(
                                label: 'Verify and change email',
                                loading: _emailUpdating,
                                onPressed: _changeEmail,
                              ),
                              _field(
                                label: 'Phone number',
                                hint: '+254712345678',
                                icon: Icons.phone_outlined,
                                controller: _phoneController,
                                keyboardType: TextInputType.phone,
                                helperText:
                                'Include your country code when changing your number.',
                              ),
                              _changeButton(
                                label: 'Verify and change phone',
                                loading: _phoneUpdating,
                                onPressed: _changePhone,
                              ),
                              _readOnlyInformation(
                                'Account role',
                                _role.toUpperCase(),
                                Icons.shield_outlined,
                              ),
                            ],
                          ),

                          // PERSONAL DETAILS
                          _section(
                            title: 'Personal Details',
                            icon: Icons.person_pin_outlined,
                            children: [
                              _field(
                                label: 'Location',
                                hint: 'Town, county or area',
                                icon: Icons.location_on_outlined,
                                controller: _locationController,
                                helperText:
                                'You can update your town, county or area.',
                              ),
                            ],
                          ),

                          // MEMBER DETAILS
                          if (_role == 'member')
                            _buildMemberInformation(),

                          // SAVE BUTTON
                          SizedBox(
                            height: 54,
                            child: ElevatedButton.icon(
                              onPressed: _saving ? null : _saveProfile,
                              icon: _saving
                                  ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  color: _purpleDark,
                                  strokeWidth: 2,
                                ),
                              )
                                  : const Icon(Icons.save_rounded),
                              label: Text(
                                _saving ? 'Saving...' : 'Save Changes',
                                style: GoogleFonts.plusJakartaSans(
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: _gold,
                                foregroundColor: _purpleDark,
                                disabledBackgroundColor:
                                _gold.withValues(alpha: 0.55),
                                elevation: 3,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(15),
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 20),
                          _buildFooter(),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // =========================================================
  // APP BAR
  // =========================================================

  Widget _buildAppBar() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 12,
        vertical: 10,
      ),
      decoration: BoxDecoration(
        color: _purpleDark.withValues(alpha: 0.65),
        border: Border(
          bottom: BorderSide(
            color: _gold.withValues(alpha: 0.5),
            width: 0.8,
          ),
        ),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: 'Back',
            onPressed: widget.onBack ??
                    () => Navigator.pop(context),
            icon: const Icon(
              Icons.arrow_back_rounded,
              color: _gold,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'My Profile',
              style: GoogleFonts.plusJakartaSans(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              border: Border.all(
                color: _gold.withValues(alpha: 0.7),
              ),
              borderRadius: BorderRadius.circular(12),
            ),
            child: const Icon(
              Icons.account_circle_outlined,
              color: _gold,
              size: 22,
            ),
          ),
        ],
      ),
    );
  }

  // =========================================================
  // FOOTER
  // =========================================================

  Widget _buildFooter() {
    return Column(
      children: [
        Container(
          width: 70,
          height: 2,
          decoration: BoxDecoration(
            color: _gold,
            borderRadius: BorderRadius.circular(10),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'WORD & PRAYER FOR ALL NATIONS',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            color: _gold,
            fontSize: 11,
            fontWeight: FontWeight.w900,
            letterSpacing: 1.1,
          ),
        ),
      ],
    );
  }
}