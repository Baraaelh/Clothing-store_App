import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme.dart';
import '../cubit/auth_cubit.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _passwordFocus = FocusNode();
  bool _obscure = true;

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _passwordFocus.dispose();
    super.dispose();
  }

  Future<void> _submit() => context.read<AuthCubit>().login(_username.text, _password.text);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Stack(
        children: [
          // ترويسة داكنة متدرجة مع دوائر زخرفية.
          Container(
            height: 330,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
                colors: [Color(0xFF3A2A0C), AppColors.deep],
              ),
              borderRadius: BorderRadius.vertical(bottom: Radius.circular(36)),
            ),
            child: const Stack(
              children: [
                Positioned(top: -60, left: -40, child: _Glow(size: 200, opacity: 0.18)),
                Positioned(top: 120, right: -50, child: _Glow(size: 160, opacity: 0.12)),
              ],
            ),
          ),
          SafeArea(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: BlocBuilder<AuthCubit, AuthState>(
                    builder: (context, state) {
                      final form = state is AuthUnauthenticated ? state : const AuthUnauthenticated();
                      return AutofillGroup(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Center(
                              child: Container(
                                width: 72,
                                height: 72,
                                decoration: BoxDecoration(
                                  gradient: const LinearGradient(colors: [AppColors.accent, AppColors.accentLight]),
                                  borderRadius: BorderRadius.circular(22),
                                  boxShadow: const [
                                    BoxShadow(color: Color(0x55F0B81C), blurRadius: 24, offset: Offset(0, 8)),
                                  ],
                                ),
                                child: const Icon(Icons.auto_awesome_rounded, color: AppColors.onAccent, size: 34),
                              ),
                            ),
                            const SizedBox(height: 16),
                            const Text(
                              'الأناقة الذكي',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            const Text(
                              'كاشير ومخزون لمحلك، حتى بدون إنترنت',
                              textAlign: TextAlign.center,
                              style: TextStyle(color: Color(0xCCFFFFFF)),
                            ),
                            const SizedBox(height: 28),
                            Container(
                              padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
                              decoration: BoxDecoration(
                                color: AppColors.surface,
                                borderRadius: BorderRadius.circular(28),
                                boxShadow: const [
                                  BoxShadow(color: Color(0x1A1F1A12), blurRadius: 40, offset: Offset(0, 16)),
                                ],
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Text('تسجيل الدخول', style: theme.textTheme.titleLarge),
                                  const SizedBox(height: 4),
                                  const Text('ادخل بحسابك على النظام', style: TextStyle(color: AppColors.muted)),
                                  const SizedBox(height: 20),
                                  if (form.sessionExpired) ...[
                                    const _Banner(
                                      icon: Icons.lock_clock_outlined,
                                      text:
                                          'انتهت الجلسة. سجّل الدخول من جديد، والعمليات غير المرسلة ما زالت محفوظة على الجهاز.',
                                    ),
                                    const SizedBox(height: 16),
                                  ],
                                  TextField(
                                    controller: _username,
                                    enabled: !form.submitting,
                                    autofillHints: const [AutofillHints.email, AutofillHints.username],
                                    keyboardType: TextInputType.emailAddress,
                                    autocorrect: false,
                                    textInputAction: TextInputAction.next,
                                    onSubmitted: (_) => _passwordFocus.requestFocus(),
                                    decoration: const InputDecoration(
                                      labelText: 'البريد الإلكتروني أو اسم المستخدم',
                                      prefixIcon: Icon(Icons.alternate_email_rounded),
                                      fillColor: AppColors.background,
                                    ),
                                  ),
                                  const SizedBox(height: 14),
                                  TextField(
                                    controller: _password,
                                    focusNode: _passwordFocus,
                                    enabled: !form.submitting,
                                    obscureText: _obscure,
                                    autofillHints: const [AutofillHints.password],
                                    textInputAction: TextInputAction.done,
                                    onSubmitted: (_) => _submit(),
                                    decoration: InputDecoration(
                                      labelText: 'كلمة المرور',
                                      prefixIcon: const Icon(Icons.lock_outline_rounded),
                                      fillColor: AppColors.background,
                                      suffixIcon: IconButton(
                                        tooltip: _obscure ? 'إظهار كلمة المرور' : 'إخفاء كلمة المرور',
                                        icon: Icon(
                                          _obscure ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                                        ),
                                        onPressed: () => setState(() => _obscure = !_obscure),
                                      ),
                                    ),
                                  ),
                                  if (form.error != null) ...[
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        const Icon(Icons.error_outline_rounded, color: AppColors.danger, size: 18),
                                        const SizedBox(width: 6),
                                        Expanded(
                                          child: Text(form.error!, style: const TextStyle(color: AppColors.danger)),
                                        ),
                                      ],
                                    ),
                                  ],
                                  const SizedBox(height: 22),
                                  FilledButton(
                                    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                                    onPressed: form.submitting ? null : _submit,
                                    child: form.submitting
                                        ? const SizedBox.square(
                                            dimension: 22,
                                            child: CircularProgressIndicator(strokeWidth: 2),
                                          )
                                        : const Text('دخول'),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Glow extends StatelessWidget {
  const _Glow({required this.size, required this.opacity});

  final double size;
  final double opacity;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: AppColors.accent.withValues(alpha: opacity),
    ),
  );
}

class _Banner extends StatelessWidget {
  const _Banner({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(color: scheme.secondaryContainer, borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            Icon(icon, color: scheme.onSecondaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: Text(text, style: TextStyle(color: scheme.onSecondaryContainer)),
            ),
          ],
        ),
      ),
    );
  }
}
