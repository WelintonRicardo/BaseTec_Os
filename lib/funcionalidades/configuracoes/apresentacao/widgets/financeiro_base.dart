import 'operacao_base.dart';

class FinanceiroBase {
  static String erro(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') ||
        t.contains('PGRST205') ||
        t.contains('42P01')) {
      return 'As tabelas do Financeiro ainda não existem. '
          'Rode o arquivo 11_financeiro.sql no SQL Editor do Supabase.';
    }
    if (t.contains('23505') || t.contains('duplicate key')) {
      return 'Já existe um item com esse nome.';
    }
    return OperacaoBase.mensagemErro(e);
  }
}
