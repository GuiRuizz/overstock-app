import 'package:dio/dio.dart';

/// The refusal of the server, or null when it gave no answer that this app understands.
class Problem {
  const Problem({required this.code, this.requestId, this.orderId, this.countId});

  final String code;
  final String? requestId;

  /// With `picker_busy`, the order the person already has.
  final String? orderId;

  /// With `count_in_progress`, the open count.
  final String? countId;

  static Problem? of(Object? error) {
    final data = error is DioException ? error.response?.data : null;
    return switch (data) {
      {'code': final String code} => Problem(
        code: code,
        requestId: data['requestId'] as String?,
        orderId: data['orderId'] as String?,
        countId: data['countId'] as String?,
      ),
      _ => null,
    };
  }
}

const _byCode = {
  'validation_failed': 'Confira os dados informados.',
  'not_found': 'Este registro não existe mais. Atualize a lista.',
  'location_removed': 'Esta localização foi removida da planta. Escolha outra.',
  'not_reserved_here':
      'O pedido não tem mais essas unidades reservadas neste lugar. Confira a lista, que foi '
      'atualizada.',
  'tasks_open': 'Ainda há unidades reservadas para pegar. Confirme “Peguei” ou “Não encontrei” em cada lugar.',
  'order_not_open': 'Este pedido já foi separado ou cancelado.',
  'order_being_picked': 'Outra pessoa já está separando este pedido.',
  'picker_busy': 'Você já está separando outro pedido. Conclua ou libere esse pedido antes.',
  'session_expired': 'A separação foi encerrada, porque o pedido foi liberado ou ficou 2 horas sem ações. Comece de novo: o que já foi separado continua registrado.',
  'not_session_owner': 'Outra pessoa está separando este pedido agora.',
  'order_cancelled': 'O pedido foi cancelado no ERP.',
  'order_completed': 'A separação deste pedido já foi concluída.',
  'units_exceed_line': 'O pedido não precisa de tantas unidades. Confira quanto ainda falta.',
  'units_exceed_return': 'Não há tantas unidades a devolver. Confira a quantidade atual.',
  'pick_already_undone': 'Esta retirada já foi desfeita ou devolvida.',
  'not_recorded_here':
      'O produto já não está registrado neste lugar. Confira o lugar atual na lista.',
  'units_missing': 'Ainda faltam unidades neste pedido. Feche esta janela e confira a lista.',
  'returns_pending': 'Antes de concluir, devolva ao estoque as unidades separadas a mais.',
  'idempotency_key_reused':
      'Não foi possível confirmar este envio. Confira a lista antes de tentar novamente.',
  'mode_not_volatile': 'A contagem é só para o estoque volátil, e o armazém está no modo fixo.',
  'count_in_progress': 'Já existe uma contagem em andamento. Só pode haver uma por vez.',
  'count_closed': 'Esta contagem já foi concluída ou cancelada.',
  'count_incomplete': 'A contagem não foi concluída, porque ainda faltam localizações ou produtos. Confira o que falta.',
  'quantity_required': 'Informe a quantidade de cada produto.',
  'version_conflict':
      'O registro deste lugar mudou enquanto você contava. Confira a lista atual. O que você marcou '
      'continua marcado.',
  'feature_disabled':
      'Este recurso está desligado para a sua empresa no aplicativo. Fale com o administrador.',
  'company_inactive':
      'O acesso da sua empresa está desativado. Fale com o responsável pelo Overstock.',
  'role_not_allowed': 'Sua conta não tem permissão para fazer isso.',
};

String errorMessage(Object error) {
  final response = error is DioException ? error.response : null;
  if (response == null) {
    return error is DioException
        ? 'Não foi possível falar com o servidor. Verifique a conexão e tente novamente.'
        : 'O aplicativo não entendeu a resposta do servidor. Tente novamente.';
  }
  if (response.statusCode == 429) {
    final wait = int.tryParse(response.headers.value('retry-after') ?? '');
    return 'Muitas tentativas seguidas. '
        '${wait == null ? 'Aguarde um pouco' : 'Aguarde ${_formatWait(wait)}'} e tente novamente.';
  }
  final problem = Problem.of(error);
  final known = _byCode[problem?.code];
  if (known != null) return known;
  final id = problem?.requestId;
  return 'O servidor não concluiu a operação. Tente novamente.'
      '${id == null ? '' : ' Se continuar, informe o código $id ao suporte.'}';
}

String _formatWait(int seconds) {
  final (value, unit) = seconds < 60 ? (seconds, 'segundo') : ((seconds / 60).ceil(), 'minuto');
  return '$value $unit${value == 1 ? '' : 's'}';
}
