import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/problem.dart';
import '../theme.dart';
import '../widgets.dart';
import 'lock_page.dart';
import 'phone_lock.dart';
import 'session.dart';

final _canRememberProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(phoneLockProvider).isAvailable(),
);

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, required this.session});

  final SignedOut session;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _remember = true;
  bool _typing = false;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.session.saved != null && widget.session.justOpened) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _unlock());
    }
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _send(Future<void> Function() action, String? Function(Object error) explain) async {
    if (_sending || !mounted) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      if (mounted) setState(() => _error = explain(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _unlock() => _send(
    ref.read(sessionProvider.notifier).unlock,
    (error) => error is PlatformException ? phoneLockMessage(error) : errorMessage(error),
  );

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    final remember = _remember && (ref.read(_canRememberProvider).value ?? false);
    final messenger = ScaffoldMessenger.of(context);
    await _send(
      () async {
        final saved = await ref
            .read(sessionProvider.notifier)
            .signIn(_username.text.trim(), _password.text, remember: remember);
        if (remember && !saved) {
          messenger.showSnackBar(
            const SnackBar(
              content: Text('Seu acesso não foi salvo. Na próxima vez, entre com a senha.'),
            ),
          );
        }
      },
      (error) => error is DioException && error.response?.statusCode == 401
          ? 'Usuário ou senha incorretos.'
          : errorMessage(error),
    );
  }

  @override
  Widget build(BuildContext context) {
    final saved = widget.session.saved;
    return EntrancePage(
      children: saved != null && !_typing ? _unlockWith(saved) : [_passwordForm(context, saved)],
    );
  }

  List<Widget> _unlockWith(SavedAccount saved) => [
    if (widget.session.expired) ...[_expired, const SizedBox(height: 20)],
    UnlockPanel(name: saved.name, error: _error, busy: _sending, onUnlock: _unlock),
    const SizedBox(height: 8),
    TextButton(
      onPressed: () => setState(() {
        _typing = true;
        _error = null;
      }),
      child: const Text('Entrar com a senha'),
    ),
    TextButton(
      onPressed: () => ref.read(sessionProvider.notifier).forget(),
      child: const Text('Remover este acesso do celular'),
    ),
  ];

  static const _expired = Notice(
    child: Text('Sua sessão terminou. Entre novamente para continuar.'),
  );

  Widget _passwordForm(BuildContext context, SavedAccount? saved) {
    final text = Theme.of(context).textTheme;
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Entrar no Overstock', style: text.headlineMedium),
            const SizedBox(height: 4),
            Text(
              'Separação de pedidos do armazém',
              style: text.bodyMedium?.copyWith(color: context.colors.mutedForeground),
            ),
            const SizedBox(height: 24),
            if (_error != null) ...[
              ErrorText(_error!),
              const SizedBox(height: 20),
            ] else if (widget.session.savedRefused) ...[
              const Notice(child: Text('O acesso salvo não vale mais. Entre com a senha.')),
              const SizedBox(height: 20),
            ] else if (widget.session.expired) ...[
              _expired,
              const SizedBox(height: 20),
            ],
            TextFormField(
              controller: _username,
              decoration: const InputDecoration(labelText: 'Usuário'),
              autofillHints: const [AutofillHints.username],
              autocorrect: false,
              textInputAction: TextInputAction.next,
              validator: (value) => value!.trim().isEmpty ? 'Informe o usuário.' : null,
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: _password,
              decoration: InputDecoration(
                labelText: 'Senha',
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Mostrar a senha' : 'Esconder a senha',
                  icon: Icon(_hidden ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              obscureText: _hidden,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _submit(),
              validator: (value) => value!.isEmpty ? 'Informe a senha.' : null,
            ),
            if (ref.watch(_canRememberProvider).value ?? false) ...[
              const SizedBox(height: 8),
              CheckboxListTile(
                value: _remember,
                onChanged: (value) => setState(() => _remember = value!),
                controlAffinity: ListTileControlAffinity.leading,
                contentPadding: EdgeInsets.zero,
                title: const Text('Salvar meu acesso'),
                subtitle: const Text('Da próxima vez, entre com a digital ou o PIN do celular.'),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(onPressed: _submit, child: Text(_sending ? 'Entrando…' : 'Entrar')),
            if (saved != null) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => setState(() {
                  _typing = false;
                  _error = null;
                }),
                child: const Text('Voltar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
