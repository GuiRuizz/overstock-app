import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../api/problem.dart';
import '../theme.dart';
import '../widgets.dart';
import 'server_address.dart';
import 'session.dart';

class LoginPage extends ConsumerStatefulWidget {
  const LoginPage({super.key, required this.session});

  final SignedOut session;

  @override
  ConsumerState<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends ConsumerState<LoginPage> {
  final _form = GlobalKey<FormState>();
  late final _server = TextEditingController(text: widget.session.server);
  final _username = TextEditingController();
  final _password = TextEditingController();
  bool _hidden = true;
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _server.dispose();
    _username.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_sending || !_form.currentState!.validate()) return;
    setState(() {
      _sending = true;
      _error = null;
    });
    try {
      await ref
          .read(sessionProvider.notifier)
          .signIn(readServerAddress(_server.text)!, _username.text.trim(), _password.text);
    } catch (error) {
      if (!mounted) return;
      final refused = error is DioException && error.response?.statusCode == 401;
      setState(() => _error = refused ? 'Usuário ou senha incorretos.' : errorMessage(error));
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Scaffold(
      backgroundColor: AppColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Form(
                key: _form,
                child: AutofillGroup(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Image.asset(
                          'assets/images/logo.png',
                          height: 48,
                          excludeFromSemantics: true,
                        ),
                      ),
                      const SizedBox(height: 40),
                      Text('Entrar no Overstock', style: text.headlineMedium),
                      const SizedBox(height: 4),
                      Text(
                        'Separação de pedidos do armazém',
                        style: text.bodyMedium?.copyWith(color: AppColors.mutedForeground),
                      ),
                      const SizedBox(height: 24),
                      if (_error != null) ...[
                        ErrorText(_error!),
                        const SizedBox(height: 20),
                      ] else if (widget.session.expired) ...[
                        const Notice(
                          child: Text('Sua sessão terminou. Entre novamente para continuar.'),
                        ),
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
                        textInputAction: TextInputAction.next,
                        validator: (value) => value!.isEmpty ? 'Informe a senha.' : null,
                      ),
                      const SizedBox(height: 16),
                      TextFormField(
                        controller: _server,
                        decoration: const InputDecoration(
                          labelText: 'Endereço do servidor',
                          helperText: 'Peça ao administrador. Fica salvo neste celular.',
                        ),
                        keyboardType: TextInputType.url,
                        autocorrect: false,
                        onFieldSubmitted: (_) => _submit(),
                        validator: (value) => readServerAddress(value!) == null
                            ? 'Confira o endereço. Fora da rede local, ele precisa começar com https://.'
                            : null,
                      ),
                      const SizedBox(height: 24),
                      FilledButton(
                        onPressed: _submit,
                        child: Text(_sending ? 'Entrando…' : 'Entrar'),
                      ),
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
}
