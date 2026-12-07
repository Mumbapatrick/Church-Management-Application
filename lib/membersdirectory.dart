import 'dart:async';

import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart' as fb_auth;

import 'model/member.dart' as model;

// ============================================================
// MEMBER ENTRY
// ============================================================

class _MemberEntry {
  final model.Member member;
  final String documentId;
  final String? authUid;
  final String collectionName;

  const _MemberEntry({
    required this.member,
    required this.documentId,
    required this.collectionName,
    this.authUid,
  });
}

// ============================================================
// MEMBER DIRECTORY
// ============================================================

class MemberDirectory extends StatefulWidget {
  final VoidCallback onBack;
  final Function(model.Member) onSelectMember;

  const MemberDirectory({
    super.key,
    required this.onBack,
    required this.onSelectMember,
  });

  @override
  State<MemberDirectory> createState() => _MemberDirectoryState();
}

class _MemberDirectoryState extends State<MemberDirectory> {
  final FirebaseFirestore _firestore = FirebaseFirestore.instance;
  final fb_auth.FirebaseAuth _auth = fb_auth.FirebaseAuth.instance;

  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();

  StreamSubscription<QuerySnapshot<Map<String, dynamic>>>?
  _membersSubscription;

  String searchTerm = '';
  String selectedDepartment = 'all';

  bool _isSearchFocused = false;
  bool _isAdmin = false;
  bool _checkingAdmin = true;
  bool isLoading = true;
  bool _redirectingUnauthorized = false;

  List<_MemberEntry> membersList = [];

  static const Color primaryPurple = Color(0xFF6D28D9);
  static const Color lightPurpleAccent = Color(0xFFA78BFA);
  static const Color deepBgGradientStart = Color(0xFF2E1065);
  static const Color deepBgGradientEnd = Color(0xFF4C1D95);

  static const Color cardBgStart = Color(0xFFFFFDF8);
  static const Color cardBgEnd = Color(0xFFFAF5E8);
  static const Color sacredGold = Color(0xFFD97706);
  static const Color sacredGoldLight = Color(0xFFFBBF24);
  static const Color sacredGoldDark = Color(0xFFB45309);

  final List<String> departmentsList = [
    'all',
    'Youth Ministry',
    'Worship Team',
    'Children Ministry',
    'Administration',
    'Choir',
    'Outreach',
    'Ushering',
    'Media Team',
    'Prayer Team',
    'Counseling',
    'Unassigned',
  ];

  @override
  void initState() {
    super.initState();
    _searchFocusNode.addListener(_handleSearchFocus);
    _initialiseDirectory();
  }

  @override
  void dispose() {
    _membersSubscription?.cancel();
    _searchController.dispose();
    _searchFocusNode.removeListener(_handleSearchFocus);
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _handleSearchFocus() {
    if (!mounted) return;

    setState(() {
      _isSearchFocused = _searchFocusNode.hasFocus;
    });
  }

  // ============================================================
  // SAFE DATA HELPERS
  // ============================================================

  String _safeText(
      Object? value, {
        String fallback = '',
      }) {
    if (value == null) return fallback;

    final result = value.toString().trim();

    if (result.isEmpty || result.toLowerCase() == 'null') {
      return fallback;
    }

    return result;
  }

  String _departmentOf(model.Member member) {
    return _safeText(member.department, fallback: 'Unassigned');
  }

  String _roleOf(model.Member member) {
    return _safeText(member.role, fallback: 'member').toLowerCase();
  }

  String _normaliseEmail(Object? value) {
    return _safeText(value).toLowerCase().trim();
  }

  Map<String, dynamic> _normaliseMemberData(
      Map<String, dynamic> data,
      ) {
    final result = Map<String, dynamic>.from(data);

    result['name'] =
        _safeText(result['name'], fallback: 'Unnamed Member');
    result['email'] = _safeText(result['email']);
    result['phone'] = _safeText(result['phone']);
    result['location'] = _safeText(result['location']);
    result['department'] =
        _safeText(result['department'], fallback: 'Unassigned');
    result['role'] = _safeText(result['role'], fallback: 'member');

    return result;
  }

  // ============================================================
  // ADMIN ACCESS
  // ============================================================

  Future<void> _initialiseDirectory() async {
    final allowed = await _verifyAdminAccess();

    if (!mounted) return;

    if (!allowed) {
      setState(() {
        isLoading = false;
      });

      _redirectUnauthorized();
      return;
    }

    _listenToAllMembers();
  }

  Future<bool> _verifyAdminAccess() async {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      if (mounted) {
        setState(() {
          _isAdmin = false;
          _checkingAdmin = false;
        });
      }
      return false;
    }

    try {
      final snapshot = await _firestore
          .collection('users')
          .doc(currentUser.uid)
          .get(const GetOptions(source: Source.server));

      final role =
      _safeText(snapshot.data()?['role']).toLowerCase();

      final allowed = snapshot.exists && role == 'admin';

      if (mounted) {
        setState(() {
          _isAdmin = allowed;
          _checkingAdmin = false;
        });
      }

      return allowed;
    } catch (e) {
      debugPrint('Admin verification failed: $e');

      if (mounted) {
        setState(() {
          _isAdmin = false;
          _checkingAdmin = false;
        });
      }

      return false;
    }
  }

  void _redirectUnauthorized() {
    if (_redirectingUnauthorized || !mounted) return;

    _redirectingUnauthorized = true;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        widget.onBack();
      }
    });
  }

  // ============================================================
  // MEMBER ACCOUNT LINKING
  // ============================================================

  Future<String?> _resolveLinkedAuthUid(
      String documentId,
      Map<String, dynamic> data,
      ) async {
    final explicitUid = _safeText(
      data['userId'] ?? data['authUid'] ?? data['uid'],
    );

    final candidates = <String>[];

    if (explicitUid.isNotEmpty) {
      candidates.add(explicitUid);
    }

    // Some installations use the Firebase Auth UID as the
    // Firestore member document ID.
    if (!candidates.contains(documentId)) {
      candidates.add(documentId);
    }

    for (final uid in candidates) {
      try {
        final userDoc = await _firestore
            .collection('users')
            .doc(uid)
            .get(const GetOptions(source: Source.server));

        if (userDoc.exists) {
          return uid;
        }
      } catch (e) {
        debugPrint('Unable to verify linked account $uid: $e');
      }
    }

    return null;
  }

  Future<_MemberEntry> _createMemberEntry(
      String documentId,
      Map<String, dynamic> originalData,
      String collectionName,
      ) async {
    final data = _normaliseMemberData(originalData);

    final authUid = await _resolveLinkedAuthUid(
      documentId,
      originalData,
    );

    return _MemberEntry(
      documentId: documentId,
      authUid: authUid,
      collectionName: collectionName,
      member: model.Member.fromMap(documentId, data),
    );
  }

  Future<List<_MemberEntry>> _buildMemberEntries(
      List<QueryDocumentSnapshot<Map<String, dynamic>>> documents,
      String collectionName,
      ) async {
    return Future.wait(
      documents.map(
            (doc) => _createMemberEntry(
          doc.id,
          doc.data(),
          collectionName,
        ),
      ),
    );
  }

  // ============================================================
  // LINK MEMBER RECORD TO FIREBASE ACCOUNT
  // ============================================================

  Future<bool> _linkMemberToFirebaseAccount(
      _MemberEntry entry,
      ) async {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      _showSnackBar('Please sign in again.', isError: true);
      return false;
    }

    if (!_isAdmin) {
      _showSnackBar(
        'Administrator access is required.',
        isError: true,
      );
      return false;
    }

    // Only actual members documents can be linked here.
    if (entry.collectionName != 'members') {
      _showSnackBar(
        'This is an approved request, not a members directory record.',
        isError: true,
      );
      return false;
    }

    final memberEmail = _normaliseEmail(entry.member.email);

    if (memberEmail.isEmpty) {
      _showSnackBar(
        'This member has no email address. Add an email before linking an account.',
        isError: true,
      );
      return false;
    }

    try {
      // Search for the Firebase profile using the member email.
      // The administrator must confirm the match before linking.
      final userQuery = await _firestore
          .collection('users')
          .where('email', isEqualTo: memberEmail)
          .limit(3)
          .get(const GetOptions(source: Source.server));

      if (userQuery.docs.isEmpty) {
        _showSnackBar(
          'No Firebase account was found for $memberEmail. '
              'Ask the member to register using this email address.',
          isError: true,
        );
        return false;
      }

      if (userQuery.docs.length > 1) {
        _showSnackBar(
          'More than one account uses this email. Resolve the duplicate accounts first.',
          isError: true,
        );
        return false;
      }

      final targetUserDoc = userQuery.docs.first;
      final targetUid = targetUserDoc.id;
      final targetData = targetUserDoc.data();

      final accountEmail = _normaliseEmail(targetData['email']);

      if (accountEmail != memberEmail) {
        _showSnackBar(
          'The Firebase account email does not match the member record.',
          isError: true,
        );
        return false;
      }

      final accountName = _safeText(
        targetData['name'] ?? targetData['displayName'],
        fallback: 'Firebase user',
      );

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) {
          return AlertDialog(
            backgroundColor: cardBgStart,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'Confirm Account Linking',
              style: TextStyle(
                color: Color(0xFF311242),
                fontWeight: FontWeight.bold,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Confirm that this Firebase account belongs to the member:',
                  style: TextStyle(
                    color: Color(0xFF4C1D95),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                _confirmationDetail('Member', entry.member.name),
                _confirmationDetail('Directory email', memberEmail),
                const Divider(height: 22),
                _confirmationDetail('Firebase account', accountName),
                _confirmationDetail('Account email', accountEmail),
                const SizedBox(height: 12),
                const Text(
                  'If the account currently has the role "user", it will be changed to "member" after linking. An existing administrator role will be preserved.',
                  style: TextStyle(
                    color: Color(0xFF92400E),
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, false),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                onPressed: () =>
                    Navigator.pop(dialogContext, true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryPurple,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Confirm Link'),
              ),
            ],
          );
        },
      );

      if (confirmed != true || !mounted) return false;

      final adminRef = _firestore
          .collection('users')
          .doc(currentUser.uid);

      final targetRef = _firestore
          .collection('users')
          .doc(targetUid);

      final memberRef = _firestore
          .collection('members')
          .doc(entry.documentId);

      await _firestore.runTransaction((transaction) async {
        // All reads must happen before transaction writes.
        final adminSnapshot = await transaction.get(adminRef);
        final targetSnapshot = await transaction.get(targetRef);
        final memberSnapshot = await transaction.get(memberRef);

        final adminRole = _safeText(
          adminSnapshot.data()?['role'],
        ).toLowerCase();

        if (!adminSnapshot.exists || adminRole != 'admin') {
          throw Exception('ADMIN_ACCESS_REQUIRED');
        }

        if (!targetSnapshot.exists) {
          throw Exception('ACCOUNT_NOT_FOUND');
        }

        if (!memberSnapshot.exists) {
          throw Exception('MEMBER_RECORD_NOT_FOUND');
        }

        final latestMemberData = memberSnapshot.data()!;
        final latestUserData = targetSnapshot.data()!;

        final latestMemberEmail =
        _normaliseEmail(latestMemberData['email']);

        final latestUserEmail =
        _normaliseEmail(latestUserData['email']);

        if (latestMemberEmail.isEmpty ||
            latestMemberEmail != latestUserEmail) {
          throw Exception('EMAIL_MISMATCH');
        }

        final existingUid = _safeText(
          latestMemberData['userId'] ??
              latestMemberData['authUid'] ??
              latestMemberData['uid'],
        );

        if (existingUid.isNotEmpty && existingUid != targetUid) {
          throw Exception('ALREADY_LINKED');
        }

        final existingUserRole = _safeText(
          latestUserData['role'],
          fallback: 'user',
        ).toLowerCase();

        if (!['user', 'member', 'admin'].contains(existingUserRole)) {
          throw Exception('INVALID_ACCOUNT_ROLE');
        }

        // A registered user becomes a member when their approved
        // directory record is linked. Existing admins stay admins.
        final resultingRole =
        existingUserRole == 'user' ? 'member' : existingUserRole;

        transaction.update(memberRef, {
          'userId': targetUid,
          'authUid': targetUid,
          'role': resultingRole,
          'linkedAt': FieldValue.serverTimestamp(),
          'linkedBy': currentUser.uid,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        transaction.update(targetRef, {
          'role': resultingRole,
          'updatedAt': FieldValue.serverTimestamp(),
          'roleUpdatedAt': FieldValue.serverTimestamp(),
          'roleUpdatedBy': currentUser.uid,
        });
      });

      _showSnackBar(
        '${entry.member.name} has been linked to the Firebase account.',
      );

      // Refresh the directory so that the new UID is recognised.
      _listenToAllMembers();

      return true;
    } catch (e) {
      debugPrint('Member account linking failed: $e');

      final error = e.toString();

      if (error.contains('ADMIN_ACCESS_REQUIRED') ||
          error.contains('permission-denied')) {
        _showSnackBar(
          'You are not authorised to link accounts.',
          isError: true,
        );
      } else if (error.contains('ACCOUNT_NOT_FOUND')) {
        _showSnackBar(
          'The Firebase account could not be found.',
          isError: true,
        );
      } else if (error.contains('MEMBER_RECORD_NOT_FOUND')) {
        _showSnackBar(
          'The member directory record no longer exists.',
          isError: true,
        );
      } else if (error.contains('EMAIL_MISMATCH')) {
        _showSnackBar(
          'The member and Firebase account emails do not match.',
          isError: true,
        );
      } else if (error.contains('ALREADY_LINKED')) {
        _showSnackBar(
          'This member record is already linked to another Firebase account.',
          isError: true,
        );
      } else if (error.contains('INVALID_ACCOUNT_ROLE')) {
        _showSnackBar(
          'The Firebase account has an unsupported role.',
          isError: true,
        );
      } else {
        _showSnackBar(
          'Unable to link the account. Check Firestore permissions and try again.',
          isError: true,
        );
      }

      return false;
    }
  }

  Widget _confirmationDetail(String label, Object? value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 115,
            child: Text(
              '$label:',
              style: const TextStyle(
                color: Color(0xFF6B4B7A),
                fontWeight: FontWeight.w600,
                fontSize: 12,
              ),
            ),
          ),
          Expanded(
            child: Text(
              _safeText(value, fallback: 'N/A'),
              style: const TextStyle(
                color: Color(0xFF311242),
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // LOAD MEMBERS
  // ============================================================

  void _listenToAllMembers() {
    if (!_isAdmin || !mounted) return;

    _membersSubscription?.cancel();

    _membersSubscription = _firestore
        .collection('members')
        .snapshots()
        .listen(
          (membersSnapshot) async {
        try {
          final requestsSnapshot = await _firestore
              .collection('membership_requests')
              .where('status', isEqualTo: 'approved')
              .get();

          final memberEntries = await _buildMemberEntries(
            membersSnapshot.docs,
            'members',
          );

          final approvedEntries = await _buildMemberEntries(
            requestsSnapshot.docs,
            'membership_requests',
          );

          if (!mounted) return;

          // Avoid displaying the same person twice when an
          // approved request has already become a member record.
          final uniqueEntries = <String, _MemberEntry>{};

          for (final entry in memberEntries) {
            final key = entry.authUid != null
                ? 'uid_${entry.authUid}'
                : 'member_${entry.documentId}';

            uniqueEntries[key] = entry;
          }

          for (final entry in approvedEntries) {
            final key = entry.authUid != null
                ? 'uid_${entry.authUid}'
                : 'request_${entry.documentId}';

            uniqueEntries.putIfAbsent(key, () => entry);
          }

          setState(() {
            membersList = uniqueEntries.values.toList();
            isLoading = false;
          });
        } catch (e) {
          debugPrint('Member directory loading error: $e');

          if (!mounted) return;

          setState(() {
            isLoading = false;
          });

          _showSnackBar(
            'Unable to load all member records.',
            isError: true,
          );
        }
      },
      onError: (error) {
        debugPrint('Members stream error: $error');

        if (!mounted) return;

        setState(() {
          isLoading = false;
        });

        _showSnackBar(
          'Unable to connect to the members directory.',
          isError: true,
        );
      },
    );
  }

  // ============================================================
  // ROLE MANAGEMENT
  // ============================================================

  Future<String?> _getCurrentRole(String uid) async {
    final userDoc = await _firestore
        .collection('users')
        .doc(uid)
        .get(const GetOptions(source: Source.server));

    if (!userDoc.exists) return null;

    return _safeText(
      userDoc.data()?['role'],
    ).toLowerCase();
  }

  Future<bool> _changeMemberRole({
    required String uid,
    required String targetRole,
    required String memberName,
    required String memberDocumentId,
  }) async {
    final currentUser = _auth.currentUser;

    if (currentUser == null) {
      _showSnackBar('Please sign in again.', isError: true);
      return false;
    }

    if (!_isAdmin) {
      _showSnackBar(
        'Administrator access is required.',
        isError: true,
      );
      return false;
    }

    if (uid == currentUser.uid) {
      _showSnackBar(
        'You cannot change your own administrator role here.',
        isError: true,
      );
      return false;
    }

    if (targetRole != 'admin' && targetRole != 'member') {
      _showSnackBar('Invalid role selected.', isError: true);
      return false;
    }

    try {
      final adminRef = _firestore
          .collection('users')
          .doc(currentUser.uid);

      final targetRef = _firestore
          .collection('users')
          .doc(uid);

      final memberRef = _firestore
          .collection('members')
          .doc(memberDocumentId);

      await _firestore.runTransaction((transaction) async {
        // Complete all reads before writing.
        final adminSnapshot = await transaction.get(adminRef);
        final targetSnapshot = await transaction.get(targetRef);
        final memberSnapshot = await transaction.get(memberRef);

        final adminRole = _safeText(
          adminSnapshot.data()?['role'],
        ).toLowerCase();

        final currentTargetRole = _safeText(
          targetSnapshot.data()?['role'],
        ).toLowerCase();

        if (!adminSnapshot.exists || adminRole != 'admin') {
          throw Exception('ADMIN_ACCESS_REQUIRED');
        }

        if (!targetSnapshot.exists) {
          throw Exception('ACCOUNT_NOT_FOUND');
        }

        if (!memberSnapshot.exists) {
          throw Exception('MEMBER_RECORD_NOT_FOUND');
        }

        final linkedUid = _safeText(
          memberSnapshot.data()?['userId'] ??
              memberSnapshot.data()?['authUid'],
        );

        if (linkedUid != uid) {
          throw Exception('MEMBER_LINK_MISMATCH');
        }

        if (targetRole == 'admin' &&
            currentTargetRole != 'member') {
          throw Exception('ACCOUNT_NOT_ELIGIBLE');
        }

        if (targetRole == 'member' &&
            currentTargetRole != 'admin') {
          throw Exception('ACCOUNT_NOT_ADMIN');
        }

        final updateData = {
          'role': targetRole,
          'updatedAt': FieldValue.serverTimestamp(),
          'roleUpdatedAt': FieldValue.serverTimestamp(),
          'roleUpdatedBy': currentUser.uid,
        };

        // Update the Firebase user profile.
        transaction.update(targetRef, updateData);

        // Keep the directory record in sync.
        transaction.update(memberRef, {
          ...updateData,
        });
      });

      _showSnackBar(
        targetRole == 'admin'
            ? '$memberName has been promoted to administrator.'
            : '$memberName has been returned to member.',
      );

      return true;
    } catch (e) {
      debugPrint('Role update failed: $e');

      final error = e.toString();

      if (error.contains('ADMIN_ACCESS_REQUIRED') ||
          error.contains('permission-denied')) {
        _showSnackBar(
          'You are not authorised to change member roles.',
          isError: true,
        );
      } else if (error.contains('ACCOUNT_NOT_FOUND')) {
        _showSnackBar(
          'The linked user account could not be found.',
          isError: true,
        );
      } else if (error.contains('MEMBER_RECORD_NOT_FOUND')) {
        _showSnackBar(
          'The member directory record could not be found.',
          isError: true,
        );
      } else if (error.contains('MEMBER_LINK_MISMATCH')) {
        _showSnackBar(
          'The directory record is not linked to this Firebase account.',
          isError: true,
        );
      } else if (error.contains('ACCOUNT_NOT_ELIGIBLE')) {
        _showSnackBar(
          'This account is no longer an eligible member.',
          isError: true,
        );
      } else if (error.contains('ACCOUNT_NOT_ADMIN')) {
        _showSnackBar(
          'This account is no longer an administrator.',
          isError: true,
        );
      } else {
        _showSnackBar(
          'Unable to update the role. Please try again.',
          isError: true,
        );
      }

      return false;
    }
  }

  // ============================================================
  // CONFIRM ROLE CHANGE
  // ============================================================

  Future<bool> _confirmRoleChange({
    required String name,
    required String currentRole,
  }) async {
    final promoting = currentRole == 'member';

    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: cardBgStart,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: Row(
            children: [
              Icon(
                promoting
                    ? Icons.admin_panel_settings_rounded
                    : Icons.person_rounded,
                color: primaryPurple,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  promoting ? 'Promote to Admin' : 'Return to Member',
                  style: const TextStyle(
                    color: Color(0xFF311242),
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            promoting
                ? 'Are you sure you want to promote $name to administrator? '
                'This gives the account access to administrator features.'
                : 'Are you sure you want to return $name to the member role? '
                'Their administrator access will be removed.',
            style: const TextStyle(
              color: Color(0xFF4C1D95),
              height: 1.5,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, false),
              child: const Text(
                'Cancel',
                style: TextStyle(color: Color(0xFF6B4B7A)),
              ),
            ),
            ElevatedButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, true),
              style: ElevatedButton.styleFrom(
                backgroundColor:
                promoting ? primaryPurple : sacredGoldDark,
                foregroundColor: Colors.white,
              ),
              child: Text(
                promoting ? 'Promote' : 'Return to Member',
              ),
            ),
          ],
        );
      },
    );

    return result == true;
  }

  // ============================================================
  // MEMBER DETAILS MODAL
  // ============================================================

  void _showMemberDetailsModal(_MemberEntry entry) {
    final member = entry.member;
    final authUid = entry.authUid;

    final memberName = _safeText(
      member.name,
      fallback: 'Unnamed Member',
    );

    Future<String?>? roleFuture =
    authUid == null ? null : _getCurrentRole(authUid);

    bool changingRole = false;
    bool linkingAccount = false;

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Member Details',
      barrierColor: Colors.black.withValues(alpha: 0.65),
      transitionDuration: const Duration(milliseconds: 300),
      pageBuilder: (context, anim1, anim2) =>
      const SizedBox.shrink(),
      transitionBuilder: (dialogContext, anim1, anim2, child) {
        final curve = CurvedAnimation(
          parent: anim1,
          curve: Curves.easeOutBack,
        );

        return ScaleTransition(
          scale: Tween<double>(
            begin: 0.85,
            end: 1.0,
          ).animate(curve),
          child: FadeTransition(
            opacity: anim1,
            child: StatefulBuilder(
              builder: (context, setDialogState) {
                return Dialog(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    constraints: const BoxConstraints(maxWidth: 440),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [cardBgStart, cardBgEnd],
                      ),
                      borderRadius: BorderRadius.circular(28),
                      border: Border.all(
                        color: sacredGold.withValues(alpha: 0.4),
                        width: 1.5,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: sacredGold.withValues(alpha: 0.2),
                          blurRadius: 30,
                          offset: const Offset(0, 10),
                        ),
                      ],
                    ),
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(3),
                            decoration: const BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: LinearGradient(
                                colors: [
                                  sacredGoldLight,
                                  primaryPurple,
                                ],
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 36,
                              backgroundColor: const Color(0xFF3B0764),
                              child: Text(
                                _initials(memberName),
                                style: const TextStyle(
                                  fontFamily: 'serif',
                                  color: cardBgStart,
                                  fontSize: 22,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.5,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 14),

                          Text(
                            memberName,
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'serif',
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: Color(0xFF311242),
                              letterSpacing: 0.5,
                            ),
                          ),

                          const SizedBox(height: 8),

                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: primaryPurple.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: primaryPurple.withValues(alpha: 0.25),
                              ),
                            ),
                            child: Text(
                              _departmentOf(member),
                              style: const TextStyle(
                                fontFamily: 'serif',
                                color: primaryPurple,
                                fontWeight: FontWeight.w700,
                                fontSize: 12,
                              ),
                            ),
                          ),

                          const SizedBox(height: 18),

                          Divider(
                            color: sacredGold.withValues(alpha: 0.25),
                          ),

                          const SizedBox(height: 12),

                          _buildModalInfoRow(
                            Icons.email_outlined,
                            'Email',
                            _safeText(member.email, fallback: 'N/A'),
                          ),

                          const SizedBox(height: 12),

                          _buildModalInfoRow(
                            Icons.phone_outlined,
                            'Phone',
                            _safeText(member.phone, fallback: 'N/A'),
                          ),

                          const SizedBox(height: 12),

                          _buildModalInfoRow(
                            Icons.location_on_outlined,
                            'Location',
                            _safeText(member.location, fallback: 'N/A'),
                          ),

                          // ADMIN ROLE ACTIONS
                          if (_isAdmin) ...[
                            const SizedBox(height: 20),

                            Divider(
                              color: sacredGold.withValues(alpha: 0.25),
                            ),

                            const SizedBox(height: 12),

                            Row(
                              children: [
                                const Icon(
                                  Icons.admin_panel_settings_outlined,
                                  color: primaryPurple,
                                  size: 20,
                                ),
                                const SizedBox(width: 8),
                                const Expanded(
                                  child: Text(
                                    'ACCOUNT ROLE',
                                    style: TextStyle(
                                      color: Color(0xFF311242),
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 12),

                            if (authUid == null)
                              _buildUnlinkedAccountNotice(
                                entry: entry,
                                linkingAccount: linkingAccount,
                                onLink: () async {
                                  setDialogState(() {
                                    linkingAccount = true;
                                  });

                                  final linked =
                                  await _linkMemberToFirebaseAccount(
                                    entry,
                                  );

                                  if (!context.mounted) return;

                                  setDialogState(() {
                                    linkingAccount = false;
                                  });

                                  if (linked &&
                                      dialogContext.mounted) {
                                    Navigator.pop(dialogContext);
                                  }
                                },
                              )
                            else
                              FutureBuilder<String?>(
                                future: roleFuture,
                                builder: (context, snapshot) {
                                  if (snapshot.connectionState ==
                                      ConnectionState.waiting) {
                                    return const Padding(
                                      padding: EdgeInsets.all(12),
                                      child: Center(
                                        child: CircularProgressIndicator(
                                          color: primaryPurple,
                                          strokeWidth: 2,
                                        ),
                                      ),
                                    );
                                  }

                                  if (snapshot.hasError ||
                                      snapshot.data == null) {
                                    return const Text(
                                      'Unable to retrieve this account role.',
                                      style: TextStyle(
                                        color: Colors.red,
                                        fontSize: 12,
                                      ),
                                    );
                                  }

                                  final role = snapshot.data!
                                      .toLowerCase()
                                      .trim();

                                  final isMember = role == 'member';
                                  final isAdmin = role == 'admin';

                                  return Column(
                                    children: [
                                      _buildRoleBadge(role),

                                      const SizedBox(height: 12),

                                      if (authUid ==
                                          _auth.currentUser?.uid)
                                        const Text(
                                          'You cannot change your own role.',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            color: Colors.red,
                                            fontSize: 11,
                                          ),
                                        )
                                      else if (isMember || isAdmin)
                                        if (entry.collectionName ==
                                            'members')
                                          SizedBox(
                                            width: double.infinity,
                                            child: ElevatedButton.icon(
                                              onPressed: changingRole
                                                  ? null
                                                  : () async {
                                                final confirmed =
                                                await _confirmRoleChange(
                                                  name: memberName,
                                                  currentRole: role,
                                                );

                                                if (!confirmed ||
                                                    !context.mounted) {
                                                  return;
                                                }

                                                setDialogState(() {
                                                  changingRole = true;
                                                });

                                                final success =
                                                await _changeMemberRole(
                                                  uid: authUid,
                                                  targetRole: isMember
                                                      ? 'admin'
                                                      : 'member',
                                                  memberName: memberName,
                                                  memberDocumentId:
                                                  entry.documentId,
                                                );

                                                if (!context.mounted) {
                                                  return;
                                                }

                                                setDialogState(() {
                                                  changingRole = false;

                                                  if (success) {
                                                    roleFuture =
                                                        _getCurrentRole(
                                                          authUid,
                                                        );
                                                  }
                                                });
                                              },
                                              icon: changingRole
                                                  ? const SizedBox(
                                                width: 17,
                                                height: 17,
                                                child:
                                                CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                  color: Colors.white,
                                                ),
                                              )
                                                  : Icon(
                                                isMember
                                                    ? Icons
                                                    .admin_panel_settings_rounded
                                                    : Icons.person_rounded,
                                              ),
                                              label: Text(
                                                changingRole
                                                    ? 'Updating role...'
                                                    : isMember
                                                    ? 'PROMOTE TO ADMIN'
                                                    : 'RETURN TO MEMBER',
                                              ),
                                              style: ElevatedButton.styleFrom(
                                                backgroundColor: isMember
                                                    ? primaryPurple
                                                    : sacredGoldDark,
                                                foregroundColor: Colors.white,
                                                padding:
                                                const EdgeInsets.symmetric(
                                                  vertical: 14,
                                                ),
                                                shape:
                                                RoundedRectangleBorder(
                                                  borderRadius:
                                                  BorderRadius.circular(14),
                                                ),
                                              ),
                                            ),
                                          )
                                        else
                                          const Text(
                                            'Link this approved request to a members record before changing privileges.',
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              color: Color(0xFF92400E),
                                              fontSize: 11,
                                            ),
                                          )
                                      else
                                        Text(
                                          'Role "$role" cannot be changed using this action.',
                                          textAlign: TextAlign.center,
                                          style: const TextStyle(
                                            color: Colors.red,
                                            fontSize: 11,
                                          ),
                                        ),
                                    ],
                                  );
                                },
                              ),
                          ],

                          const SizedBox(height: 22),

                          // Preserve existing member selection functionality.
                          SizedBox(
                            width: double.infinity,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: primaryPurple,
                                elevation: 4,
                                shadowColor:
                                primaryPurple.withValues(alpha: 0.5),
                                padding:
                                const EdgeInsets.symmetric(vertical: 14),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              onPressed: () {
                                Navigator.pop(dialogContext);
                                widget.onSelectMember(member);
                              },
                              child: const Text(
                                'SELECT MEMBER',
                                style: TextStyle(
                                  fontFamily: 'serif',
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  letterSpacing: 1.2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // UNLINKED ACCOUNT NOTICE
  // ============================================================

  Widget _buildUnlinkedAccountNotice({
    required _MemberEntry entry,
    required bool linkingAccount,
    required Future<void> Function() onLink,
  }) {
    final canLink = entry.collectionName == 'members';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.orange.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: Colors.orange.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.link_off_rounded,
                color: Colors.orange,
                size: 19,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  canLink
                      ? 'This directory record is not linked to a Firebase user account. Link the member account to manage privileges.'
                      : 'This is an approved membership request. It must first exist in the members collection before it can be linked.',
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF92400E),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          if (canLink) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: linkingAccount ? null : onLink,
                icon: linkingAccount
                    ? const SizedBox(
                  height: 16,
                  width: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
                    : const Icon(Icons.link_rounded, size: 18),
                label: Text(
                  linkingAccount
                      ? 'LINKING ACCOUNT...'
                      : 'LINK FIREBASE ACCOUNT',
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: primaryPurple,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 12),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ============================================================
  // ROLE BADGE
  // ============================================================

  Widget _buildRoleBadge(String role) {
    final isAdmin = role == 'admin';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: 14,
        vertical: 11,
      ),
      decoration: BoxDecoration(
        color: isAdmin
            ? sacredGold.withValues(alpha: 0.12)
            : primaryPurple.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isAdmin
              ? sacredGold
              : primaryPurple.withValues(alpha: 0.3),
        ),
      ),
      child: Row(
        children: [
          Icon(
            isAdmin
                ? Icons.admin_panel_settings_rounded
                : Icons.person_rounded,
            color: isAdmin ? sacredGoldDark : primaryPurple,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              role.toUpperCase(),
              style: TextStyle(
                fontWeight: FontWeight.bold,
                letterSpacing: 1,
                color: isAdmin ? sacredGoldDark : primaryPurple,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // HELPERS
  // ============================================================

  String _initials(Object? value) {
    final name = _safeText(value, fallback: 'M');

    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .toList();

    if (parts.isEmpty) return 'M';

    return parts
        .take(2)
        .map((part) => part[0])
        .join()
        .toUpperCase();
  }

  void _showSnackBar(
      String message, {
        bool isError = false,
      }) {
    if (!mounted) return;

    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor:
          isError ? Colors.red.shade800 : primaryPurple,
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Widget _buildModalInfoRow(
      IconData icon,
      String label,
      Object? value,
      ) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: sacredGold.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 16,
            color: sacredGoldDark,
          ),
        ),
        const SizedBox(width: 12),
        Text(
          '$label: ',
          style: TextStyle(
            fontFamily: 'serif',
            color: const Color(0xFF581C87).withValues(alpha: 0.7),
            fontWeight: FontWeight.w600,
            fontSize: 13,
          ),
        ),
        Expanded(
          child: Text(
            _safeText(value, fallback: 'N/A'),
            style: const TextStyle(
              color: Color(0xFF1E1B4B),
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildInfoRow(IconData icon, Object? value) {
    return Row(
      children: [
        Icon(
          icon,
          size: 14,
          color: sacredGoldDark,
        ),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            _safeText(value, fallback: 'N/A'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Color(0xFF4C1D95),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  // ============================================================
  // MAIN DIRECTORY
  // ============================================================

  @override
  Widget build(BuildContext context) {
    final query = searchTerm.trim().toLowerCase();

    final filteredMembers = membersList.where((entry) {
      final member = entry.member;

      final name = _safeText(member.name);
      final email = _safeText(member.email);
      final phone = _safeText(member.phone);
      final location = _safeText(member.location);
      final department = _departmentOf(member);

      final matchesSearch =
          name.toLowerCase().contains(query) ||
              email.toLowerCase().contains(query) ||
              phone.toLowerCase().contains(query) ||
              location.toLowerCase().contains(query);

      final matchesDepartment =
          selectedDepartment == 'all' ||
              department.toLowerCase() ==
                  selectedDepartment.toLowerCase();

      return matchesSearch && matchesDepartment;
    }).toList();

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: deepBgGradientStart,
      appBar: AppBar(
        title: const Text(
          'MEMBERS DIRECTORY',
          style: TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.bold,
            color: cardBgStart,
            letterSpacing: 1.5,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: cardBgStart,
          ),
          onPressed: widget.onBack,
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              deepBgGradientStart,
              deepBgGradientEnd,
              Color(0xFF1E1B4B),
            ],
          ),
        ),
        child: SafeArea(
          child: _checkingAdmin || isLoading
              ? const Center(
            child: CircularProgressIndicator(
              color: sacredGoldLight,
            ),
          )
              : !_isAdmin
              ? _buildUnauthorizedView()
              : Column(
            children: [
              _buildSearchAndFilter(),
              Expanded(
                child: filteredMembers.isEmpty
                    ? _buildEmptyState()
                    : _buildMembersList(filteredMembers),
              ),
              _buildBottomSummary(filteredMembers.length),
            ],
          ),
        ),
      ),
    );
  }

  // ============================================================
  // SEARCH AND FILTER
  // ============================================================

  Widget _buildSearchAndFilter() {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: sacredGold.withValues(alpha: 0.3),
          width: 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.25),
            blurRadius: 16,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              decoration: BoxDecoration(
                color: _isSearchFocused
                    ? primaryPurple.withValues(alpha: 0.25)
                    : Colors.white.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: _isSearchFocused
                      ? sacredGoldLight
                      : Colors.transparent,
                ),
              ),
              child: TextField(
                controller: _searchController,
                focusNode: _searchFocusNode,
                style: const TextStyle(
                  color: cardBgStart,
                  fontWeight: FontWeight.w500,
                ),
                decoration: InputDecoration(
                  prefixIcon: Icon(
                    Icons.search,
                    color: _isSearchFocused
                        ? sacredGoldLight
                        : Colors.white.withValues(alpha: 0.5),
                  ),
                  hintText: 'Search directory...',
                  hintStyle: TextStyle(
                    fontFamily: 'serif',
                    color: Colors.white.withValues(alpha: 0.4),
                    fontSize: 13,
                  ),
                  border: InputBorder.none,
                  contentPadding:
                  const EdgeInsets.symmetric(vertical: 12),
                ),
                onChanged: (value) {
                  setState(() {
                    searchTerm = value;
                  });
                },
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: sacredGold.withValues(alpha: 0.25),
              ),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: selectedDepartment,
                dropdownColor: const Color(0xFF1E1B4B),
                icon: const Icon(
                  Icons.filter_list_rounded,
                  color: sacredGoldLight,
                ),
                borderRadius: BorderRadius.circular(16),
                items: departmentsList.map((department) {
                  return DropdownMenuItem(
                    value: department,
                    child: Text(
                      department == 'all' ? 'All' : department,
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: cardBgStart,
                      ),
                    ),
                  );
                }).toList(),
                onChanged: (value) {
                  if (value == null) return;

                  setState(() {
                    selectedDepartment = value;
                  });
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ============================================================
  // EMPTY STATE
  // ============================================================

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.person_search_outlined,
            size: 48,
            color: sacredGold.withValues(alpha: 0.5),
          ),
          const SizedBox(height: 12),
          Text(
            'No members found matching criteria.',
            style: TextStyle(
              fontFamily: 'serif',
              color: Colors.white.withValues(alpha: 0.7),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildUnauthorizedView() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(
              Icons.lock_outline_rounded,
              color: sacredGoldLight,
              size: 54,
            ),
            const SizedBox(height: 16),
            const Text(
              'Administrator access required',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'You are not authorised to access the members directory.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: Colors.white.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: widget.onBack,
              child: const Text('Go Back'),
            ),
          ],
        ),
      ),
    );
  }

  // ============================================================
  // MEMBER LIST
  // ============================================================

  Widget _buildMembersList(List<_MemberEntry> filteredMembers) {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 4,
      ),
      itemCount: filteredMembers.length,
      itemBuilder: (context, index) {
        final entry = filteredMembers[index];
        final member = entry.member;

        final name = _safeText(
          member.name,
          fallback: 'Unnamed Member',
        );

        final email = _safeText(member.email);
        final phone = _safeText(member.phone);
        final location = _safeText(
          member.location,
          fallback: 'N/A',
        );
        final department = _departmentOf(member);
        final role = _roleOf(member);

        final isAdmin = role == 'admin';

        return CenteredAnimatedCard(
          index: index,
          child: Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [cardBgStart, cardBgEnd],
              ),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: sacredGold.withValues(alpha: 0.3),
                width: 1,
              ),
              boxShadow: [
                BoxShadow(
                  color: sacredGold.withValues(alpha: 0.12),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _showMemberDetailsModal(entry),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: sacredGold.withValues(alpha: 0.3),
                              blurRadius: 10,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: CircleAvatar(
                          radius: 26,
                          backgroundColor: const Color(0xFF311242),
                          child: Text(
                            _initials(name),
                            style: const TextStyle(
                              fontFamily: 'serif',
                              color: sacredGoldLight,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Text(
                                    name,
                                    style: const TextStyle(
                                      fontFamily: 'serif',
                                      fontSize: 17,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF2A0A3B),
                                      letterSpacing: 0.2,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: isAdmin
                                        ? sacredGold.withValues(alpha: 0.18)
                                        : primaryPurple.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(
                                      color: isAdmin
                                          ? sacredGold
                                          : primaryPurple.withValues(
                                        alpha: 0.4,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    role.toUpperCase(),
                                    style: TextStyle(
                                      fontFamily: 'serif',
                                      color: isAdmin
                                          ? sacredGoldDark
                                          : primaryPurple,
                                      fontSize: 10,
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 0.8,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: primaryPurple.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                department,
                                style: const TextStyle(
                                  fontFamily: 'serif',
                                  color: primaryPurple,
                                  fontWeight: FontWeight.w700,
                                  fontSize: 11,
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            _buildInfoRow(
                              Icons.location_on_outlined,
                              location,
                            ),
                            const SizedBox(height: 4),
                            _buildInfoRow(
                              Icons.email_outlined,
                              email,
                            ),
                            const SizedBox(height: 4),
                            _buildInfoRow(
                              Icons.phone_outlined,
                              phone,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ============================================================
  // BOTTOM SUMMARY
  // ============================================================

  Widget _buildBottomSummary(int filteredCount) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 12),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.05),
        border: Border(
          top: BorderSide(
            color: sacredGold.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
      ),
      child: Text(
        'Showing $filteredCount of ${membersList.length} members',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'serif',
          color: cardBgStart.withValues(alpha: 0.85),
          fontSize: 12,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.5,
        ),
      ),
    );
  }
}

// ============================================================
// CENTER-ANIMATED CARD WRAPPER
// ============================================================

class CenteredAnimatedCard extends StatefulWidget {
  final Widget child;
  final int index;

  const CenteredAnimatedCard({
    super.key,
    required this.child,
    required this.index,
  });

  @override
  State<CenteredAnimatedCard> createState() =>
      _CenteredAnimatedCardState();
}

class _CenteredAnimatedCardState extends State<CenteredAnimatedCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _scaleAnimation;
  late final Animation<double> _fadeAnimation;

  @override
  void initState() {
    super.initState();

    _controller = AnimationController(
      duration: const Duration(milliseconds: 380),
      vsync: this,
    );

    _scaleAnimation = Tween<double>(
      begin: 0.9,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeOutCubic,
      ),
    );

    _fadeAnimation = Tween<double>(
      begin: 0.0,
      end: 1.0,
    ).animate(
      CurvedAnimation(
        parent: _controller,
        curve: Curves.easeIn,
      ),
    );

    Future.delayed(
      Duration(milliseconds: widget.index * 40),
          () {
        if (mounted) {
          _controller.forward();
        }
      },
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _fadeAnimation,
      child: ScaleTransition(
        scale: _scaleAnimation,
        child: widget.child,
      ),
    );
  }
}