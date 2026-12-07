import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:file_picker/file_picker.dart';
import 'package:excel/excel.dart' hide Border;
import 'package:archive/archive.dart';
import 'package:xml/xml.dart';
import 'package:url_launcher/url_launcher.dart';

import 'model/member.dart';
import 'services/member_ocr.dart' as member_ocr;

enum MemberFormMode { add, request }

class MemberListScreen extends StatelessWidget {
  const MemberListScreen({super.key});

  static const Color primaryPurple = Color(0xFF6D28D9);
  static const Color deepBgGradientStart = Color(0xFF2E1065);
  static const Color deepBgGradientEnd = Color(0xFF4C1D95);
  static const Color cardBgStart = Color(0xFFFFFDF8);
  static const Color sacredGold = Color(0xFFD97706);
  static const Color sacredGoldLight = Color(0xFFFBBF24);

  void _navigateToAddMember(BuildContext context, MemberFormMode mode) {
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AddMemberScreen(
          mode: mode,
          onBack: () => Navigator.pop(context),
          onSave: (member) async {
            final collection = mode == MemberFormMode.add
                ? 'members'
                : 'membership_requests';

            await FirebaseFirestore.instance
                .collection(collection)
                .doc(member.id)
                .set(member.toMap());
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text(
          'MEMBERSHIP MANAGEMENT',
          style: TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.bold,
            color: cardBgStart,
            letterSpacing: 1.5,
            fontSize: 18,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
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
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.08),
                      border: Border.all(
                        color: sacredGold.withOpacity(0.4),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.groups_rounded,
                      size: 56,
                      color: sacredGoldLight,
                    ),
                  ),
                  const SizedBox(height: 28),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: sacredGold,
                        foregroundColor: cardBgStart,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      icon: const Icon(Icons.person_add),
                      label: const Text(
                        'ADD MEMBER (ADMIN)',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          letterSpacing: 1.2,
                        ),
                      ),
                      onPressed: () => _navigateToAddMember(
                        context,
                        MemberFormMode.add,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: cardBgStart,
                        side: BorderSide(
                          color: sacredGoldLight.withOpacity(0.6),
                          width: 1.5,
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        backgroundColor: Colors.white.withOpacity(0.06),
                      ),
                      icon: const Icon(
                        Icons.request_page,
                        color: sacredGoldLight,
                      ),
                      label: const Text(
                        'REQUEST MEMBERSHIP (USER)',
                        style: TextStyle(
                          fontFamily: 'serif',
                          fontWeight: FontWeight.bold,
                          fontSize: 14,
                          letterSpacing: 1.2,
                        ),
                      ),
                      onPressed: () => _navigateToAddMember(
                        context,
                        MemberFormMode.request,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class AddMemberScreen extends StatefulWidget {
  final VoidCallback onBack;
  final Function(Member) onSave;
  final MemberFormMode mode;

  const AddMemberScreen({
    super.key,
    required this.onBack,
    required this.onSave,
    required this.mode,
  });

  @override
  State<AddMemberScreen> createState() => _AddMemberScreenState();
}

class _AddMemberScreenState extends State<AddMemberScreen> {
  final _formKey = GlobalKey<FormState>();

  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _phoneController = TextEditingController();
  final _locationController = TextEditingController();
  final _occupationController = TextEditingController();

  String department = '';
  String gender = '';
  String maritalStatus = '';
  String dateOfBirth = '';

  bool _saving = false;
  bool _importing = false;

  bool _createLoginAccount = true;
  bool _createAccountsForBulkImport = true;

  List<Map<String, String>> _previewRecords = [];

  static const int _maxImportSize = 15 * 1024 * 1024;

  static const Color primaryPurple = Color(0xFF6D28D9);
  static const Color deepBgGradientStart = Color(0xFF2E1065);
  static const Color deepBgGradientEnd = Color(0xFF4C1D95);
  static const Color cardBgStart = Color(0xFFFFFDF8);
  static const Color cardBgEnd = Color(0xFFFAF5E8);
  static const Color sacredGold = Color(0xFFD97706);
  static const Color sacredGoldDark = Color(0xFFB45309);

  final List<String> departments = [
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
  ];

  final List<String> genders = ['Male', 'Female'];

  final List<String> maritalStatuses = [
    'Single',
    'Married',
    'Divorced',
    'Widowed',
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    _phoneController.dispose();
    _locationController.dispose();
    _occupationController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------
  // CONTACT NORMALIZATION
  // ---------------------------------------------------------

  String _normalisePhone(String phone) {
    var digits = phone.replaceAll(RegExp(r'\D'), '');

    // Convert Kenyan local format, e.g. 0712345678, to 254712345678.
    if (digits.startsWith('0') && digits.length == 10) {
      digits = '254${digits.substring(1)}';
    }

    // Convert 7XXXXXXXX or 1XXXXXXXX to Kenyan international format.
    if ((digits.startsWith('7') || digits.startsWith('1')) &&
        digits.length == 9) {
      digits = '254$digits';
    }

    return digits;
  }

  String _normaliseEmail(String email) {
    return email.trim().toLowerCase();
  }

  bool _hasValidPhone(String phone) {
    final digits = phone.replaceAll(RegExp(r'\D'), '');
    return digits.length >= 9 && digits.length <= 15;
  }

  // ---------------------------------------------------------
  // FIREBASE MEMBER ACCOUNT CREATION
  // ---------------------------------------------------------

  Future<String?> _createMemberLoginAccount(Member member) async {
    final email = _normaliseEmail(member.email);
    final phone = member.phone.trim();

    if (email.isEmpty && phone.isEmpty) {
      return 'A member must have an email address or phone number '
          'to create a login account.';
    }

    try {
      final functions = FirebaseFunctions.instanceFor(
        region: 'us-central1',
      );

      final callable = functions.httpsCallable('createMemberAccount');

      await callable.call({
        'memberId': member.id,
        'email': email,
        'phone': phone,
        'name': member.name.trim(),
      });

      // Email-based account: send password setup email.
      if (email.isNotEmpty) {
        try {
          await FirebaseAuth.instance.sendPasswordResetEmail(
            email: email,
          );

          return null;
        } on FirebaseAuthException catch (e) {
          debugPrint(
            'Password setup email failed: ${e.code} - ${e.message}',
          );

          return 'The login account was created, but the password '
              'setup email could not be sent. You can resend it later.';
        }
      }

      // Phone-only account: the member will use Firebase Phone Auth OTP.
      return null;
    } on FirebaseFunctionsException catch (e) {
      debugPrint(
        'Member account creation failed: ${e.code} - ${e.message}',
      );

      return e.message ?? 'Could not create the member login account.';
    } catch (e) {
      debugPrint('Unexpected account creation error: $e');
      return 'An unexpected error occurred while creating the account.';
    }
  }

  /// Returns:
  /// sent     - Account created and password setup email sent.
  /// created  - Account created, but no email invitation was needed.
  /// failed   - Account creation or email invitation failed.
  Future<String> _createBulkMemberAccount({
    required String memberId,
    required String name,
    required String email,
    required String phone,
  }) async {
    final normalizedEmail = _normaliseEmail(email);
    final normalizedPhone = phone.trim();

    if (normalizedEmail.isEmpty && normalizedPhone.isEmpty) {
      return 'failed';
    }

    try {
      final functions = FirebaseFunctions.instanceFor(
        region: 'us-central1',
      );

      final callable = functions.httpsCallable('createMemberAccount');

      await callable.call({
        'memberId': memberId,
        'email': normalizedEmail,
        'phone': normalizedPhone,
        'name': name.trim(),
      });

      if (normalizedEmail.isEmpty) {
        return 'created';
      }

      try {
        await FirebaseAuth.instance.sendPasswordResetEmail(
          email: normalizedEmail,
        );

        return 'sent';
      } on FirebaseAuthException catch (e) {
        debugPrint(
          'Account created, but invitation email failed for '
              '$normalizedEmail: ${e.code} - ${e.message}',
        );

        return 'failed';
      }
    } on FirebaseFunctionsException catch (e) {
      debugPrint(
        'Account creation failed for $normalizedEmail: '
            '${e.code} - ${e.message}',
      );

      return 'failed';
    } catch (e) {
      debugPrint(
        'Bulk account creation failed for $normalizedEmail: $e',
      );

      return 'failed';
    }
  }

  // ---------------------------------------------------------
  // IMPORT HELPERS
  // ---------------------------------------------------------

  String _normalise(String value) {
    return value
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]'), '');
  }

  String _valueFor(
      List<String> row,
      Map<String, int> columns,
      List<String> aliases,
      ) {
    for (final alias in aliases) {
      final index = columns[_normalise(alias)];

      if (index != null && index < row.length) {
        return row[index].trim();
      }
    }

    return '';
  }

  Map<String, int> _findColumns(List<String> headers) {
    final result = <String, int>{};

    for (var i = 0; i < headers.length; i++) {
      result[_normalise(headers[i])] = i;
    }

    return result;
  }

  bool _looksLikeHeader(List<String> row) {
    final values = row.map(_normalise).toList();

    return values.any(
          (value) => [
        'name',
        'fullname',
        'membername',
        'firstname',
      ].contains(value),
    );
  }

  List<Map<String, String>> _recordsFromRows(
      List<List<String>> rows,
      ) {
    if (rows.isEmpty) return [];

    final headerIndex = rows.indexWhere(_looksLikeHeader);

    if (headerIndex == -1) {
      throw Exception(
        'Could not identify a column header. '
            'Include columns such as Name, Phone and Email.',
      );
    }

    final columns = _findColumns(rows[headerIndex]);
    final records = <Map<String, String>>[];

    for (var i = headerIndex + 1; i < rows.length; i++) {
      final row = rows[i];

      if (row.every((cell) => cell.trim().isEmpty)) {
        continue;
      }

      final record = <String, String>{
        'name': _valueFor(row, columns, [
          'name',
          'full name',
          'member name',
          'fullname',
          'first name',
        ]),
        'email': _valueFor(row, columns, [
          'email',
          'email address',
          'e-mail',
        ]),
        'phone': _valueFor(row, columns, [
          'phone',
          'phone number',
          'mobile',
          'telephone',
          'contact',
        ]),
        'department': _valueFor(row, columns, [
          'department',
          'ministry',
          'group',
          'fellowship',
        ]),
        'location': _valueFor(row, columns, [
          'location',
          'residence',
          'address',
        ]),
        'occupation': _valueFor(row, columns, [
          'occupation',
          'profession',
          'job',
        ]),
        'gender': _valueFor(row, columns, ['gender', 'sex']),
        'maritalStatus': _valueFor(row, columns, [
          'marital status',
          'maritalstatus',
        ]),
        'dateOfBirth': _valueFor(row, columns, [
          'date of birth',
          'dob',
          'birth date',
        ]),
      };

      if (record['name']!.isNotEmpty) {
        records.add(record);
      }
    }

    return records;
  }

  Future<List<List<String>>> _readExcel(Uint8List bytes) async {
    final excel = Excel.decodeBytes(bytes);

    if (excel.tables.isEmpty) {
      throw Exception('The spreadsheet contains no readable sheets.');
    }

    final sheet = excel.tables.values.first;

    if (sheet == null) return [];

    return sheet.rows.map((row) {
      return row.map(
            (cell) => cell?.value?.toString() ?? '',
      ).toList();
    }).toList();
  }

  Future<List<List<String>>> _readWord(Uint8List bytes) async {
    final archive = ZipDecoder().decodeBytes(bytes);
    final documentFile = archive.findFile('word/document.xml');

    if (documentFile == null) {
      throw Exception('Could not find Word document content.');
    }

    final xmlString = utf8.decode(
      documentFile.content as List<int>,
      allowMalformed: true,
    );

    final document = XmlDocument.parse(xmlString);
    final rows = <List<String>>[];

    final tableRows = document.descendants.where(
          (element) => element is XmlElement && element.name.local == 'tr',
    );

    for (final tableRow in tableRows) {
      final cells = tableRow.children.where(
            (element) => element is XmlElement && element.name.local == 'tc',
      );

      final values = <String>[];

      for (final cell in cells) {
        final textNodes = cell.descendants.where(
              (element) => element is XmlElement && element.name.local == 't',
        );

        values.add(
          textNodes.map((element) => element.innerText).join(' ').trim(),
        );
      }

      if (values.isNotEmpty) {
        rows.add(values);
      }
    }

    if (rows.isNotEmpty) return rows;

    final paragraphs = document.descendants.where(
          (element) => element is XmlElement && element.name.local == 'p',
    );

    for (final paragraph in paragraphs) {
      final textNodes = paragraph.descendants.where(
            (element) => element is XmlElement && element.name.local == 't',
      );

      final line = textNodes
          .map((element) => element.innerText)
          .join(' ')
          .trim();

      if (line.isNotEmpty) {
        rows.add(line.split(RegExp(r'\t+|[,;|]')));
      }
    }

    return rows;
  }

  List<List<String>> _parseCsv(String input) {
    final rows = <List<String>>[];
    var row = <String>[];
    final field = StringBuffer();
    var insideQuotes = false;

    for (var i = 0; i < input.length; i++) {
      final char = input[i];

      if (char == '"') {
        if (insideQuotes &&
            i + 1 < input.length &&
            input[i + 1] == '"') {
          field.write('"');
          i++;
        } else {
          insideQuotes = !insideQuotes;
        }
      } else if (char == ',' && !insideQuotes) {
        row.add(field.toString().trim());
        field.clear();
      } else if ((char == '\n' || char == '\r') && !insideQuotes) {
        if (char == '\r' &&
            i + 1 < input.length &&
            input[i + 1] == '\n') {
          i++;
        }

        row.add(field.toString().trim());
        field.clear();

        if (row.any((value) => value.isNotEmpty)) {
          rows.add(row);
        }

        row = [];
      } else {
        field.write(char);
      }
    }

    row.add(field.toString().trim());

    if (row.any((value) => value.isNotEmpty)) {
      rows.add(row);
    }

    return rows;
  }

  Future<List<List<String>>> _readPicture(String path) async {
    return member_ocr.readPicture(path);
  }

  // ---------------------------------------------------------
  // FILE SELECTION
  // ---------------------------------------------------------

  Future<void> _selectImportFile() async {
    if (_importing || _saving) return;

    try {
      final PlatformFile? file = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: [
          'xlsx',
          'csv',
          'docx',
          'jpg',
          'jpeg',
          'png',
        ],
      );

      if (file == null) return;
      if (!mounted) return;

      setState(() => _importing = true);

      final extension = (file.extension?.isNotEmpty == true
          ? file.extension!
          : file.name.split('.').last)
          .toLowerCase();

      final Uint8List bytes = await file.readAsBytes();

      if (bytes.isEmpty) {
        throw Exception('The selected file is empty.');
      }

      if (bytes.length > _maxImportSize) {
        throw Exception('File exceeds the maximum allowed size of 15 MB.');
      }

      List<List<String>> rows = [];

      switch (extension) {
        case 'xlsx':
          rows = await _readExcel(bytes);
          break;

        case 'csv':
          rows = _parseCsv(
            utf8.decode(bytes, allowMalformed: true),
          );
          break;

        case 'docx':
          rows = await _readWord(bytes);
          break;

        case 'jpg':
        case 'jpeg':
        case 'png':
          if (kIsWeb) {
            throw UnsupportedError(
              'Image OCR is not available in the browser yet. '
                  'Please use Excel, CSV or Word DOCX.',
            );
          }

          final path = file.path;

          if (path == null || path.isEmpty) {
            throw Exception('Could not access the selected image.');
          }

          rows = await _readPicture(path);
          break;

        default:
          throw Exception('Unsupported file format: $extension');
      }

      final records = _recordsFromRows(rows);

      if (records.isEmpty) {
        throw Exception('No member records were found in this file.');
      }

      if (!mounted) return;

      setState(() {
        _previewRecords = records;
        _importing = false;
      });

      await _showImportPreview(file.name);
    } catch (e) {
      if (!mounted) return;

      setState(() => _importing = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          backgroundColor: Colors.red.shade800,
          content: Text('Import failed: $e'),
        ),
      );
    }
  }

  // ---------------------------------------------------------
  // IMPORT PREVIEW
  // ---------------------------------------------------------

  Future<void> _showImportPreview(String filename) async {
    await showDialog(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('Review imported members'),
              content: SizedBox(
                width: double.maxFinite,
                height: 420,
                child: Column(
                  children: [
                    Text(
                      '$filename\n'
                          '${_previewRecords.length} records extracted',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    Expanded(
                      child: ListView.builder(
                        itemCount: _previewRecords.length,
                        itemBuilder: (context, index) {
                          final record = _previewRecords[index];
                          final name = record['name'] ?? '';

                          final contactDetails = [
                            record['phone'],
                            record['email'],
                          ]
                              .where(
                                (value) =>
                            value != null && value.isNotEmpty,
                          )
                              .join('\n');

                          return Card(
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor: primaryPurple,
                                child: Text(
                                  name.isNotEmpty
                                      ? name[0].toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              title: Text(name),
                              subtitle: Text(
                                contactDetails.isEmpty
                                    ? 'No contact details'
                                    : contactDetails,
                              ),
                              trailing: IconButton(
                                tooltip: 'Remove this record',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  color: Colors.red,
                                ),
                                onPressed: () {
                                  setState(() {
                                    _previewRecords.removeAt(index);
                                  });
                                  setDialogState(() {});
                                },
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'Review the records before importing. '
                          'Only records with a name will be saved.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('CANCEL'),
                ),
                ElevatedButton.icon(
                  onPressed: _previewRecords.isEmpty || _saving
                      ? null
                      : () async {
                    Navigator.pop(dialogContext);
                    await _saveImportedMembers();
                  },
                  icon: const Icon(Icons.cloud_upload_outlined),
                  label: const Text('IMPORT MEMBERS'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------
  // BULK IMPORT + ACCOUNT CREATION + INVITATIONS
  // ---------------------------------------------------------

  Future<void> _saveImportedMembers() async {
    if (_previewRecords.isEmpty || _saving) return;

    setState(() => _saving = true);

    try {
      final collection = FirebaseFirestore.instance.collection('members');
      final currentUser = FirebaseAuth.instance.currentUser;

      final addedBy = currentUser?.displayName ??
          currentUser?.email ??
          'Administrator';

      final existing = await collection.get();

      final existingEmails = <String>{};
      final existingPhones = <String>{};

      for (final doc in existing.docs) {
        final data = doc.data();

        final email = _normaliseEmail(
          (data['email'] ?? '').toString(),
        );

        final phone = _normalisePhone(
          (data['phone'] ?? '').toString(),
        );

        if (email.isNotEmpty) {
          existingEmails.add(email);
        }

        if (phone.isNotEmpty) {
          existingPhones.add(phone);
        }
      }

      var imported = 0;
      var duplicates = 0;

      final importedMembers = <Member>[];

      WriteBatch batch = FirebaseFirestore.instance.batch();
      var batchCount = 0;

      for (final record in _previewRecords) {
        final name = (record['name'] ?? '').trim();
        final email = _normaliseEmail(record['email'] ?? '');
        final phone = (record['phone'] ?? '').trim();

        if (name.isEmpty) continue;

        final normalizedPhone = _normalisePhone(phone);

        final duplicateEmail =
            email.isNotEmpty && existingEmails.contains(email);

        final duplicatePhone = normalizedPhone.isNotEmpty &&
            existingPhones.contains(normalizedPhone);

        if (duplicateEmail || duplicatePhone) {
          duplicates++;
          continue;
        }

        final docRef = collection.doc();

        final member = Member(
          id: docRef.id,
          name: name,
          email: email,
          phone: phone,
          department: (record['department'] ?? '').isEmpty
              ? 'Unassigned'
              : record['department']!,
          role: 'member',
          location: record['location'] ?? '',
          dateOfBirth: record['dateOfBirth'] ?? '',
          gender: record['gender'] ?? '',
          maritalStatus: record['maritalStatus'] ?? '',
          occupation: record['occupation'] ?? '',
          addedBy: addedBy,
        );

        batch.set(docRef, member.toMap());
        importedMembers.add(member);

        batchCount++;
        imported++;

        if (email.isNotEmpty) {
          existingEmails.add(email);
        }

        if (normalizedPhone.isNotEmpty) {
          existingPhones.add(normalizedPhone);
        }

        if (batchCount == 500) {
          await batch.commit();
          batch = FirebaseFirestore.instance.batch();
          batchCount = 0;
        }
      }

      if (batchCount > 0) {
        await batch.commit();
      }

      // -----------------------------------------------------
      // CREATE INDIVIDUAL LOGIN ACCOUNTS
      // -----------------------------------------------------

      var accountsCreated = 0;
      var invitationsSent = 0;
      var phoneAccountsCreated = 0;
      var accountFailures = 0;
      var membersWithoutContact = 0;

      if (_createAccountsForBulkImport) {
        for (final member in importedMembers) {
          if (!mounted) break;

          final email = _normaliseEmail(member.email);
          final phone = member.phone.trim();

          if (email.isEmpty && phone.isEmpty) {
            membersWithoutContact++;
            continue;
          }

          final result = await _createBulkMemberAccount(
            memberId: member.id,
            name: member.name,
            email: email,
            phone: phone,
          );

          if (result == 'sent') {
            accountsCreated++;
            invitationsSent++;
          } else if (result == 'created') {
            accountsCreated++;
            phoneAccountsCreated++;
          } else {
            accountFailures++;
          }
        }
      }

      if (!mounted) return;

      setState(() {
        _saving = false;
        _previewRecords = [];
      });

      await showDialog(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Import completed'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.check_circle,
                  color: Colors.green,
                  size: 48,
                ),
                const SizedBox(height: 12),
                _resultRow(
                  'Members imported',
                  imported.toString(),
                  Colors.green,
                ),
                _resultRow(
                  'Duplicate records skipped',
                  duplicates.toString(),
                  Colors.orange,
                ),
                if (_createAccountsForBulkImport) ...[
                  const Divider(height: 24),
                  _resultRow(
                    'Login accounts created',
                    accountsCreated.toString(),
                    Colors.green,
                  ),
                  _resultRow(
                    'Password setup emails sent',
                    invitationsSent.toString(),
                    Colors.green,
                  ),
                  _resultRow(
                    'Phone-only accounts created',
                    phoneAccountsCreated.toString(),
                    Colors.green,
                  ),
                  _resultRow(
                    'Account/invitation failures',
                    accountFailures.toString(),
                    Colors.red,
                  ),
                  _resultRow(
                    'Members without contact details',
                    membersWithoutContact.toString(),
                    Colors.orange,
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Members with email addresses receive individual '
                        'password setup emails. Members with phone numbers '
                        'only can sign in using phone verification (OTP). '
                        'Members without contact details are imported without '
                        'login accounts.',
                    style: TextStyle(fontSize: 12),
                  ),
                ] else ...[
                  const SizedBox(height: 12),
                  const Text(
                    'Membership records were imported without creating '
                        'Firebase login accounts.',
                    style: TextStyle(fontSize: 12),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('DONE'),
            ),
          ],
        ),
      );
    } catch (e) {
      if (!mounted) return;

      setState(() => _saving = false);

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not import members: $e'),
        ),
      );
    }
  }

  Widget _resultRow(String label, String value, Color color) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          Text(
            value,
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: color,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // WELCOME COMMUNICATION HELPERS
  // ---------------------------------------------------------

  Future<void> _sendWelcomeEmail(Map<String, String> record) async {
    final email = (record['email'] ?? '').trim();

    if (email.isEmpty) {
      _showMessage('This member does not have an email address.');
      return;
    }

    final name = record['name'] ?? 'Member';

    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {
        'subject': 'Welcome to Word & Prayer for All Nations',
        'body': 'Dear $name,\n\n'
            'Welcome to Word & Prayer for All Nations!\n\n'
            'We are delighted to have you as part of our church family.\n\n'
            'May God bless you abundantly.\n\n'
            'Word & Prayer for All Nations',
      },
    );

    if (!await launchUrl(uri)) {
      _showMessage('Could not open an email application.');
    }
  }

  Future<void> _sendWelcomeSms(Map<String, String> record) async {
    final phone = (record['phone'] ?? '').trim();

    if (phone.isEmpty) {
      _showMessage('This member does not have a phone number.');
      return;
    }

    final name = record['name'] ?? 'Member';

    final uri = Uri(
      scheme: 'sms',
      path: phone,
      queryParameters: {
        'body': 'Dear $name, welcome to Word & Prayer for All Nations! '
            'We are delighted to have you as part of our church family. '
            'God bless you.',
      },
    );

    if (!await launchUrl(uri)) {
      _showMessage('Could not open an SMS application.');
    }
  }

  void _showMessage(String message) {
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // ---------------------------------------------------------
  // FORM DECORATION
  // ---------------------------------------------------------

  InputDecoration _buildInputDecoration(
      String label,
      IconData icon,
      ) {
    return InputDecoration(
      labelText: label,
      labelStyle: TextStyle(
        fontFamily: 'serif',
        color: sacredGoldDark.withOpacity(0.85),
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      prefixIcon: Icon(
        icon,
        color: sacredGoldDark,
        size: 20,
      ),
      filled: true,
      fillColor: Colors.white.withOpacity(0.7),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: 16,
        vertical: 14,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: sacredGold.withOpacity(0.3),
        ),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: primaryPurple,
          width: 1.5,
        ),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Colors.redAccent,
        ),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(
          color: Colors.redAccent,
          width: 1.5,
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // MANUAL MEMBER REGISTRATION
  // ---------------------------------------------------------

  Future<void> _handleSave() async {
    if (_saving) return;

    if (!_formKey.currentState!.validate()) return;

    if (widget.mode == MemberFormMode.add && department.isEmpty) {
      _showMessage('Please select a department.');
      return;
    }

    setState(() => _saving = true);

    try {
      final currentUser = FirebaseAuth.instance.currentUser;

      final addedBy = currentUser?.displayName ??
          currentUser?.email ??
          'Unknown';

      final member = Member(
        id: DateTime.now().microsecondsSinceEpoch.toString(),
        name: _nameController.text.trim(),
        email: _normaliseEmail(_emailController.text),
        phone: _phoneController.text.trim(),
        department: department,
        role: 'member',
        location: _locationController.text.trim(),
        dateOfBirth: dateOfBirth,
        gender: gender,
        maritalStatus: maritalStatus,
        occupation: _occupationController.text.trim(),
        addedBy: addedBy,
      );

      // Save the member record first.
      await Future.sync(() => widget.onSave(member));

      String? accountError;

      if (widget.mode == MemberFormMode.add && _createLoginAccount) {
        accountError = await _createMemberLoginAccount(member);
      }

      if (!mounted) return;

      String message;
      Color messageColor;

      if (widget.mode == MemberFormMode.request) {
        message = 'Membership request submitted successfully!';
        messageColor = const Color(0xFF1E1B4B);
      } else if (!_createLoginAccount) {
        message = 'Member registered successfully. '
            'No login account was created.';
        messageColor = const Color(0xFF1E1B4B);
      } else if (accountError == null) {
        if (member.email.trim().isNotEmpty) {
          message = 'Member registered successfully! '
              'Password setup email sent to ${member.email}.';
        } else {
          message = 'Member registered and phone login account created. '
              'The member can sign in using phone verification (OTP).';
        }

        messageColor = const Color(0xFF1E1B4B);
      } else {
        message = 'Member registered, but login setup needs attention: '
            '$accountError';
        messageColor = Colors.orange.shade900;
      }

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 8),
          backgroundColor: messageColor,
          content: Text(
            message,
            style: const TextStyle(
              color: cardBgStart,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      );

      widget.onBack();
    } catch (e) {
      if (!mounted) return;
      _showMessage('Could not save member: $e');
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  // ---------------------------------------------------------
  // ACCOUNT CREATION OPTION - MANUAL REGISTRATION
  // ---------------------------------------------------------

  Widget _buildAccountCreationOption() {
    if (widget.mode != MemberFormMode.add) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FE),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: primaryPurple.withOpacity(0.25),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          value: _createLoginAccount,
          activeColor: primaryPurple,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 4,
          ),
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Create Firebase Login Account',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF311242),
              fontSize: 13,
            ),
          ),
          subtitle: const Text(
            'Create an individual login account. Members with email '
                'receive a password setup email. Members with phone only '
                'can sign in using OTP verification.',
            style: TextStyle(
              fontSize: 11,
              color: Color(0xFF4C1D95),
            ),
          ),
          onChanged: _saving
              ? null
              : (value) {
            setState(() {
              _createLoginAccount = value ?? false;
            });
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // BULK ACCOUNT CREATION OPTION
  // ---------------------------------------------------------

  Widget _buildBulkAccountOption() {
    if (widget.mode != MemberFormMode.add) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: primaryPurple.withOpacity(0.2),
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          value: _createAccountsForBulkImport,
          activeColor: primaryPurple,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 4,
          ),
          controlAffinity: ListTileControlAffinity.leading,
          title: const Text(
            'Create Login Accounts & Send Invitations',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: Color(0xFF311242),
              fontSize: 12,
            ),
          ),
          subtitle: const Text(
            'Create an individual account for each imported member '
                'with an email address or phone number. Email members '
                'receive password setup emails; phone-only members use OTP.',
            style: TextStyle(
              fontSize: 11,
              color: Color(0xFF4C1D95),
            ),
          ),
          onChanged: _saving || _importing
              ? null
              : (value) {
            setState(() {
              _createAccountsForBulkImport = value ?? false;
            });
          },
        ),
      ),
    );
  }

  // ---------------------------------------------------------
  // IMPORT SECTION
  // ---------------------------------------------------------

  Widget _buildImportSection() {
    if (widget.mode != MemberFormMode.add) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFEDE9FE),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: primaryPurple.withOpacity(0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.upload_file,
                color: primaryPurple,
                size: 26,
              ),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'BULK MEMBER IMPORT',
                  style: TextStyle(
                    color: Color(0xFF311242),
                    fontWeight: FontWeight.bold,
                    fontSize: 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Import Excel (.xlsx), CSV and Word (.docx) files using '
                'Chrome, Firefox, Edge or Safari. Android and iOS also '
                'support picture OCR. Email and phone details are optional '
                'for imported membership records.',
            style: TextStyle(
              color: Color(0xFF4C1D95),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const [
              _ImportFormatChip(
                icon: Icons.table_chart,
                label: 'Excel / CSV',
              ),
              _ImportFormatChip(
                icon: Icons.description,
                label: 'Word DOCX',
              ),
              _ImportFormatChip(
                icon: Icons.image,
                label: 'JPG / PNG (Mobile OCR)',
              ),
            ],
          ),
          const SizedBox(height: 14),
          _buildBulkAccountOption(),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            child: ElevatedButton.icon(
              onPressed: _importing || _saving ? null : _selectImportFile,
              style: ElevatedButton.styleFrom(
                backgroundColor: primaryPurple,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: _importing
                  ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  color: Colors.white,
                ),
              )
                  : const Icon(Icons.folder_open),
              label: Text(
                _importing
                    ? 'EXTRACTING DETAILS...'
                    : 'SELECT FILE TO IMPORT',
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // COMMUNICATION SECTION
  // ---------------------------------------------------------

  Widget _buildCommunicationSection() {
    if (widget.mode != MemberFormMode.add) {
      return const SizedBox.shrink();
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF7E6),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: sacredGold.withOpacity(0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.mark_email_read_outlined,
                color: sacredGoldDark,
              ),
              SizedBox(width: 8),
              Text(
                'WELCOME COMMUNICATION',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF311242),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'You can prepare a personalised welcome email or SMS '
                'using the contact details provided.',
            style: TextStyle(fontSize: 12),
          ),
          const SizedBox(height: 8),
          const Text(
            'Automated delivery requires a configured email or SMS service. '
                'The SMS button opens the device messaging application.',
            style: TextStyle(
              fontSize: 11,
              color: Colors.black54,
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------
  // DROPDOWNS
  // ---------------------------------------------------------

  Widget _buildGenderDropdown() {
    return DropdownButtonFormField<String>(
      dropdownColor: cardBgStart,
      decoration: _buildInputDecoration(
        'Gender',
        Icons.wc_outlined,
      ),
      value: gender.isNotEmpty ? gender : null,
      items: genders.map((value) {
        return DropdownMenuItem(
          value: value,
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF1E1B4B),
            ),
          ),
        );
      }).toList(),
      onChanged: (value) {
        setState(() => gender = value ?? '');
      },
    );
  }

  Widget _buildMaritalDropdown() {
    return DropdownButtonFormField<String>(
      dropdownColor: cardBgStart,
      decoration: _buildInputDecoration(
        'Marital Status',
        Icons.favorite_border,
      ),
      value: maritalStatus.isNotEmpty ? maritalStatus : null,
      items: maritalStatuses.map((value) {
        return DropdownMenuItem(
          value: value,
          child: Text(
            value,
            style: const TextStyle(
              color: Color(0xFF1E1B4B),
            ),
          ),
        );
      }).toList(),
      onChanged: (value) {
        setState(() => maritalStatus = value ?? '');
      },
    );
  }

  // ---------------------------------------------------------
  // MAIN BUILD
  // ---------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isAdmin = widget.mode == MemberFormMode.add;

    return Scaffold(
      extendBodyBehindAppBar: true,
      backgroundColor: deepBgGradientStart,
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back,
            color: cardBgStart,
          ),
          onPressed: widget.onBack,
        ),
        title: Text(
          isAdmin ? 'ADD NEW MEMBER' : 'MEMBERSHIP REQUEST',
          style: const TextStyle(
            fontFamily: 'serif',
            fontWeight: FontWeight.bold,
            color: cardBgStart,
            letterSpacing: 1.2,
            fontSize: 17,
          ),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        surfaceTintColor: Colors.transparent,
      ),
      body: Container(
        width: double.infinity,
        height: double.infinity,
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
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    cardBgStart,
                    cardBgEnd,
                  ],
                ),
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: sacredGold.withOpacity(0.4),
                  width: 1.5,
                ),
                boxShadow: [
                  BoxShadow(
                    color: sacredGold.withOpacity(0.15),
                    blurRadius: 20,
                    offset: const Offset(0, 8),
                  ),
                ],
              ),
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      isAdmin
                          ? 'Register a new church member or import a list of members.'
                          : 'Fill in your profile details to submit a membership request.',
                      style: TextStyle(
                        color: const Color(0xFF311242).withOpacity(0.75),
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 20),

                    _buildImportSection(),

                    if (isAdmin) ...[
                      const SizedBox(height: 18),
                      _buildCommunicationSection(),
                    ],

                    const SizedBox(height: 22),

                    TextFormField(
                      controller: _nameController,
                      style: const TextStyle(
                        color: Color(0xFF1E1B4B),
                      ),
                      decoration: _buildInputDecoration(
                        'Full Name *',
                        Icons.person_outline,
                      ),
                      validator: (value) {
                        if (value == null || value.trim().isEmpty) {
                          return 'Name is required';
                        }
                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

                    // EMAIL: OPTIONAL IF A PHONE NUMBER IS PROVIDED.
                    TextFormField(
                      controller: _emailController,
                      keyboardType: TextInputType.emailAddress,
                      style: const TextStyle(
                        color: Color(0xFF1E1B4B),
                      ),
                      decoration: _buildInputDecoration(
                        'Email (optional)',
                        Icons.email_outlined,
                      ),
                      validator: (value) {
                        final email = value?.trim() ?? '';
                        final phone = _phoneController.text.trim();

                        if (email.isEmpty && phone.isEmpty) {
                          return 'Enter an email address or phone number';
                        }

                        if (email.isNotEmpty) {
                          final emailRegex =
                          RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

                          if (!emailRegex.hasMatch(email)) {
                            return 'Enter a valid email address';
                          }
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

                    // PHONE: OPTIONAL IF AN EMAIL ADDRESS IS PROVIDED.
                    TextFormField(
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      style: const TextStyle(
                        color: Color(0xFF1E1B4B),
                      ),
                      decoration: _buildInputDecoration(
                        'Phone (optional)',
                        Icons.phone_outlined,
                      ),
                      validator: (value) {
                        final phone = value?.trim() ?? '';
                        final email = _emailController.text.trim();

                        if (phone.isEmpty && email.isEmpty) {
                          return 'Enter a phone number or email address';
                        }

                        if (phone.isNotEmpty && !_hasValidPhone(phone)) {
                          return 'Enter a valid phone number';
                        }

                        return null;
                      },
                    ),

                    const SizedBox(height: 16),

                    if (isAdmin) ...[
                      DropdownButtonFormField<String>(
                        dropdownColor: cardBgStart,
                        decoration: _buildInputDecoration(
                          'Department *',
                          Icons.church_outlined,
                        ),
                        value: department.isNotEmpty ? department : null,
                        items: departments.map((dept) {
                          return DropdownMenuItem(
                            value: dept,
                            child: Text(
                              dept,
                              style: const TextStyle(
                                color: Color(0xFF1E1B4B),
                              ),
                            ),
                          );
                        }).toList(),
                        onChanged: (value) {
                          setState(() => department = value ?? '');
                        },
                        validator: (value) {
                          if (value == null || value.isEmpty) {
                            return 'Required';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 16),
                    ],

                    TextFormField(
                      controller: _locationController,
                      style: const TextStyle(
                        color: Color(0xFF1E1B4B),
                      ),
                      decoration: _buildInputDecoration(
                        'Location',
                        Icons.location_on_outlined,
                      ),
                    ),

                    const SizedBox(height: 16),

                    TextFormField(
                      controller: _occupationController,
                      style: const TextStyle(
                        color: Color(0xFF1E1B4B),
                      ),
                      decoration: _buildInputDecoration(
                        'Occupation',
                        Icons.work_outline,
                      ),
                    ),

                    const SizedBox(height: 16),

                    _buildGenderDropdown(),

                    const SizedBox(height: 16),

                    _buildMaritalDropdown(),

                    if (isAdmin) ...[
                      const SizedBox(height: 18),
                      _buildAccountCreationOption(),
                    ],

                    const SizedBox(height: 28),

                    if (isAdmin) ...[
                      const Text(
                        'Imported members can also receive individual '
                            'account invitations after registration.',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF4C1D95),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: primaryPurple,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: _saving
                                ? const SizedBox(
                              height: 17,
                              width: 17,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                                : const Icon(
                              Icons.check_circle_outline,
                              size: 18,
                            ),
                            label: Text(
                              _saving
                                  ? 'SAVING...'
                                  : isAdmin
                                  ? 'REGISTER'
                                  : 'SEND REQUEST',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                                fontSize: 13,
                              ),
                            ),
                            onPressed: _saving ? null : _handleSave,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: const Color(0xFF4C1D95),
                              side: BorderSide(
                                color: primaryPurple.withOpacity(0.3),
                              ),
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: _saving ? null : widget.onBack,
                            child: const Text(
                              'CANCEL',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                letterSpacing: 1.1,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ImportFormatChip extends StatelessWidget {
  final IconData icon;
  final String label;

  const _ImportFormatChip({
    required this.icon,
    required this.label,
  });

  @override
  Widget build(BuildContext context) {
    return Chip(
      avatar: Icon(
        icon,
        size: 16,
        color: const Color(0xFF6D28D9),
      ),
      label: Text(
        label,
        style: const TextStyle(
          fontSize: 11,
          color: Color(0xFF4C1D95),
        ),
      ),
      backgroundColor: Colors.white,
      side: BorderSide.none,
    );
  }
}