import 'package:flutter/material.dart';

import '../data/auth_service.dart';
import '../data/rental_store.dart';
import '../theme/colors.dart';

class SignUpPage extends StatefulWidget {
  const SignUpPage({super.key});

  @override
  State<SignUpPage> createState() => _SignUpPageState();
}

class _SignUpPageState extends State<SignUpPage> {
  final nameCtrl = TextEditingController();
  final idCtrl = TextEditingController();
  final pwCtrl = TextEditingController();
  final pw2Ctrl = TextEditingController();

  bool hidePassword = true;
  bool busy = false;
  String? error;

  @override
  void dispose() {
    nameCtrl.dispose();
    idCtrl.dispose();
    pwCtrl.dispose();
    pw2Ctrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (busy) return;

    final err = rentalStore.validateSignUp(
      studentId: idCtrl.text,
      name: nameCtrl.text,
      password: pwCtrl.text,
      passwordConfirm: pw2Ctrl.text,
    );
    if (err != null) {
      setState(() => error = err);
      return;
    }

    setState(() {
      busy = true;
      error = null;
    });

    final result = await authService.signUp(
      studentId: idCtrl.text,
      name: nameCtrl.text,
      password: pwCtrl.text,
    );
    if (!mounted) return;

    if (result != null) {
      setState(() {
        busy = false;
        error = result;
      });
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${nameCtrl.text.trim()}님, 가입이 완료되었습니다. 로그인해 주세요.'),
      ),
    );
    Navigator.pop(context, idCtrl.text.trim());
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('회원가입')),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const Text(
                '학생 정보를 입력해 주세요.',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 20),
              TextField(
                controller: nameCtrl,
                decoration: const InputDecoration(
                  labelText: '이름',
                  prefixIcon: Icon(Icons.person_outline),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: idCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: '학번 (숫자 7~10자리)',
                  prefixIcon: Icon(Icons.badge_outlined),
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pwCtrl,
                obscureText: hidePassword,
                decoration: InputDecoration(
                  labelText: '비밀번호 (6자 이상)',
                  prefixIcon: const Icon(Icons.lock_outline),
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      hidePassword
                          ? Icons.visibility_outlined
                          : Icons.visibility_off_outlined,
                    ),
                    onPressed: () =>
                        setState(() => hidePassword = !hidePassword),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: pw2Ctrl,
                obscureText: hidePassword,
                onSubmitted: (_) => _submit(),
                decoration: const InputDecoration(
                  labelText: '비밀번호 확인',
                  prefixIcon: Icon(Icons.lock_reset),
                  border: OutlineInputBorder(),
                ),
              ),
              if (error != null)
                Container(
                  margin: const EdgeInsets.only(top: 16),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppColors.dangerSoft,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.error_outline, color: AppColors.danger),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          error!,
                          style: const TextStyle(
                            color: AppColors.danger,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              SizedBox(
                height: 52,
                child: FilledButton(
                  onPressed: busy ? null : _submit,
                  child: Text(
                    busy ? '가입 중...' : '가입하기',
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}