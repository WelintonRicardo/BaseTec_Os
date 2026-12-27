import 'package:basetec_os/compartilhado/alerta/aviso_sonoro.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Preenche a localização das OS que estão sem coordenada (só o gestor).
///
/// "Simular" consulta e mostra o resultado SEM alterar nenhuma OS.
/// "Aplicar" grava só os endereços de precisão exata; os demais ficam
/// na lista "Para revisar". O servidor confere o gestor, o teto diário
/// de consultas e a empresa.
class TelaLocalizarEnderecos extends StatefulWidget {
  const TelaLocalizarEnderecos({super.key});

  @override
  State<TelaLocalizarEnderecos> createState() => _TelaLocalizarEnderecosState();
}

class _TelaLocalizarEnderecosState extends State<TelaLocalizarEnderecos> {
  bool _trabalhando = false;
  bool _aceitarRua = false;
  String? _erro;
  Map<String, dynamic>? _res;

  Future<void> _executar({required bool simular}) async {
    if (_trabalhando) return;

    if (!simular) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Gravar localizações?'),
          content: Text(
            _aceitarRua
                ? 'Vai gravar a localização dos endereços de precisão exata '
                    'e dos que foram localizados só até a rua (menos precisos), '
                    'nas OS sem coordenada (até 50 endereços por vez). '
                    'Não avisa técnico nem base.'
                : 'Vai gravar a localização só dos endereços de precisão exata, '
                    'nas OS que estão sem coordenada (até 50 endereços por vez). '
                    'Os demais ficam para você revisar. Não avisa técnico nem base.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancelar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Gravar'),
            ),
          ],
        ),
      );

      if (ok != true) return;
    }

    // Gravar muda várias OS de uma vez: o aviso sonoro da base fica em
    // silêncio durante a gravação. O que foi atualizado aparece nesta tela.
    if (!simular) AvisoSonoro.silenciarPor(const Duration(seconds: 180));

    setState(() {
      _trabalhando = true;
      _erro = null;
    });

    try {
      final resposta = await Supabase.instance.client.functions
          .invoke(
            'geocodificar-lote',
            body: {
              'simular': simular,
              'limite': 50,
              'aceitar_rua': _aceitarRua,
            },
          )
          .timeout(const Duration(seconds: 150));

      final dados = resposta.data;

      if (dados is! Map) throw 'Resposta inesperada do servidor.';

      if (!mounted) return;

      setState(() => _res = Map<String, dynamic>.from(dados));
    } on FunctionException catch (e) {
      final d = e.details;

      if (!mounted) return;

      setState(
        () => _erro = d is Map && d['erro'] != null
            ? d['erro'].toString()
            : 'O servidor não respondeu (código ${e.status}).',
      );
    } catch (e) {
      if (!mounted) return;

      setState(
        () => _erro = e is String
            ? e
            : 'Não foi possível concluir agora. Verifique a internet e tente de novo.',
      );
    } finally {
      if (!simular) AvisoSonoro.silenciarPor(const Duration(seconds: 25));

      if (mounted) setState(() => _trabalhando = false);
    }
  }

  // ===================================================
  // TELA
  // ===================================================

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.navbar,
        foregroundColor: AppCores.textoBranco,
        title: const Text('Localizar endereços das OS'),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 900),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _caixa(
                    'Preenche a localização das OS que estão sem coordenada, '
                    'para a rota ficar correta. Cada endereço é consultado '
                    'uma única vez (fica guardado) e existe um teto diário de '
                    'consultas. "Simular" não altera nenhuma OS. "Gravar" só '
                    'grava o que você permitir abaixo.',
                    AppCores.graficoAzul,
                  ),
                  const SizedBox(height: 10),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _aceitarRua,
                    onChanged: _trabalhando
                        ? null
                        : (v) => setState(() => _aceitarRua = v),
                    title: const Text(
                      'Gravar também endereços localizados só até a rua',
                      style: TextStyle(
                        color: AppCores.textoBranco,
                        fontSize: 13.5,
                      ),
                    ),
                    subtitle: const Text(
                      'Menos preciso (pode errar algumas centenas de metros), '
                      'mas serve para planejar a rota. Desligado: grava só '
                      'endereços exatos.',
                      style: TextStyle(
                        color: AppCores.textoSecundario,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      FilledButton.icon(
                        onPressed: _trabalhando
                            ? null
                            : () => _executar(simular: true),
                        icon: const Icon(Icons.search_rounded),
                        label: const Text('Simular (não grava)'),
                      ),
                      OutlinedButton.icon(
                        onPressed: _trabalhando
                            ? null
                            : () => _executar(simular: false),
                        icon: const Icon(Icons.save_rounded),
                        label: const Text('Gravar localizações'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (_trabalhando)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  if (_erro != null) _caixa(_erro!, AppCores.despesa),
                  if (_res != null && !_trabalhando) ..._resultado(_res!),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  List<Widget> _resultado(Map<String, dynamic> r) {
    final s = Map<String, dynamic>.from((r['resumo'] as Map?) ?? const {});
    final itens = [
      for (final i in (r['itens'] as List? ?? const []))
        Map<String, dynamic>.from(i as Map),
    ];
    final simulacao = r['simulacao'] == true;

    int n(String k) => (s[k] as num?)?.toInt() ?? 0;

    final parou = s['parou_por']?.toString();

    final revisar = itens.where((i) => i['precisao'] != 'exato').toList();
    final exatos = itens.where((i) => i['precisao'] == 'exato').toList();

    return [
      _caixa(
        simulacao
            ? 'Simulação: nenhuma OS foi alterada.'
            : n('os_atualizadas') == 0
                ? 'Nenhuma OS precisou ser atualizada nesta rodada.'
                : 'Endereço atualizado em ${n('os_atualizadas')} '
                    '${n('os_atualizadas') == 1 ? 'OS' : 'OS'} '
                    '(localização salva no sistema).',
        simulacao ? AppCores.alerta : AppCores.receita,
      ),
      const SizedBox(height: 12),
      if (parou != null) ...[
        _caixa(
          _textoParada(parou) +
              ((s['ultimo_erro']?.toString() ?? '').isEmpty
                  ? ''
                  : '\nMotivo: ${s['ultimo_erro']}'),
          AppCores.despesa,
        ),
        const SizedBox(height: 12),
      ],
      LayoutBuilder(
        builder: (context, c) {
          final colunas = c.maxWidth >= 700 ? 4 : 2;
          final largura = (c.maxWidth - (colunas - 1) * 10) / colunas;

          return Wrap(
            spacing: 10,
            runSpacing: 10,
            children: [
              _cartao(largura, 'OS sem localização', '${n('os_sem_coordenada')}'),
              _cartao(largura, 'Endereços distintos', '${n('enderecos_distintos')}'),
              _cartao(largura, 'Processados agora', '${n('processados')}'),
              _cartao(largura, 'Ainda restam', '${n('restantes')}'),
              _cartao(largura, 'Exatos', '${n('exatos')}'),
              _cartao(
                largura,
                'Para revisar',
                '${n('rua') + n('aproximados') + n('nao_encontrados') + n('falhas')}',
              ),
              _cartao(largura, 'Consultas ao serviço', '${n('consultas_google')}'),
              _cartao(largura, 'Vindos do cache', '${n('do_cache')}'),
            ],
          );
        },
      ),
      if (n('os_sem_endereco_utilizavel') > 0) ...[
        const SizedBox(height: 12),
        _caixa(
          '${n('os_sem_endereco_utilizavel')} OS não têm rua, cidade ou '
          'estado preenchidos. Corrija o endereço na própria OS.',
          AppCores.alerta,
        ),
      ],
      if (revisar.isNotEmpty) ...[
        const SizedBox(height: 18),
        _titulo('Para revisar (${revisar.length})'),
        const SizedBox(height: 4),
        const Text(
          'Precisão baixa ou não encontrado (o que não foi gravado). '
          'Confira o endereço na OS.',
          style: TextStyle(color: AppCores.textoSecundario, fontSize: 12.5),
        ),
        const SizedBox(height: 8),
        ...revisar.map(_linha),
      ],
      if (exatos.isNotEmpty) ...[
        const SizedBox(height: 18),
        _titulo('Exatos (${exatos.length})'),
        const SizedBox(height: 8),
        ...exatos.map(_linha),
      ],
    ];
  }

  String _textoParada(String codigo) {
    if (codigo == 'limite_diario') {
      return 'Parou: o teto diário de consultas foi atingido. '
          'Continue amanhã (nada se perde, o que já foi consultado fica guardado).';
    }

    if (codigo == 'sem_chave') {
      return 'Parou: a chave do serviço de localização não está configurada no servidor.';
    }

    if (codigo == 'ors_limite') {
      return 'Parou: o limite do serviço gratuito foi atingido (por minuto ou '
          'por dia). Aguarde um minuto e toque de novo; se persistir, continue amanhã.';
    }

    if (codigo == 'ors_chave') {
      return 'Parou: o serviço gratuito recusou a chave. Confira a ORS_API_KEY no Supabase.';
    }

    if (codigo.startsWith('google_')) {
      return 'Parou: o Google recusou a consulta ($codigo). '
          'Confira o faturamento e a chave no Google Cloud.';
    }

    if (codigo == 'tempo') {
      return 'Pausa por tempo: nem tudo coube nesta rodada. Toque em Simular '
          'de novo para continuar (o que já foi consultado fica guardado e não '
          'gasta cota de novo).';
    }

    if (codigo == 'falhas_seguidas') {
      return 'Parou: várias falhas seguidas ao consultar. Tente de novo em instantes.';
    }

    return 'Parou: $codigo';
  }

  Widget _linha(Map<String, dynamic> i) {
    final p = i['precisao']?.toString() ?? '';

    final (rotulo, cor) = switch (p) {
      'exato' => (
        i['gravado'] == true ? 'Exato • gravado' : 'Exato',
        AppCores.receita,
      ),
      'rua' => (
        i['gravado'] == true ? 'Só a rua • gravado' : 'Só a rua',
        AppCores.alerta,
      ),
      'aproximado' => ('Aproximado', AppCores.alerta),
      'nao_encontrado' => ('Não encontrado', AppCores.despesa),
      _ => ('Falhou', AppCores.despesa),
    };

    final qtd = (i['qtd_os'] as num?)?.toInt() ?? 0;

    final atualizadas = [
      for (final o in (i['os'] as List? ?? const []))
        if (o is Map) Map<String, dynamic>.from(o),
    ];

    // "OS 123 · Maria" para cada OS que teve o endereço atualizado.
    final textoAtualizadas = atualizadas.take(3).map((o) {
      final numero = (o['numero'] ?? '').toString();
      final cliente = (o['cliente'] ?? '').toString();
      final partes = [
        if (numero.isNotEmpty) 'OS $numero',
        if (cliente.isNotEmpty) cliente,
      ];
      return partes.join(' · ');
    }).where((t) => t.isNotEmpty).join('; ');

    final maisAtualizadas = atualizadas.length > 3
        ? ' e mais ${atualizadas.length - 3}'
        : '';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  i['endereco']?.toString() ?? '',
                  style: const TextStyle(
                    color: AppCores.textoBranco,
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  qtd == 1 ? '1 OS' : '$qtd OS',
                  style: const TextStyle(
                    color: AppCores.textoSecundario,
                    fontSize: 11.5,
                  ),
                ),
                if (i['gravado'] == true && textoAtualizadas.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Endereço atualizado: $textoAtualizadas$maisAtualizadas',
                      style: const TextStyle(
                        color: AppCores.receita,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
                if ((i['motivo']?.toString() ?? '').isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      'Motivo: ${i['motivo']}',
                      style: const TextStyle(
                        color: AppCores.despesa,
                        fontSize: 11.5,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: cor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              rotulo,
              style: TextStyle(
                color: cor,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _cartao(double largura, String titulo, String valor) {
    return Container(
      width: largura,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppCores.cardEscuro,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            titulo,
            style: const TextStyle(
              color: AppCores.textoSecundario,
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            valor,
            style: const TextStyle(
              color: AppCores.textoBranco,
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  Widget _titulo(String texto) {
    return Text(
      texto,
      style: const TextStyle(
        color: AppCores.textoBranco,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  Widget _caixa(String texto, Color cor) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: cor.withValues(alpha: 0.35)),
      ),
      child: Text(
        texto,
        style: const TextStyle(
          color: AppCores.textoBranco,
          fontSize: 12.5,
          height: 1.35,
        ),
      ),
    );
  }
}
