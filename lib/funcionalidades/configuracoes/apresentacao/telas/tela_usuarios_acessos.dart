import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/operacao_base.dart';

/// Lista quem acessa o sistema e permite criar/remover administradores
/// e redefinir senhas. Somente o gestor.
class TelaUsuariosAcessos extends StatefulWidget {
  const TelaUsuariosAcessos({super.key});

  @override
  State<TelaUsuariosAcessos> createState() => _TelaUsuariosAcessosState();
}

class _TelaUsuariosAcessosState extends State<TelaUsuariosAcessos> {
  bool _carregando = true;
  String? _erro;
  List<Map<String, dynamic>> _usuarios = [];

  SupabaseClient get _c => Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    setState(() {
      _carregando = true;
      _erro = null;
    });
    try {
      final r = await _c.rpc('listar_usuarios_empresa');
      _usuarios = (r as List).map((e) => Map<String, dynamic>.from(e)).toList();
    } catch (e) {
      final t = e.toString();
      _erro = (t.contains('does not exist') || t.contains('PGRST202') || t.contains('42883'))
          ? 'Rode o arquivo 13_administracao.sql no SQL Editor do Supabase.'
          : t.contains('Somente o gestor')
              ? 'Somente o gestor pode ver os usuários.'
              : t;
    }
    if (mounted) setState(() => _carregando = false);
  }

  Future<String?> _chamar(Map<String, dynamic> corpo) async {
    try {
      final r = await _c.functions.invoke('gerenciar-usuario', body: corpo);
      final d = r.data;
      if (d is Map && d['erro'] != null) return d['erro'].toString();
      return null;
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['erro'] != null) return d['erro'].toString();
      return 'Falha ao executar (${e.status}). A função gerenciar-usuario foi publicada?';
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> _novoAdministrador() async {
    final nome = TextEditingController();
    final email = TextEditingController();
    final senha = TextEditingController();
    bool salvando = false;
    String? msg;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: const Text('Novo administrador',
              style: TextStyle(color: AppCores.textoPrincipal)),
          content: SizedBox(
            width: 380,
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                const Text(
                  'Acessa as agendas dos técnicos e o painel administrativo. '
                  'Não vê financeiro nem planos.',
                  style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: nome,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('Nome'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: email,
                  keyboardType: TextInputType.emailAddress,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('E-mail (será o login)'),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: senha,
                  obscureText: true,
                  style: const TextStyle(color: AppCores.textoPrincipal),
                  decoration: OperacaoBase.deco('Senha inicial'),
                ),
                if (msg != null) ...[
                  const SizedBox(height: 10),
                  Text(msg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
                ],
              ]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: salvando ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: salvando
                  ? null
                  : () async {
                      setD(() {
                        salvando = true;
                        msg = null;
                      });
                      final erro = await _chamar({
                        'acao': 'criar_administrador',
                        'nome': nome.text,
                        'email': email.text,
                        'senha': senha.text,
                      });
                      if (!ctx.mounted) return;
                      if (erro != null) {
                        setD(() {
                          salvando = false;
                          msg = erro;
                        });
                        return;
                      }
                      Navigator.pop(ctx);
                    },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria, foregroundColor: Colors.white),
              child: Text(salvando ? 'Criando...' : 'Criar'),
            ),
          ],
        ),
      ),
    );

    nome.dispose();
    email.dispose();
    senha.dispose();
    await _carregar();
  }

  Future<void> _redefinirSenha(Map<String, dynamic> u) async {
    final senha = TextEditingController();
    bool salvando = false;
    String? msg;

    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setD) => AlertDialog(
          backgroundColor: AppCores.cardEscuro,
          title: Text('Nova senha de ${u['nome'] ?? 'usuário'}',
              style: const TextStyle(color: AppCores.textoPrincipal, fontSize: 17)),
          content: SizedBox(
            width: 360,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: senha,
                obscureText: true,
                style: const TextStyle(color: AppCores.textoPrincipal),
                decoration: OperacaoBase.deco('Nova senha'),
              ),
              if (msg != null) ...[
                const SizedBox(height: 10),
                Text(msg!, style: const TextStyle(color: Colors.redAccent, fontSize: 12.5)),
              ],
            ]),
          ),
          actions: [
            TextButton(
              onPressed: salvando ? null : () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton(
              onPressed: salvando
                  ? null
                  : () async {
                      setD(() {
                        salvando = true;
                        msg = null;
                      });
                      final erro = await _chamar({
                        'acao': 'redefinir_senha',
                        'user_id': u['user_id'],
                        'senha': senha.text,
                      });
                      if (!ctx.mounted) return;
                      if (erro != null) {
                        setD(() {
                          salvando = false;
                          msg = erro;
                        });
                        return;
                      }
                      Navigator.pop(ctx);
                      if (mounted) OperacaoBase.aviso(context, 'Senha redefinida.', ok: true);
                    },
              style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria, foregroundColor: Colors.white),
              child: Text(salvando ? 'Salvando...' : 'Redefinir'),
            ),
          ],
        ),
      ),
    );
    senha.dispose();
  }

  Future<void> _remover(Map<String, dynamic> u) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppCores.cardEscuro,
        title: const Text('Remover administrador?',
            style: TextStyle(color: AppCores.textoPrincipal)),
        content: Text(
          '${u['nome'] ?? u['email']} perderá o acesso e o login será excluído. '
          'Isso não pode ser desfeito.',
          style: const TextStyle(color: AppCores.textoSecundario),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remover', style: TextStyle(color: Colors.redAccent)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    final erro = await _chamar({'acao': 'remover_administrador', 'user_id': u['user_id']});
    if (!mounted) return;
    if (erro != null) {
      OperacaoBase.aviso(context, erro);
      return;
    }
    OperacaoBase.aviso(context, 'Administrador removido.', ok: true);
    _carregar();
  }

  String _data(dynamic v) {
    if (v == null) return 'nunca acessou';
    final d = DateTime.tryParse(v.toString())?.toLocal();
    if (d == null) return '-';
    String p(int n) => n.toString().padLeft(2, '0');
    return '${p(d.day)}/${p(d.month)}/${d.year} ${p(d.hour)}:${p(d.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoPrincipal,
        elevation: 0,
        title: const Text('Usuários e acessos'),
        actions: [
          IconButton(onPressed: _carregar, icon: const Icon(Icons.refresh_rounded)),
        ],
      ),
      floatingActionButton: (_carregando || _erro != null)
          ? null
          : FloatingActionButton.extended(
              onPressed: _novoAdministrador,
              backgroundColor: AppCores.primaria,
              foregroundColor: Colors.white,
              icon: const Icon(Icons.person_add_alt_1_rounded),
              label: const Text('Administrador'),
            ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : _erro != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(_erro!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(color: AppCores.textoSecundario)),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90),
                  children: [
                    Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 900),
                        child: Column(children: [
                          _legenda(),
                          for (final u in _usuarios) _cartao(u),
                        ]),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _legenda() => Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 14),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppCores.cardEscuro,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: AppCores.bordaEscura),
        ),
        child: const Text(
          'Gestor: acesso total.  Administrador: agendas dos técnicos e painel '
          'administrativo, sem financeiro nem planos.  Técnico: somente o '
          'próprio app.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
        ),
      );

  Widget _cartao(Map<String, dynamic> u) {
    final tipo = u['tipo']?.toString() ?? 'gestor';
    final cor = tipo == 'gestor'
        ? AppCores.primaria
        : tipo == 'administrador'
            ? Colors.amber
            : AppCores.concluido;
    final rotulo = tipo == 'gestor'
        ? 'Gestor'
        : tipo == 'administrador'
            ? 'Administrador'
            : 'Técnico';
    final euMesmo = u['user_id']?.toString() == _c.auth.currentUser?.id;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(children: [
        CircleAvatar(
          backgroundColor: cor.withValues(alpha: 0.18),
          child: Icon(
            tipo == 'tecnico' ? Icons.engineering_rounded : Icons.person_rounded,
            color: cor,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Flexible(
                child: Text(
                  '${u['nome'] ?? u['email'] ?? 'Sem nome'}${euMesmo ? ' (você)' : ''}',
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                      color: AppCores.textoPrincipal, fontWeight: FontWeight.w700),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: cor.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(rotulo,
                    style: TextStyle(color: cor, fontSize: 11, fontWeight: FontWeight.w700)),
              ),
            ]),
            const SizedBox(height: 2),
            Text(u['email']?.toString() ?? '-',
                style: const TextStyle(color: AppCores.textoSecundario, fontSize: 12.5)),
            Text('Último acesso: ${_data(u['ultimo_acesso'])}',
                style: const TextStyle(color: AppCores.textoCinza, fontSize: 11.5)),
          ]),
        ),
        if (tipo != 'gestor')
          PopupMenuButton<String>(
            color: AppCores.cardEscuro,
            icon: const Icon(Icons.more_vert, color: AppCores.textoSecundario),
            onSelected: (v) {
              if (v == 'senha') _redefinirSenha(u);
              if (v == 'remover') _remover(u);
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                  value: 'senha',
                  child: Text('Redefinir senha',
                      style: TextStyle(color: AppCores.textoPrincipal))),
              if (tipo == 'administrador')
                const PopupMenuItem(
                    value: 'remover',
                    child: Text('Remover',
                        style: TextStyle(color: Colors.redAccent))),
            ],
          ),
      ]),
    );
  }
}
