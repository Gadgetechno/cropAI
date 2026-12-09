import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../app/session.dart';
import '../core/theme.dart';
import '../data/api_client.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _registerMode = false;
  final _emailC = TextEditingController();
  final _passC = TextEditingController();
  final _nameC = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _loading = false;
  bool _obscure = true;
  String? _error;
  String? _statusNote;

  @override
  void dispose() {
    _emailC.dispose();
    _passC.dispose();
    _nameC.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _loading = true;
      _error = null;
      _statusNote = null;
    });
    try {
      final session = ref.read(sessionProvider.notifier);
      if (!_registerMode) {
        await session.login(_emailC.text, _passC.text);
      } else {
        await session.register(_nameC.text, _emailC.text, _passC.text);
      }
      if (mounted) context.go('/');
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _googleSignIn() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusNote = null;
    });
    try {
      final completed = await ref.read(sessionProvider.notifier).signInWithGoogle();
      if (!mounted) return;
      if (completed) {
        context.go('/');
      } else {
        setState(() {
          _loading = false;
          _statusNote = 'Complete Google Sign-In in your browser; you will return to CropCare automatically.';
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<Session>(sessionProvider, (prev, next) {
      if (next.signedIn && mounted) {
        context.go('/');
      }
    });
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 56, 24, 36),
              decoration: const BoxDecoration(
                gradient: AppGradients.heroNavy,
                borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
              ),
              child: SafeArea(
                bottom: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.neonLime.withAlpha(30),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.eco, color: AppColors.neonLime, size: 28),
                        ),
                        const SizedBox(width: 12),
                        const Text(
                          'CropCare AI',
                          style: TextStyle(color: AppColors.white, fontSize: 22, fontWeight: FontWeight.w800),
                        ),
                      ],
                    ),
                    const SizedBox(height: 18),
                    Text(
                      _registerMode ? 'Create Farmer Account' : 'Welcome Back',
                      style: const TextStyle(color: AppColors.white, fontSize: 26, fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Sync diagnoses securely, monitor farm weather risk, and receive early blight warnings.',
                      style: TextStyle(color: Color(0xFFCBD5E1), fontSize: 13.5),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.all(20),
            sliver: SliverList(
              delegate: SliverChildListDelegate([
                // Segmented mode toggle
                SegmentedButton<bool>(
                  segments: const [
                    ButtonSegment(value: false, label: Text('Sign In'), icon: Icon(Icons.login)),
                    ButtonSegment(value: true, label: Text('Create Account'), icon: Icon(Icons.person_add_alt)),
                  ],
                  selected: {_registerMode},
                  onSelectionChanged: (s) => setState(() {
                    _registerMode = s.first;
                    _error = null;
                  }),
                ),
                const SizedBox(height: 20),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Form(
                      key: _formKey,
                      child: Column(
                        children: [
                          if (_registerMode) ...[
                            TextFormField(
                              controller: _nameC,
                              decoration: const InputDecoration(
                                labelText: 'Full Name',
                                prefixIcon: Icon(Icons.person_outline),
                                border: OutlineInputBorder(),
                              ),
                              validator: (v) => (v == null || v.trim().isEmpty) ? 'Required' : null,
                              textInputAction: TextInputAction.next,
                            ),
                            const SizedBox(height: 14),
                          ],
                          TextFormField(
                            controller: _emailC,
                            decoration: const InputDecoration(
                              labelText: 'Email Address',
                              prefixIcon: Icon(Icons.email_outlined),
                              border: OutlineInputBorder(),
                            ),
                            keyboardType: TextInputType.emailAddress,
                            validator: (v) => (v == null || !v.contains('@')) ? 'Enter a valid email' : null,
                            textInputAction: TextInputAction.next,
                          ),
                          const SizedBox(height: 14),
                          TextFormField(
                            controller: _passC,
                            decoration: InputDecoration(
                              labelText: 'Password',
                              prefixIcon: const Icon(Icons.lock_outline),
                              border: const OutlineInputBorder(),
                              suffixIcon: IconButton(
                                icon: Icon(_obscure ? Icons.visibility_off : Icons.visibility),
                                onPressed: () => setState(() => _obscure = !_obscure),
                              ),
                            ),
                            obscureText: _obscure,
                            validator: (v) => (v == null || v.length < 8) ? 'At least 8 characters' : null,
                            onFieldSubmitted: (_) => _submit(),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 12),
                            Text(_error!, style: const TextStyle(color: AppColors.riskHigh, fontSize: 13)),
                          ],
                          if (_statusNote != null) ...[
                            const SizedBox(height: 12),
                            Text(_statusNote!, style: const TextStyle(color: AppColors.green, fontSize: 13, fontWeight: FontWeight.w600)),
                          ],
                          const SizedBox(height: 18),
                          FilledButton(
                            onPressed: _loading ? null : _submit,
                            child: _loading
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.white),
                                  )
                                : Text(_registerMode ? 'Create Account' : 'Sign In'),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _loading ? null : _googleSignIn,
                  icon: const Icon(Icons.g_mobiledata, size: 28),
                  label: const Text('Continue with Google'),
                ),
                const SizedBox(height: 12),
                Card(
                  child: ListTile(
                    leading: const CircleAvatar(
                      backgroundColor: AppColors.greenSoft,
                      child: Icon(Icons.offline_bolt, color: AppColors.green),
                    ),
                    title: const Text('Use Offline Guest Mode', style: TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: const Text('Scan leaves & browse extension guides without signing in'),
                    trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                    onTap: () async {
                      await ref.read(sessionProvider.notifier).continueAsGuest();
                      if (context.mounted) context.go('/');
                    },
                  ),
                ),
              ]),
            ),
          ),
        ],
      ),
    );
  }
}
