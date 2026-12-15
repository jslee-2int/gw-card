import 'package:material_ui/material_ui.dart';

import '../api/api_client.dart';
import '../auth/session.dart';
import '../ui/theme.dart';
import 'two_factor_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key, required this.session});

  final Session session;

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  late final _username = TextEditingController(
    text: widget.session.lastUsername,
  );
  final _password = TextEditingController();
  late final _server = TextEditingController(text: widget.session.serverUrl);
  bool _busy = false;
  bool _obscure = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = widget.session.message;
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      if (_server.text.trim() != widget.session.serverUrl) {
        await widget.session.setServerUrl(_server.text);
      }
      final challenge = await widget.session.login(
        _username.text.trim(),
        _password.text,
      );
      if (challenge != null && mounted) {
        // 2단계 인증: 성공하면 Session이 loggedIn으로 바뀌어 홈으로 이동
        await Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                TwoFactorScreen(session: widget.session, challenge: challenge),
          ),
        );
      }
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Align(
                      alignment: Alignment.centerLeft,
                      child: CompanyLogo(height: 34),
                    ),
                    const SizedBox(height: 32),
                    Text.rich(
                      TextSpan(
                        style: theme.textTheme.headlineMedium!.copyWith(
                          color: context.colors.faint,
                        ),
                        children: [
                          TextSpan(
                            text: '법인카드 영수증,\n',
                            style: theme.textTheme.headlineMedium,
                          ),
                          const TextSpan(text: '찍으면 등록돼요.'),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '그룹웨어 계정으로 로그인하세요',
                      style: theme.textTheme.bodyMedium!.copyWith(
                        color: context.colors.muted,
                      ),
                    ),
                    const SizedBox(height: 32),
                    TextFormField(
                      controller: _username,
                      decoration: const InputDecoration(
                        labelText: '사용자명',
                        prefixIcon: Icon(Icons.person_outline),
                      ),
                      autofillHints: const [AutofillHints.username],
                      textInputAction: TextInputAction.next,
                      validator: (v) => (v == null || v.trim().isEmpty)
                          ? '사용자명을 입력하세요'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _password,
                      obscureText: _obscure,
                      decoration: InputDecoration(
                        labelText: '비밀번호',
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          icon: Icon(
                            _obscure ? Icons.visibility_off : Icons.visibility,
                          ),
                          onPressed: () => setState(() => _obscure = !_obscure),
                        ),
                      ),
                      autofillHints: const [AutofillHints.password],
                      onFieldSubmitted: (_) => _submit(),
                      validator: (v) =>
                          (v == null || v.isEmpty) ? '비밀번호를 입력하세요' : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ],
                    const SizedBox(height: 20),
                    FilledButton(
                      onPressed: _busy ? null : _submit,
                      child: _busy
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('로그인'),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '한 번 로그인하면 30일 동안 사용하지 않을 때까지 자동으로 로그인됩니다.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall!.copyWith(
                        color: context.colors.muted,
                      ),
                    ),
                    const SizedBox(height: 16),
                    ExpansionTile(
                      title: const Text('서버 설정'),
                      // 기본 주소 없이 빌드했고 아직 입력한 적도 없으면 펼쳐서 입력을 받는다
                      initiallyExpanded: widget.session.serverUrl.isEmpty,
                      tilePadding: EdgeInsets.zero,
                      children: [
                        TextFormField(
                          controller: _server,
                          keyboardType: TextInputType.url,
                          decoration: const InputDecoration(
                            labelText: '서버 주소',
                            hintText: exampleServerUrl,
                          ),
                          validator: (v) {
                            final uri = Uri.tryParse((v ?? '').trim());
                            return (uri == null ||
                                    !uri.hasScheme ||
                                    uri.host.isEmpty)
                                ? '그룹웨어 주소를 입력하세요 (예: $exampleServerUrl)'
                                : null;
                          },
                        ),
                        const SizedBox(height: 8),
                      ],
                    ),
                    const SizedBox(height: 24),
                    Text(
                      appCredit,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: context.colors.faint,
                        fontSize: 12,
                      ),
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
