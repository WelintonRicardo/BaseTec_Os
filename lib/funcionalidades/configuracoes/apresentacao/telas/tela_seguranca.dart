import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import '../widgets/config_blocos.dart';
import '../widgets/operacao_base.dart';
import '../widgets/rotas_base.dart' show ChaveConfig, DeslizanteConfig;

class TelaSeguranca extends StatefulWidget {
  const TelaSeguranca({super.key});

  @override
  State<TelaSeguranca> createState() => _TelaSegurancaState();
}

class _TelaSegurancaState extends State<TelaSeguranca> {
  bool _carregando = true, _salvando = false, _alterado = false;
  String? _erro, _empresaId;

  double _senhaMinima = 8;
  bool _historico = true;
  int _retencao = 365;

  final _nova = TextEditingController();
  final _confirma = TextEditingController();
  bool _trocando = false, _ver = false;

  static const _prazos = [30, 90, 180, 365, 730, 1095];

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _nova.dispose();
    _confirma.dispose();
    super.dispose();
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

  Future<void> _carregar() async {
    try {
      final id = await OperacaoBase.empresaId();
      final r = await OperacaoBase.client
          .from('empresa_config_seguranca')
          .select()
          .eq('empresa_id', id)
          .maybeSingle();
      if (r != null) {
        _senhaMinima = ((r['senha_minima'] as num?) ?? 8).toDouble();
        _historico = r['historico_ativo'] != false;
        final d = ((r['historico_retencao_dias'] as num?) ?? 365).toInt();
        _retencao = _prazos.contains(d) ? d : 365;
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

  void _m(VoidCallback f) => setState(() {
        f();
        _alterado = true;
      });

  Future<void> _salvar() async {
    setState(() => _salvando = true);
    try {
      await OperacaoBase.client.from('empresa_config_seguranca').upsert({
        'empresa_id': _empresaId,
        'senha_minima': _senhaMinima.round(),
        'historico_ativo': _historico,
        'historico_retencao_dias': _retencao,
        'atualizado_em': DateTime.now().toUtc().toIso8601String(),
      });
      if (!mounted) return;
      setState(() {
        _alterado = false;
        _salvando = false;
      });
      OperacaoBase.salvoEVolta(context, 'Segurança salva.');
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      OperacaoBase.aviso(context, 'Erro ao salvar: ${_mensagem(e)}');
    }
  }

  Future<void> _trocarSenha() async {
    final nova = _nova.text;
    if (nova.length < _senhaMinima.round()) {
      OperacaoBase.aviso(
          context, 'A senha precisa ter ao menos ${_senhaMinima.round()} caracteres.');
      return;
    }
    if (nova != _confirma.text) {
      OperacaoBase.aviso(context, 'As senhas não conferem.');
      return;
    }
    setState(() => _trocando = true);
    try {
      await Supabase.instance.client.auth.updateUser(UserAttributes(password: nova));
      if (!mounted) return;
      _nova.clear();
      _confirma.clear();
      setState(() => _trocando = false);
      OperacaoBase.aviso(context, 'Senha alterada.', ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _trocando = false);
      OperacaoBase.aviso(context, 'Não foi possível alterar a senha: $e');
    }
  }

  String _rotuloPrazo(int d) => d >= 365
      ? '${d ~/ 365} ano${d >= 730 ? 's' : ''}'
      : '$d dias';

  Widget _moldura(Widget principal) {
    return LayoutConfig(
      hero: const HeroConfig(
        icone: Icons.shield_outlined,
        titulo: 'Segurança',
        descricao:
            'Defina regras de senha e o registro de atividades da sua empresa.',
      ),
      principal: principal,
      lateral: const PainelLateralConfig(
        comoFunciona:
            'Aqui você controla a política de senhas dos usuários e se as atividades da empresa ficam registradas no histórico.',
        dicas: [
          'Senhas maiores são mais seguras. Use pelo menos 8 caracteres.',
          'Manter o histórico de atividades ajuda a descobrir quem alterou o quê.',
          'Troque sua senha com regularidade na seção "Minha senha".',
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final email = Supabase.instance.client.auth.currentUser?.email ?? '-';
    return PaginaOperacao(
      titulo: 'Segurança',
      carregando: _carregando,
      erro: _erro,
      alterado: _alterado,
      salvando: _salvando,
      onSalvar: _salvar,
      larguraMaxima: 1180,
      corpo: _moldura(Column(children: [
        SecaoOperacao(
          titulo: 'Política de senhas',
          descricao:
              'Vale para novos administradores, técnicos e senhas redefinidas.',
          icone: Icons.password_rounded,
          filhos: [
            DeslizanteConfig(
              titulo: 'Tamanho mínimo da senha',
              sub: 'Entre 8 e 20 caracteres.',
              valor: _senhaMinima,
              min: 8,
              max: 20,
              divisoes: 12,
              unidade: ' caracteres',
              onChanged: (v) => _m(() => _senhaMinima = v),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Histórico de atividades',
          descricao: 'Registra quem alterou OS, técnicos, configurações e usuários.',
          icone: Icons.history_rounded,
          filhos: [
            ChaveConfig(
              titulo: 'Registrar atividades',
              sub: 'Ao desligar, novos registros deixam de ser gravados.',
              valor: _historico,
              onChanged: (v) => _m(() => _historico = v),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<int>(
              initialValue: _retencao,
              dropdownColor: AppCores.cardEscuro,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: OperacaoBase.deco('Manter registros por'),
              items: [
                for (final d in _prazos)
                  DropdownMenuItem(value: d, child: Text(_rotuloPrazo(d))),
              ],
              onChanged: (v) {
                if (v != null) _m(() => _retencao = v);
              },
            ),
            const SizedBox(height: 6),
            const Text(
              'Registros mais antigos são removidos quando você usa '
              '"Limpar antigos" no Histórico de atividades.',
              style: TextStyle(color: AppCores.textoCinza, fontSize: 12),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Minha senha',
          descricao: 'Conta: $email',
          icone: Icons.lock_reset_rounded,
          filhos: [
            TextField(
              controller: _nova,
              obscureText: !_ver,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: OperacaoBase.deco('Nova senha').copyWith(
                suffixIcon: IconButton(
                  icon: Icon(_ver ? Icons.visibility_off : Icons.visibility,
                      color: AppCores.textoSecundario),
                  onPressed: () => setState(() => _ver = !_ver),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _confirma,
              obscureText: !_ver,
              style: const TextStyle(color: AppCores.textoPrincipal),
              decoration: OperacaoBase.deco('Confirmar nova senha'),
            ),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerRight,
              child: ElevatedButton.icon(
                onPressed: _trocando ? null : _trocarSenha,
                icon: _trocando
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white))
                    : const Icon(Icons.check_rounded, size: 18),
                label: const Text('Alterar senha'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppCores.primaria,
                  foregroundColor: Colors.white,
                ),
              ),
            ),
          ],
        ),
        SecaoOperacao(
          titulo: 'Como seus dados são protegidos',
          icone: Icons.verified_user_outlined,
          filhos: const [
            _Linha('Cada empresa só enxerga os próprios dados (isolamento no banco).'),
            _Linha('Técnicos não acessam financeiro nem configurações.'),
            _Linha('Administradores não acessam financeiro, planos nem dados da empresa.'),
            _Linha('Senhas nunca são exibidas e os dados de cartão não são armazenados.'),
          ],
        ),
      ])),
    );
  }
}

class _Linha extends StatelessWidget {
  final String texto;
  const _Linha(this.texto);

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.check_circle_outline,
              size: 16, color: AppCores.concluido),
          const SizedBox(width: 8),
          Expanded(
            child: Text(texto,
                style: const TextStyle(
                    color: AppCores.textoSecundario, fontSize: 13)),
          ),
        ]),
      );
}
