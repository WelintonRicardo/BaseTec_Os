import 'package:flutter/material.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart' show ChaveConfig;

/// O gestor define o que o ADMINISTRADOR pode fazer.
class TelaPermissoes extends StatefulWidget {
  const TelaPermissoes({super.key});

  @override
  State<TelaPermissoes> createState() => _TelaPermissoesState();
}

class _TelaPermissoesState extends State<TelaPermissoes> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  bool _tecnicos = true,
      _os = true,
      _pdf = true,
      _gastos = true,
      _config = false;

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final r = await OperacaoBase.client
          .from('empresa_permissoes_admin')
          .select()
          .eq('empresa_id', id)
          .maybeSingle();
      if (r != null) {
        _tecnicos = r['gerenciar_tecnicos'] != false;
        _os = r['gerenciar_os'] != false;
        _pdf = r['central_pdf'] != false;
        _gastos = r['ver_gastos_tecnicos'] != false;
        _config = r['editar_config_operacional'] == true;
      }
      if (!mounted) return;
      setState(() {
        _empresaId = id;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = _mensagem(e);
        _carregando = false;
      });
    }
  }

  String _mensagem(Object e) {
    final t = e.toString();
    if (t.contains('does not exist') ||
        t.contains('PGRST205') ||
        t.contains('42P01')) {
      return 'As tabelas de Administração ainda não existem. '
          'Rode o arquivo 13_administracao.sql no SQL Editor do Supabase.';
    }
    return OperacaoBase.mensagemErro(e);
  }

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await OperacaoBase.client.from('empresa_permissoes_admin').upsert({
        'empresa_id': _empresaId,
        'gerenciar_tecnicos': _tecnicos,
        'gerenciar_os': _os,
        'central_pdf': _pdf,
        'ver_gastos_tecnicos': _gastos,
        'editar_config_operacional': _config,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.aviso(
          context, 'Permissões salvas. Valem no próximo login do administrador.',
          ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${_mensagem(e)}');
    }
  }

  Widget _bloqueado(String t) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(children: [
          const Icon(Icons.lock_rounded, size: 16, color: AppCores.textoCinza),
          const SizedBox(width: 8),
          Expanded(
            child: Text(t,
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 13)),
          ),
        ]),
      );

  Widget _moldura(Widget principal) {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.admin_panel_settings_outlined,
        titulo: 'Permissões',
        descricao:
            'Defina o que o administrador da sua empresa pode fazer no sistema.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Ligue ou desligue cada função do administrador. Itens bloqueados ficam sob controle exclusivo do dono da conta.',
        dicas: [
          'Dê ao administrador só o que ele precisa no dia a dia.',
          'Funções sensíveis, como dados da empresa, ficam só com o dono.',
          'Lembre de tocar em Salvar ao terminar.',
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return PaginaOperacao(
      titulo: 'Permissões',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _moldura(Column(children: [
        SecaoOperacao(
          titulo: 'O que o administrador pode fazer',
          descricao:
              'O administrador sempre acessa as agendas dos técnicos e o painel administrativo.',
          icone: Icons.admin_panel_settings_outlined,
          filhos: [
            ChaveConfig(
              titulo: 'Cadastrar técnicos',
              sub: 'Cria novos técnicos (respeitando o limite do plano).',
              valor: _tecnicos,
              onChanged: (v) => _m(() => _tecnicos = v),
            ),
            ChaveConfig(
              titulo: 'Gerenciar ordens de serviço',
              sub: 'Criar, editar e reatribuir OS.',
              valor: _os,
              onChanged: (v) => _m(() => _os = v),
            ),
            ChaveConfig(
              titulo: 'Central PDF',
              sub: 'Gerar e consultar documentos em PDF.',
              valor: _pdf,
              onChanged: (v) => _m(() => _pdf = v),
            ),
            ChaveConfig(
              titulo: 'Ver gastos dos técnicos',
              sub: 'Despesas lançadas pelos técnicos em campo.',
              valor: _gastos,
              onChanged: (v) => _m(() => _gastos = v),
            ),
            ChaveConfig(
              titulo: 'Editar configurações operacionais',
              sub:
                  'Horários, regras das OS, serviços, status, rotas e notificações.',
              valor: _config,
              onChanged: (v) => _m(() => _config = v),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Sempre exclusivo do gestor',
          descricao: 'Não pode ser liberado ao administrador.',
          icone: Icons.lock_outline_rounded,
          filhos: [
            _bloqueado('Financeiro (lançamentos, receitas, despesas, contas)'),
            _bloqueado('Planos, assinatura e técnicos adicionais'),
            _bloqueado('Dados da empresa, identidade visual e informações comerciais'),
            _bloqueado('Usuários, permissões, segurança e histórico'),
          ],
        ),
      ])),
    );
  }
}
