import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';

/// Utilidades compartilhadas pelas telas de Operação.
class OperacaoBase {
  static SupabaseClient get client => Supabase.instance.client;

  static Future<String> empresaId() async {
    final user = client.auth.currentUser;
    if (user == null) throw 'Sessão expirada. Entre novamente.';
    final perfil = await client
        .from('perfis')
        .select('empresa_id')
        .eq('id', user.id)
        .maybeSingle();
    final id = perfil?['empresa_id']?.toString();
    if (id == null) throw 'Empresa não encontrada para este usuário.';
    return id;
  }

  /// Traduz erro de tabela inexistente em instrução clara.
  static String mensagemErro(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') || t.contains('PGRST205') || t.contains('42P01')) {
      return 'As tabelas de Operação ainda não existem. '
          'Rode o arquivo 09_operacao.sql no SQL Editor do Supabase.';
    }
    return t;
  }

  static Color cor(String hex) {
    final h = hex.replaceAll('#', '');
    return Color(int.parse('FF$h', radix: 16));
  }

  static void aviso(BuildContext context, String msg, {bool ok = false}) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppCores.concluido : Colors.redAccent,
    ));
  }

  /// Confirma que salvou (aviso discreto e bonito) e volta para a tela
  /// anterior. O aviso continua visível por alguns segundos na tela que volta.
  static void salvoEVolta(BuildContext context, String msg) {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final largura = MediaQuery.of(context).size.width;

    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          width: largura > 420 ? 380 : largura - 32,
          duration: const Duration(seconds: 3),
          backgroundColor: AppCores.cardEscuro,
          elevation: 8,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: AppCores.concluido.withValues(alpha: 0.6),
            ),
          ),
          content: Row(
            children: [
              const Icon(
                Icons.check_circle_rounded,
                color: AppCores.concluido,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  msg,
                  style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );

    // Espera o quadro atual terminar antes de fechar a tela.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (navigator.mounted && navigator.canPop()) {
        navigator.pop(true);
      }
    });
  }

  static InputDecoration deco(String rotulo, {String? dica, String? sufixo}) =>
      InputDecoration(
        labelText: rotulo,
        hintText: dica,
        suffixText: sufixo,
        hintStyle: const TextStyle(color: AppCores.textoCinza, fontSize: 13),
        labelStyle: const TextStyle(color: AppCores.textoSecundario),
        filled: true,
        fillColor: AppCores.fundoEscuro,
        isDense: true,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.bordaEscura),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: AppCores.primaria),
        ),
      );
}

/// Cartão de seção padrão.
class SecaoOperacao extends StatelessWidget {
  final String titulo;
  final String? descricao;
  final IconData icone;
  final List<Widget> filhos;
  final Widget? acao;

  const SecaoOperacao({
    super.key,
    required this.titulo,
    required this.icone,
    required this.filhos,
    this.descricao,
    this.acao,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Icon(icone, size: 20, color: AppCores.primaria),
            const SizedBox(width: 8),
            Expanded(
              child: Text(titulo,
                  style: const TextStyle(
                      color: AppCores.textoPrincipal,
                      fontSize: 16,
                      fontWeight: FontWeight.w700)),
            ),
            ?acao,
          ]),
          if (descricao != null) ...[
            const SizedBox(height: 4),
            Text(descricao!,
                style: const TextStyle(
                    color: AppCores.textoCinza, fontSize: 12.5)),
          ],
          const SizedBox(height: 14),
          ...filhos,
        ],
      ),
    );
  }
}

/// Estrutura de página com barra de salvar fixa e proteção contra saída.
class PaginaOperacao extends StatelessWidget {
  final String titulo;
  final bool carregando;
  final String? erro;
  final bool alterado;
  final bool salvando;
  final VoidCallback onSalvar;
  final Widget corpo;

  /// Largura máxima do conteúdo (telas com painel lateral usam mais).
  final double larguraMaxima;

  const PaginaOperacao({
    super.key,
    required this.titulo,
    required this.carregando,
    required this.erro,
    required this.alterado,
    required this.salvando,
    required this.onSalvar,
    required this.corpo,
    this.larguraMaxima = 900,
  });

  Future<bool> _confirmar(BuildContext context) async {
    final r = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Descartar alterações?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: const Text('Você tem alterações não salvas.',
            style: TextStyle(color: AppCores.textoSecundario)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Continuar editando')),
          TextButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Descartar')),
        ],
      ),
    );
    return r ?? false;
  }

  @override
  Widget build(BuildContext context) {
    final pronto = !carregando && erro == null;
    return PopScope(
      canPop: !alterado,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final sair = await _confirmar(context);
        if (sair && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          foregroundColor: AppCores.textoPrincipal,
          elevation: 0,
          title: Text(titulo),
        ),
        body: carregando
            ? const Center(child: CircularProgressIndicator())
            : erro != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(erro!,
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: AppCores.textoSecundario)),
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: larguraMaxima),
                        child: corpo,
                      ),
                    ),
                  ),
        bottomNavigationBar: pronto ? _barra(context) : null,
      ),
    );
  }

  Widget _barra(BuildContext context) {
    return Container(
      padding: EdgeInsets.fromLTRB(
          16, 10, 16, 10 + MediaQuery.of(context).padding.bottom),
      decoration: const BoxDecoration(
        color: AppCores.navbar,
        border: Border(top: BorderSide(color: AppCores.bordaEscura)),
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: larguraMaxima),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  alterado ? 'Alterações não salvas' : 'Tudo salvo',
                  style: TextStyle(
                    color: alterado
                        ? Colors.orangeAccent
                        : AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: (alterado && !salvando) ? onSalvar : null,
                icon: salvando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.save_rounded, size: 18),
                label: const Text('Salvar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
