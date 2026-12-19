import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import '../config/supabase_config.dart';
import '../services/admin_session.dart';
import '../theme/admin_theme.dart';
import '../layouts/responsive_admin_shell.dart';

class AdminLoginScreen extends StatefulWidget {
  const AdminLoginScreen({super.key});

  @override
  State<AdminLoginScreen> createState() => _AdminLoginScreenState();
}

class _AdminLoginScreenState extends State<AdminLoginScreen> {
  final _adminIdController = TextEditingController();
  final _passwordController = TextEditingController();
  final _passwordFocusNode = FocusNode();
  bool _isLoading = false;
  bool _obscurePassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    final session = AdminSession.read();
    if (session != null && (session['userId'] ?? '').isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(
            builder: (_) => ResponsiveAdminShell(
              adminUserId: session['userId']!,
              adminName: session['name'] ?? 'Admin',
            ),
          ),
        );
      });
    }
  }

  @override
  void dispose() {
    _adminIdController.dispose();
    _passwordController.dispose();
    _passwordFocusNode.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    final email = _adminIdController.text.trim();
    final password = _passwordController.text;

    if (email.isEmpty || password.isEmpty) {
      setState(
        () => _errorMessage = 'Please enter both admin email and password.',
      );
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await http
          .post(
            Uri.parse(SupabaseConfig.verifyAdminFunctionUrl),
            headers: {
              'Content-Type': 'application/json',
              'apikey': SupabaseConfig.anonKey,
              'Authorization': 'Bearer ${SupabaseConfig.anonKey}',
              if (SupabaseConfig.pushSecret.isNotEmpty)
                'X-Push-Secret': SupabaseConfig.pushSecret,
            },
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 15));

      if (res.statusCode == 200) {
        final decoded = jsonDecode(res.body) as Map<String, dynamic>;
        final adminId = decoded['user_id']?.toString() ?? '';
        final adminName = decoded['name']?.toString() ?? 'Admin';
        AdminSession.save(userId: adminId, name: adminName);
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(
              builder: (_) => ResponsiveAdminShell(
                adminUserId: adminId,
                adminName: adminName,
              ),
            ),
          );
        }
        return;
      }

      String? serverError;
      try {
        final decodedErr = jsonDecode(res.body);
        if (decodedErr is Map<String, dynamic>) {
          serverError = decodedErr['error']?.toString();
        }
      } catch (_) {}

      String message =
          'Invalid admin email or password. Please check credentials.';
      if (res.statusCode == 401) {
        if (serverError == 'wrong_password') {
          message = 'Wrong password. Please try again.';
        } else {
          message =
              'Admin service unauthorized. Check PUSH_SECRET configuration.';
        }
      } else if (res.statusCode == 403) {
        message = 'This account does not have admin access.';
      } else if (res.statusCode == 404) {
        message = 'Account not found. Please check the email.';
      } else if (res.statusCode == 500) {
        message =
            'Admin service unavailable (${res.statusCode}). Try again later.';
      }
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage = message;
        });
      }
    } catch (e) {
      debugPrint('Admin login error: $e');
      if (mounted) {
        setState(() {
          _isLoading = false;
          _errorMessage =
              'Cannot reach the admin service. Check your connection.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isNarrow = width < 460;

    return Scaffold(
      backgroundColor: AdminTheme.canvas,
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          color: AdminTheme.canvas,
          gradient: AdminTheme.heroGlowGradient,
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 16 : 24,
                vertical: 32,
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 400),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Brand mark
                    ClipRRect(
                      borderRadius: BorderRadius.circular(AdminTheme.radiusLg),
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Text(
                      'Sign in to StudentHub',
                      textAlign: TextAlign.center,
                      style: AdminTheme.sans(
                        fontSize: isNarrow ? 24 : 28,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.ink,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Administrator control center',
                      textAlign: TextAlign.center,
                      style: AdminTheme.sans(
                        fontSize: 14,
                        color: AdminTheme.mute,
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Error banner
                    if (_errorMessage != null) ...[
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        decoration: BoxDecoration(
                          color: AdminTheme.statusDanger.withValues(alpha: 0.12),
                          borderRadius:
                              BorderRadius.circular(AdminTheme.radiusButton),
                          border: Border.all(
                            color:
                                AdminTheme.statusDanger.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline_rounded,
                              color: AdminTheme.statusDanger,
                              size: 18,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _errorMessage!,
                                style: AdminTheme.sans(
                                  color: AdminTheme.ink,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                    ],

                    // Auth Card (`ex-auth-form-card`: canvas-soft, 8px radius, 1px hairline)
                    Container(
                      width: double.infinity,
                      padding: EdgeInsets.all(isNarrow ? 20 : 28),
                      decoration: BoxDecoration(
                        color: AdminTheme.canvasSoft,
                        borderRadius:
                            BorderRadius.circular(AdminTheme.radiusCard),
                        border: Border.all(color: AdminTheme.hairline),
                      ),
                      child: AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Admin email',
                              style: AdminTheme.sans(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AdminTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _adminIdController,
                              style: AdminTheme.sans(
                                color: AdminTheme.ink,
                                fontSize: 14,
                              ),
                              keyboardType: TextInputType.emailAddress,
                              textInputAction: TextInputAction.next,
                              autofillHints: const [
                                AutofillHints.username,
                                AutofillHints.email,
                              ],
                              onSubmitted: (_) =>
                                  _passwordFocusNode.requestFocus(),
                              decoration: const InputDecoration(
                                hintText: 'admin@example.com',
                                prefixIcon: Icon(
                                  Icons.mail_outline_rounded,
                                  color: AdminTheme.mute,
                                  size: 18,
                                ),
                              ),
                            ),
                            const SizedBox(height: 16),
                            Text(
                              'Password',
                              style: AdminTheme.sans(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: AdminTheme.ink,
                              ),
                            ),
                            const SizedBox(height: 6),
                            TextField(
                              controller: _passwordController,
                              focusNode: _passwordFocusNode,
                              style: AdminTheme.sans(
                                color: AdminTheme.ink,
                                fontSize: 14,
                              ),
                              obscureText: _obscurePassword,
                              enableSuggestions: false,
                              autocorrect: false,
                              textInputAction: TextInputAction.done,
                              autofillHints: const [AutofillHints.password],
                              onSubmitted: (_) {
                                if (!_isLoading) _login();
                              },
                              decoration: InputDecoration(
                                hintText: 'Enter your password',
                                prefixIcon: const Icon(
                                  Icons.lock_outline_rounded,
                                  color: AdminTheme.mute,
                                  size: 18,
                                ),
                                suffixIcon: IconButton(
                                  icon: Icon(
                                    _obscurePassword
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                    color: AdminTheme.mute,
                                    size: 18,
                                  ),
                                  tooltip: _obscurePassword
                                      ? 'Show password'
                                      : 'Hide password',
                                  onPressed: () => setState(
                                    () => _obscurePassword = !_obscurePassword,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 20),
                            SizedBox(
                              height: 40,
                              child: ElevatedButton(
                                onPressed: _isLoading ? null : _login,
                                child: _isLoading
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(
                                          color: AdminTheme.onPrimary,
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : Text(
                                        'Sign in',
                                        style: AdminTheme.sans(
                                          fontSize: 14,
                                          fontWeight: FontWeight.w400,
                                          color: AdminTheme.onPrimary,
                                        ),
                                      ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 18),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(
                          Icons.shield_outlined,
                          size: 14,
                          color: AdminTheme.mute,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Server-verified admin session · 24h expiry',
                          style: AdminTheme.sans(
                            fontSize: 12,
                            color: AdminTheme.mute,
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
