import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/device_file_service.dart';
import '../services/mock_data_service.dart';
import '../widgets/app_image.dart';
import '../widgets/mit_id_input_field.dart';

class AuthScreen extends StatefulWidget {
  final VoidCallback onLoginComplete;

  const AuthScreen({super.key, required this.onLoginComplete});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _loginFormKey = GlobalKey<FormState>();
  final _step1FormKey = GlobalKey<FormState>();

  bool _isLoading = false;
  bool _showOtherAccountForm = false;

  /// Top switch toggle: true = Create Account (default), false = Log In
  bool _isCreateAccount = true;

  /// Create Account 4-step wizard index (0..3)
  int _createStep = 0;

  // Log In controllers
  final _loginIdentifierCtrl = TextEditingController();
  final _loginPasswordCtrl = TextEditingController();
  bool _obscureLoginPassword = true;
  String _loginError = '';

  // Create Account Step 1 controllers
  final _nameCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  final _mobileCtrl = TextEditingController();
  final _createPasswordCtrl = TextEditingController();
  bool _obscureCreatePassword = true;
  String _step1Error = '';

  // Create Account Step 2 (Mandatory Academic Info)
  late String _selectedDepartment;
  late String _selectedYear;
  final _mitIdCtrl = TextEditingController(text: 'MIT25-A-03-UG-CSE-47401');
  String _step2Error = '';

  // Create Account Step 3 (Optional Photo)
  String _avatarUrl = '';

  // Create Account Step 4 (Optional Compact Personalization)
  static const List<String> _compactInterests = [
    'AI & ML',
    'Coding',
    'UI / UX',
    'Web & App',
    'Placements',
    'Robotics',
    'Cultural',
    'Sports',
  ];
  final Set<String> _selectedInterests = {};

  @override
  void initState() {
    super.initState();
    final dataService = Provider.of<MockDataService>(context, listen: false);
    final cfg = dataService.config;
    _selectedDepartment = cfg.departments.first;
    _selectedYear = cfg.academicYears.first;

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (dataService.wasLoggedOutFromAnotherDevice) {
        dataService.wasLoggedOutFromAnotherDevice = false;
        _showAnotherDeviceNotice(context);
      }
    });
  }

  @override
  void dispose() {
    _loginIdentifierCtrl.dispose();
    _loginPasswordCtrl.dispose();
    _nameCtrl.dispose();
    _emailCtrl.dispose();
    _mobileCtrl.dispose();
    _createPasswordCtrl.dispose();
    _mitIdCtrl.dispose();
    super.dispose();
  }

  bool _isAllowedEmail(String email) {
    final lower = email.trim().toLowerCase();
    return lower.endsWith('@mit.asia') || lower.endsWith('@gmail.com');
  }

  void _showAnotherDeviceNotice(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) {
        return Container(
          margin: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF18181B) : Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: isDark ? const Color(0xFF27272A) : const Color(0xFFE2E8F0),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 24,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? Colors.white24 : Colors.grey.shade300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 20),
              Container(
                width: 58,
                height: 58,
                decoration: BoxDecoration(
                  color: const Color(0xFF2563EB).withValues(alpha: isDark ? 0.2 : 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.devices_rounded,
                  color: Color(0xFF2563EB),
                  size: 28,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Signed in on Another Device',
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Your account is now active on another phone. For single-device security, you have been signed out on this device.\n\nTo use StudentHub here, simply log in again with your password.',
                style: TextStyle(
                  fontSize: 13,
                  height: 1.5,
                  color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B),
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  onPressed: () => Navigator.pop(ctx),
                  child: const Text(
                    'Log In on This Device',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleContinueAs(String name, String email, String mobile) async {
    setState(() => _isLoading = true);
    final dataService = Provider.of<MockDataService>(context, listen: false);
    try {
      await dataService.loginUser(
        name: name,
        email: email,
        mobileNumber: mobile,
        continueAs: true,
      );
      if (mounted) widget.onLoginComplete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _showOtherAccountForm = true;
          _isCreateAccount = false;
          _loginIdentifierCtrl.text = email;
          _loginError = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _handleDirectLogin() async {
    if (!_loginFormKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _loginError = '';
    });
    final dataService = Provider.of<MockDataService>(context, listen: false);
    try {
      await dataService.loginWithIdentifierAndPassword(
        identifier: _loginIdentifierCtrl.text.trim(),
        password: _loginPasswordCtrl.text,
      );
      if (mounted) widget.onLoginComplete();
    } catch (e) {
      if (mounted) {
        setState(() {
          _loginError = e.toString().replaceAll('Exception: ', '');
        });
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _advanceCreateStep1() async {
    if (!_step1FormKey.currentState!.validate()) return;
    setState(() {
      _isLoading = true;
      _step1Error = '';
    });
    final dataService = Provider.of<MockDataService>(context, listen: false);
    try {
      final avail = await dataService.checkRegistrationAvailability(
        email: _emailCtrl.text.trim(),
        mobile: _mobileCtrl.text.trim(),
      );
      if (!avail.emailAvailable) {
        setState(() => _step1Error = 'This email is already registered. Switch to Log In instead.');
        return;
      }
      if (!avail.mobileAvailable) {
        setState(() => _step1Error = 'This mobile number is already registered to another account.');
        return;
      }
      setState(() => _createStep = 1);
    } catch (e) {
      setState(() => _step1Error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _advanceCreateStep2() async {
    final mitId = _mitIdCtrl.text.trim().toUpperCase();
    if (mitId.isEmpty || !mitId.startsWith('MIT') || mitId.split('-').length < 6) {
      setState(() => _step2Error = 'Enter a valid complete MIT ID.');
      return;
    }
    setState(() {
      _isLoading = true;
      _step2Error = '';
    });
    final dataService = Provider.of<MockDataService>(context, listen: false);
    try {
      final avail = await dataService.checkRegistrationAvailability(mitId: mitId);
      if (!avail.mitIdAvailable) {
        setState(() => _step2Error = 'MIT ID "$mitId" is already registered to another account.');
        return;
      }
      setState(() => _createStep = 2);
    } catch (e) {
      setState(() => _step2Error = e.toString().replaceAll('Exception: ', ''));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _finishCreateAccount({bool skipInterests = false}) async {
    setState(() => _isLoading = true);
    final dataService = Provider.of<MockDataService>(context, listen: false);
    try {
      await dataService.createAccountWithDetails(
        name: _nameCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
        mobileNumber: _mobileCtrl.text.trim(),
        password: _createPasswordCtrl.text,
        department: _selectedDepartment,
        year: _selectedYear,
        studentOrEmployeeId: _mitIdCtrl.text.trim().toUpperCase(),
        avatarUrl: _avatarUrl,
        interests: skipInterests ? const [] : _selectedInterests.toList(),
      );
      if (mounted) widget.onLoginComplete();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(e.toString().replaceAll('Exception: ', '')),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _pickAvatar() async {
    try {
      final picked = await pickImageFromDevice();
      if (picked != null && picked.source != null && mounted) {
        setState(() => _avatarUrl = picked.source!);
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open photo library.'), backgroundColor: Colors.red),
      );
    }
  }

  void _showForgotPasswordSheet() {
    final prefill = _loginIdentifierCtrl.text.contains('@')
        ? _loginIdentifierCtrl.text.trim()
        : '';
    final emailCtrl = TextEditingController(text: prefill);
    final noteCtrl = TextEditingController();
    final dataService = Provider.of<MockDataService>(context, listen: false);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    bool isSending = false;
    bool sentSuccess = false;
    String errorText = '';

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            backgroundColor: isDark ? const Color(0xFF18181B) : Colors.white,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
              side: BorderSide(color: isDark ? const Color(0xFF27272A) : Colors.grey.shade200),
            ),
            title: Text(
              sentSuccess ? 'Request Sent' : 'Forgot Password',
              style: TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: isDark ? Colors.white : const Color(0xFF0F172A),
              ),
            ),
            content: SingleChildScrollView(
              child: sentSuccess
                  ? Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: Colors.green.withValues(alpha: 0.12),
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.check_circle_rounded, color: Colors.green, size: 36),
                        ),
                        const SizedBox(height: 14),
                        Text(
                          'Your request has been sent to Administration. The administrator will inform you soon.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            height: 1.45,
                            color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF334155),
                          ),
                        ),
                      ],
                    )
                  : Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Enter your registered email to notify the college administration.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: emailCtrl,
                          keyboardType: TextInputType.emailAddress,
                          style: TextStyle(color: isDark ? Colors.white : Colors.black),
                          decoration: InputDecoration(
                            labelText: 'Registered Email',
                            hintText: 'name@mit.asia or name@gmail.com',
                            prefixIcon: const Icon(Icons.email_outlined),
                            filled: true,
                            fillColor: isDark ? const Color(0xFF27272A) : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: noteCtrl,
                          maxLines: 2,
                          style: TextStyle(color: isDark ? Colors.white : Colors.black),
                          decoration: InputDecoration(
                            labelText: 'Note (Optional)',
                            hintText: 'e.g. Forgot password / switched phone',
                            filled: true,
                            fillColor: isDark ? const Color(0xFF27272A) : const Color(0xFFF8FAFC),
                            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                        ),
                        if (errorText.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(errorText, style: const TextStyle(color: Colors.red, fontSize: 12)),
                        ],
                      ],
                    ),
            ),
            actions: sentSuccess
                ? [
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF2563EB),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onPressed: () => Navigator.pop(dialogCtx),
                      child: const Text('OK'),
                    ),
                  ]
                : [
                    SizedBox(
                      width: double.maxFinite,
                      child: Row(
                        children: [
                          Expanded(
                            child: OutlinedButton(
                              style: OutlinedButton.styleFrom(
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: isSending ? null : () => Navigator.pop(dialogCtx),
                              child: const Text('Cancel'),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            flex: 2,
                            child: ElevatedButton(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF2563EB),
                                foregroundColor: Colors.white,
                                padding: const EdgeInsets.symmetric(vertical: 12),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(10),
                                ),
                              ),
                              onPressed: isSending
                                  ? null
                                  : () async {
                                      final em = emailCtrl.text.trim();
                                      if (em.isEmpty || !em.contains('@')) {
                                        setDialogState(() => errorText = 'Enter a valid email address.');
                                        return;
                                      }
                                      setDialogState(() {
                                        isSending = true;
                                        errorText = '';
                                      });
                                      try {
                                        await dataService.submitForgotPasswordQuery(
                                          email: em,
                                          message: noteCtrl.text.trim(),
                                        );
                                        setDialogState(() {
                                          isSending = false;
                                          sentSuccess = true;
                                        });
                                      } catch (e) {
                                        setDialogState(() {
                                          isSending = false;
                                          errorText = e.toString().replaceAll('Exception: ', '');
                                        });
                                      }
                                    },
                              child: isSending
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: Colors.white,
                                      ),
                                    )
                                  : const Text(
                                      'Send to Admin',
                                      style: TextStyle(fontWeight: FontWeight.bold),
                                    ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dataService = Provider.of<MockDataService>(context);
    final cfg = dataService.config;
    final storedLast = dataService.lastKnownUser;
    final lastUser = (storedLast != null && storedLast.id != 'usr_101') ? storedLast : null;
    final showContinueAs = lastUser != null &&
        lastUser.email.isNotEmpty &&
        !dataService.wasLoggedOutFromAnotherDevice &&
        !_showOtherAccountForm;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF8FAFC),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Card(
                color: isDark ? const Color(0xFF141414) : Colors.white,
                elevation: isDark ? 0 : 4,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: BorderSide(
                    color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(24.0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Brand Header
                      Center(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: cfg.primaryColor.withValues(alpha: isDark ? 0.18 : 0.12),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(Icons.school_rounded, size: 32, color: cfg.primaryColor),
                        ),
                      ),
                      const SizedBox(height: 12),
                      RichText(
                        textAlign: TextAlign.center,
                        text: TextSpan(
                          style: TextStyle(
                            fontSize: 28,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                            letterSpacing: -0.5,
                          ),
                          children: [
                            const TextSpan(text: 'Student', style: TextStyle(fontWeight: FontWeight.w600)),
                            TextSpan(
                              text: 'Hub',
                              style: TextStyle(
                                fontWeight: FontWeight.w800,
                                color: isDark ? const Color(0xFF60A5FA) : const Color(0xFF0038D8),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 18),

                      if (showContinueAs) ...[
                        _buildContinueAsCard(lastUser, cfg.primaryColor, isDark),
                      ] else ...[
                        if (!_isCreateAccount || _createStep == 0) ...[
                          // Top Switch Toggle: Create Account / Log In
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1F1F23) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: _buildToggleSegment(
                                    label: 'Create Account',
                                    selected: _isCreateAccount,
                                    primaryColor: cfg.primaryColor,
                                    isDark: isDark,
                                    onTap: () => setState(() {
                                      _isCreateAccount = true;
                                      _loginError = '';
                                    }),
                                  ),
                                ),
                                Expanded(
                                  child: _buildToggleSegment(
                                    label: 'Log In',
                                    selected: !_isCreateAccount,
                                    primaryColor: cfg.primaryColor,
                                    isDark: isDark,
                                    onTap: () => setState(() {
                                      _isCreateAccount = false;
                                      _step1Error = '';
                                      _step2Error = '';
                                    }),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 20),
                        ] else ...[
                          Text(
                            _createStep == 1
                                ? 'Academic Details'
                                : _createStep == 2
                                    ? 'Profile Photo'
                                    : 'Personalize Feed',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.bold,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                            ),
                          ),
                          const SizedBox(height: 14),
                        ],

                        if (!_isCreateAccount)
                          _buildLoginForm(cfg.primaryColor, isDark)
                        else
                          _buildCreateAccountWizard(cfg, isDark),
                      ],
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

  Widget _buildToggleSegment({
    required String label,
    required bool selected,
    required Color primaryColor,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? (isDark ? const Color(0xFF27272A) : Colors.white)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(9),
          boxShadow: selected && !isDark
              ? [BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 6, offset: const Offset(0, 2))]
              : null,
        ),
        child: Text(
          label,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected
                ? (isDark ? Colors.white : primaryColor)
                : (isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B)),
          ),
        ),
      ),
    );
  }

  Widget _buildContinueAsCard(dynamic lastUser, Color primaryColor, bool isDark) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1E1E1E) : primaryColor.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isDark ? const Color(0xFF333333) : primaryColor.withValues(alpha: 0.25),
            ),
          ),
          child: Column(
            children: [
              CircleAvatar(
                radius: 32,
                backgroundColor: primaryColor.withValues(alpha: 0.2),
                child: ClipOval(
                  child: (lastUser.avatarUrl as String).isNotEmpty
                      ? AppImage(source: lastUser.avatarUrl, width: 64, height: 64, fit: BoxFit.cover)
                      : Icon(Icons.person, size: 36, color: primaryColor),
                ),
              ),
              const SizedBox(height: 10),
              Text(
                lastUser.name,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                lastUser.email,
                style: TextStyle(fontSize: 12, color: isDark ? const Color(0xFFA1A1AA) : Colors.grey),
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isLoading
                      ? null
                      : () => _handleContinueAs(lastUser.name, lastUser.email, lastUser.mobileNumber),
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : Text(
                          'Continue as ${(lastUser.name as String).split(' ').first}',
                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        TextButton(
          onPressed: () => setState(() => _showOtherAccountForm = true),
          child: Text(
            'Log in with another account',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              color: isDark ? const Color(0xFF60A5FA) : primaryColor,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildLoginForm(Color primaryColor, bool isDark) {
    return Form(
      key: _loginFormKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _loginIdentifierCtrl,
            keyboardType: TextInputType.emailAddress,
            style: TextStyle(color: isDark ? Colors.white : Colors.black),
            decoration: _inputDeco(
              label: 'Email or Mobile Number',
              hint: 'name@mit.asia / 9876543210',
              icon: Icons.person_outline,
              isDark: isDark,
            ),
            validator: (v) =>
                (v == null || v.trim().isEmpty) ? 'Enter your email or mobile number' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _loginPasswordCtrl,
            obscureText: _obscureLoginPassword,
            style: TextStyle(color: isDark ? Colors.white : Colors.black),
            decoration: _inputDeco(
              label: 'Password',
              hint: 'Enter your password',
              icon: Icons.lock_outline,
              isDark: isDark,
              suffix: IconButton(
                icon: Icon(
                  _obscureLoginPassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                ),
                onPressed: () => setState(() => _obscureLoginPassword = !_obscureLoginPassword),
              ),
            ),
            validator: (v) => (v == null || v.isEmpty) ? 'Enter your password' : null,
          ),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton(
              onPressed: _showForgotPasswordSheet,
              child: Text(
                'Forgot Password?',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: isDark ? const Color(0xFF60A5FA) : primaryColor,
                ),
              ),
            ),
          ),
          if (_loginError.isNotEmpty) ...[
            _errorBox(_loginError),
            const SizedBox(height: 12),
          ],
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(vertical: 15),
              backgroundColor: primaryColor,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: _isLoading ? null : _handleDirectLogin,
            child: _isLoading
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Log In', style: TextStyle(fontSize: 15.5, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Widget _buildCreateAccountWizard(dynamic cfg, bool isDark) {
    final primaryColor = cfg.primaryColor as Color;
    final departments = (cfg.departments as List<String>);
    final years = (cfg.academicYears as List<String>);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Compact Step Indicator
        Row(
          children: List.generate(4, (i) {
            final active = i <= _createStep;
            return Expanded(
              child: Container(
                height: 4,
                margin: EdgeInsets.only(right: i < 3 ? 6 : 0),
                decoration: BoxDecoration(
                  color: active
                      ? primaryColor
                      : (isDark ? const Color(0xFF27272A) : const Color(0xFFE2E8F0)),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            );
          }),
        ),
        const SizedBox(height: 14),

        if (_createStep == 0)
          Form(
            key: _step1FormKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextFormField(
                  controller: _nameCtrl,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: _inputDeco(
                    label: 'Full Name',
                    hint: 'e.g. Aarav Sharma',
                    icon: Icons.person_outline,
                    isDark: isDark,
                  ),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your full name' : null,
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _emailCtrl,
                  keyboardType: TextInputType.emailAddress,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: _inputDeco(
                    label: 'Email (@mit.asia or @gmail.com)',
                    hint: 'e.g. name@mit.asia',
                    icon: Icons.email_outlined,
                    isDark: isDark,
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Enter your email';
                    if (!_isAllowedEmail(v)) {
                      return 'Use @mit.asia or @gmail.com email only';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _mobileCtrl,
                  keyboardType: TextInputType.phone,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: _inputDeco(
                    label: 'Mobile Number',
                    hint: '10-digit mobile number',
                    icon: Icons.phone_outlined,
                    isDark: isDark,
                  ),
                  validator: (v) {
                    final digits = (v ?? '').replaceAll(RegExp(r'\D'), '');
                    if (digits.length < 10) return 'Enter a valid 10-digit mobile number';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _createPasswordCtrl,
                  obscureText: _obscureCreatePassword,
                  style: TextStyle(color: isDark ? Colors.white : Colors.black),
                  decoration: _inputDeco(
                    label: 'Password (min 8 chars)',
                    hint: 'Letters, numbers or symbols',
                    icon: Icons.lock_outline,
                    isDark: isDark,
                    suffix: IconButton(
                      icon: Icon(
                        _obscureCreatePassword ? Icons.visibility_off_outlined : Icons.visibility_outlined,
                      ),
                      onPressed: () =>
                          setState(() => _obscureCreatePassword = !_obscureCreatePassword),
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.length < 8) {
                      return 'Password must be at least 8 characters';
                    }
                    return null;
                  },
                ),
                if (_step1Error.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  _errorBox(_step1Error),
                ],
                const SizedBox(height: 16),
                ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    backgroundColor: primaryColor,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  onPressed: _isLoading ? null : _advanceCreateStep1,
                  child: _isLoading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                        )
                      : const Text('Next', style: TextStyle(fontWeight: FontWeight.bold)),
                ),
              ],
            ),
          )
        else if (_createStep == 1)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: departments.contains(_selectedDepartment)
                    ? _selectedDepartment
                    : departments.first,
                isExpanded: true,
                menuMaxHeight: 240,
                borderRadius: BorderRadius.circular(16),
                dropdownColor: isDark ? const Color(0xFF18181B) : Colors.white,
                elevation: 4,
                decoration: _inputDeco(
                  label: 'Department',
                  hint: '',
                  icon: Icons.school_outlined,
                  isDark: isDark,
                ),
                items: departments
                    .map((d) => DropdownMenuItem(
                          value: d,
                          child: Text(
                            d,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 13.5),
                          ),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedDepartment = v);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: years.contains(_selectedYear) ? _selectedYear : years.first,
                isExpanded: true,
                menuMaxHeight: 220,
                borderRadius: BorderRadius.circular(16),
                dropdownColor: isDark ? const Color(0xFF18181B) : Colors.white,
                elevation: 4,
                decoration: _inputDeco(
                  label: 'Academic Year',
                  hint: '',
                  icon: Icons.calendar_today_outlined,
                  isDark: isDark,
                ),
                items: years
                    .map((y) => DropdownMenuItem(
                          value: y,
                          child: Text(y, style: const TextStyle(fontSize: 13.5)),
                        ))
                    .toList(),
                onChanged: (v) {
                  if (v != null) setState(() => _selectedYear = v);
                },
              ),
              const SizedBox(height: 16),
              MitIdInputField(
                initialValue: _mitIdCtrl.text,
                department: _selectedDepartment,
                year: _selectedYear,
                onChanged: (val) => _mitIdCtrl.text = val,
              ),
              if (_step2Error.isNotEmpty) ...[
                const SizedBox(height: 12),
                _errorBox(_step2Error),
              ],
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : () => setState(() => _createStep = 0),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _isLoading ? null : _advanceCreateStep2,
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Continue', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          )
        else if (_createStep == 2)
          Column(
            children: [
              const Text(
                'Upload Profile Photo (Optional)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _pickAvatar,
                child: CircleAvatar(
                  radius: 44,
                  backgroundColor: primaryColor.withValues(alpha: 0.12),
                  child: ClipOval(
                    child: _avatarUrl.isNotEmpty
                        ? AppImage(source: _avatarUrl, width: 88, height: 88, fit: BoxFit.cover)
                        : Icon(Icons.add_a_photo_outlined, size: 32, color: primaryColor),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _pickAvatar,
                icon: const Icon(Icons.upload_rounded, size: 18),
                label: Text(_avatarUrl.isEmpty ? 'Choose Photo' : 'Change Photo'),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() => _createStep = 1),
                      child: const Text('Back'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => setState(() {
                        _avatarUrl = '';
                        _createStep = 3;
                      }),
                      child: const Text('Skip'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () => setState(() => _createStep = 3),
                      child: const Text('Next'),
                    ),
                  ),
                ],
              ),
            ],
          )
        else
          // Step 4: Compact Personalization (Optional)
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Personalize Feed (Optional)',
                style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                children: _compactInterests.map((topic) {
                  final selected = _selectedInterests.contains(topic);
                  return FilterChip(
                    label: Text(topic, style: const TextStyle(fontSize: 12)),
                    visualDensity: VisualDensity.compact,
                    selected: selected,
                    selectedColor: primaryColor.withValues(alpha: 0.16),
                    checkmarkColor: primaryColor,
                    onSelected: (val) => setState(() {
                      if (val) {
                        _selectedInterests.add(topic);
                      } else {
                        _selectedInterests.remove(topic);
                      }
                    }),
                  );
                }).toList(),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _isLoading ? null : () => _finishCreateAccount(skipInterests: true),
                      child: const Text('Skip'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        backgroundColor: primaryColor,
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _isLoading ? null : () => _finishCreateAccount(),
                      child: _isLoading
                          ? const SizedBox(
                              height: 20,
                              width: 20,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Text('Create Account', style: TextStyle(fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ],
          ),
      ],
    );
  }

  InputDecoration _inputDeco({
    required String label,
    required String hint,
    required IconData icon,
    required bool isDark,
    Widget? suffix,
  }) {
    return InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon),
      suffixIcon: suffix,
      filled: true,
      fillColor: isDark ? const Color(0xFF1E1E1E) : const Color(0xFFF8FAFC),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: BorderSide(color: isDark ? const Color(0xFF333333) : Colors.grey.shade300),
      ),
    );
  }

  Widget _errorBox(String message) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: Text(message, style: const TextStyle(color: Colors.red, fontSize: 12.5)),
    );
  }
}
