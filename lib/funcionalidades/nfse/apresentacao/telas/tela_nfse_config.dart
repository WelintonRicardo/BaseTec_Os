// lib/funcionalidades/nfse/apresentacao/telas/tela_nfse_config.dart
//
// Configuração fiscal da empresa para a NFS-e.
// Aqui NÃO se guardam chaves de emissor: elas ficam só nos secrets do Supabase.

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../compartilhado/tema_cores.dart';
import '../../aplicacao/nfse_controller.dart';
import '../../dados/nfse_modelos.dart';
import '../widgets/nfse_widgets.dart';

class TelaNfseConfig extends StatefulWidget {
  final NfseController controller;

  const TelaNfseConfig({super.key, required this.controller});

  @override
  State<TelaNfseConfig> createState() => _TelaNfseConfigState();
}

class _TelaNfseConfigState extends State<TelaNfseConfig> {
  final _razao = TextEditingController();
  final _fantasia = TextEditingController();
  final _cnpj = TextEditingController();
  final _im = TextEditingController();
  final _municipio = TextEditingController();
  final _uf = TextEditingController();
  final _ibge = TextEditingController();
  final _codigo = TextEditingController();
  final _codigoMunicipal = TextEditingController();
  final _cnae = TextEditingController();
  final _descricao = TextEditingController();
  final _aliquota = TextEditingController();
  final _serie = TextEditingController();
  final _emailCopia = TextEditingController();

  String _regime = 'simples_nacional';
  String _ambiente = 'homologacao';
  String _emissor = 'nenhum';
  bool _issRetido = false;

  bool _carregando = true;
  bool _salvando = false;
  String? _erro;

  @override
  void initState() {
    super.initState();
    _iniciar();
  }

  @override
  void dispose() {
    for (final c in [
      _razao,
      _fantasia,
      _cnpj,
      _im,
      _municipio,
      _uf,
      _ibge,
      _codigo,
      _codigoMunicipal,
      _cnae,
      _descricao,
      _aliquota,
      _serie,
      _emailCopia,
    ]) {
      c.dispose();
    }

    super.dispose();
  }

  Future<void> _iniciar() async {
    final cfg = widget.controller.configAtual;

    _razao.text = cfg.razaoSocial;
    _fantasia.text = cfg.nomeFantasia;
    _cnpj.text = NfseFmt.cpfCnpj(cfg.cnpj);
    _im.text = cfg.inscricaoMunicipal;
    _municipio.text = cfg.municipio;
    _uf.text = cfg.uf;
    _ibge.text = cfg.codigoMunicipioIbge;
    _codigo.text = cfg.codigoServico;
    _codigoMunicipal.text = cfg.codigoTributacaoMunicipal;
    _cnae.text = cfg.cnae;
    _descricao.text = cfg.descricaoPadrao;
    _aliquota.text = NfseFmt.numeroTexto(cfg.aliquotaIss);
    _serie.text = cfg.serie;
    _emailCopia.text = cfg.emailCopia;
    _regime = cfg.regimeTributario;
    _ambiente = cfg.ambiente;
    _emissor = cfg.emissor;
    _issRetido = cfg.issRetidoPadrao;

    // Primeira vez: aproveita o cadastro da empresa.
    if (widget.controller.config == null) {
      try {
        final e = await widget.controller.repositorio.dadosEmpresa();

        if (e != null) {
          String t(String k) {
            final v = (e[k] ?? '').toString().trim();

            return v == 'null' ? '' : v;
          }

          if (_razao.text.isEmpty) _razao.text = t('nome');
          if (_fantasia.text.isEmpty) _fantasia.text = t('nome');
          if (_cnpj.text.isEmpty) _cnpj.text = NfseFmt.cpfCnpj(t('documento'));
          if (_municipio.text.isEmpty) _municipio.text = t('cidade');
        }
      } catch (_) {
        // Sem o cadastro da empresa, o usuário preenche manualmente.
      }
    }

    if (mounted) setState(() => _carregando = false);
  }

  String? _validar() {
    if (_razao.text.trim().isEmpty) return 'Informe a razão social.';

    final cnpj = NfseFmt.digitos(_cnpj.text);

    if (cnpj.isNotEmpty && !NfseValidar.cnpj(cnpj)) {
      return 'O CNPJ informado não é válido.';
    }

    if (_uf.text.trim().isNotEmpty && _uf.text.trim().length != 2) {
      return 'A UF deve ter 2 letras (ex.: SP).';
    }

    final ibge = NfseFmt.digitos(_ibge.text);

    if (ibge.isNotEmpty && ibge.length != 7) {
      return 'O código IBGE do município tem 7 números.';
    }

    final aliq = NfseFmt.numero(_aliquota.text);

    if (aliq == null || aliq < 0 || aliq > 5) {
      return 'A alíquota do ISS deve ficar entre 0% e 5%.';
    }

    if (_emailCopia.text.trim().isNotEmpty &&
        !NfseValidar.email(_emailCopia.text)) {
      return 'O e-mail de cópia não parece válido.';
    }

    return null;
  }

  Future<void> _salvar() async {
    final erro = _validar();

    if (erro != null) {
      setState(() => _erro = erro);
      return;
    }

    setState(() {
      _salvando = true;
      _erro = null;
    });

    try {
      await widget.controller.salvarConfig(
        NfseConfig(
          razaoSocial: _razao.text.trim(),
          nomeFantasia: _fantasia.text.trim(),
          cnpj: NfseFmt.digitos(_cnpj.text),
          inscricaoMunicipal: _im.text.trim(),
          regimeTributario: _regime,
          municipio: _municipio.text.trim(),
          uf: _uf.text.trim().toUpperCase(),
          codigoMunicipioIbge: NfseFmt.digitos(_ibge.text),
          codigoServico: _codigo.text.trim(),
          codigoTributacaoMunicipal: _codigoMunicipal.text.trim(),
          cnae: _cnae.text.trim(),
          descricaoPadrao: _descricao.text.trim(),
          aliquotaIss: NfseFmt.numero(_aliquota.text) ?? 2,
          issRetidoPadrao: _issRetido,
          serie: _serie.text.trim().isEmpty ? '1' : _serie.text.trim(),
          ambiente: _ambiente,
          emissor: _emissor,
          emailCopia: _emailCopia.text.trim(),
        ),
      );

      if (!mounted) return;

      nfseAviso(context, 'Configuração fiscal salva.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() => _erro = widget.controller.mensagemDe(e));
      }
    } finally {
      if (mounted) setState(() => _salvando = false);
    }
  }

  // ----------------------------------------------------------

  Widget _linha(List<Widget> filhos, [List<int>? pesos]) {
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 560) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var i = 0; i < filhos.length; i++) ...[
                if (i > 0) const SizedBox(height: 14),
                filhos[i],
              ],
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (var i = 0; i < filhos.length; i++) ...[
              if (i > 0) const SizedBox(width: 16),
              Expanded(flex: pesos?[i] ?? 1, child: filhos[i]),
            ],
          ],
        );
      },
    );
  }

  Widget _secao(String titulo, IconData icone, List<Widget> filhos) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: NfseCartao(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            NfseTituloSecao(icone: icone, titulo: titulo),
            const SizedBox(height: 16),
            for (var i = 0; i < filhos.length; i++) ...[
              if (i > 0) const SizedBox(height: 14),
              filhos[i],
            ],
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppCores.fundoEscuro,
      appBar: AppBar(
        backgroundColor: AppCores.fundoEscuro,
        elevation: 0,
        title: const Text(
          'Configurar NFS-e',
          style: TextStyle(
            color: AppCores.textoBranco,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      body: _carregando
          ? const Center(child: CircularProgressIndicator())
          : SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 860),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      _secao('Dados da empresa (prestador)',
                          Icons.business_rounded, [
                        _linha([
                          NfseCampo(
                            rotulo: 'Razão social',
                            obrigatorio: true,
                            controller: _razao,
                            capitalizacao: TextCapitalization.words,
                          ),
                          NfseCampo(
                            rotulo: 'Nome fantasia',
                            controller: _fantasia,
                            capitalizacao: TextCapitalization.words,
                          ),
                        ]),
                        _linha([
                          NfseCampo(
                            rotulo: 'CNPJ',
                            obrigatorio: true,
                            controller: _cnpj,
                            dica: '00.000.000/0000-00',
                            teclado: TextInputType.number,
                            formatadores: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9./-]')),
                              LengthLimitingTextInputFormatter(18),
                            ],
                          ),
                          NfseCampo(
                            rotulo: 'Inscrição municipal',
                            obrigatorio: true,
                            controller: _im,
                            teclado: TextInputType.number,
                          ),
                          NfseSeletor<String>(
                            rotulo: 'Regime tributário',
                            valor: _regime,
                            itens: const [
                              DropdownMenuItem(
                                  value: 'mei', child: Text('MEI')),
                              DropdownMenuItem(
                                  value: 'simples_nacional',
                                  child: Text('Simples Nacional')),
                              DropdownMenuItem(
                                  value: 'lucro_presumido',
                                  child: Text('Lucro presumido')),
                              DropdownMenuItem(
                                  value: 'lucro_real',
                                  child: Text('Lucro real')),
                            ],
                            aoMudar: (v) =>
                                setState(() => _regime = v ?? _regime),
                          ),
                        ]),
                        _linha([
                          NfseCampo(
                            rotulo: 'Município',
                            obrigatorio: true,
                            controller: _municipio,
                            capitalizacao: TextCapitalization.words,
                          ),
                          NfseCampo(
                            rotulo: 'UF',
                            obrigatorio: true,
                            controller: _uf,
                            capitalizacao: TextCapitalization.characters,
                            formatadores: [LengthLimitingTextInputFormatter(2)],
                          ),
                          NfseCampo(
                            rotulo: 'Código IBGE do município',
                            controller: _ibge,
                            dica: '7 números',
                            teclado: TextInputType.number,
                            formatadores: [
                              FilteringTextInputFormatter.digitsOnly,
                              LengthLimitingTextInputFormatter(7),
                            ],
                          ),
                        ], const [3, 1, 2]),
                      ]),
                      _secao('Serviço e imposto', Icons.receipt_long_rounded, [
                        _linha([
                          NfseCampo(
                            rotulo: 'Código do serviço (LC 116)',
                            obrigatorio: true,
                            controller: _codigo,
                            dica: '14.01',
                          ),
                          NfseCampo(
                            rotulo: 'Cód. tributação municipal',
                            controller: _codigoMunicipal,
                          ),
                          NfseCampo(
                            rotulo: 'CNAE',
                            controller: _cnae,
                            teclado: TextInputType.number,
                          ),
                        ]),
                        NfseCampo(
                          rotulo: 'Descrição padrão do serviço',
                          controller: _descricao,
                          linhas: 3,
                          dica:
                              'Texto que já vem preenchido em cada nova nota.',
                          capitalizacao: TextCapitalization.sentences,
                        ),
                        _linha([
                          NfseCampo(
                            rotulo: 'Alíquota do ISS (%)',
                            controller: _aliquota,
                            dica: '2,00',
                            teclado: const TextInputType.numberWithOptions(
                                decimal: true),
                            formatadores: [
                              FilteringTextInputFormatter.allow(
                                  RegExp(r'[0-9.,]')),
                              LengthLimitingTextInputFormatter(6),
                            ],
                          ),
                          Padding(
                            padding: const EdgeInsets.only(top: 22),
                            child: SwitchListTile(
                              value: _issRetido,
                              onChanged: (v) => setState(() => _issRetido = v),
                              activeThumbColor: kNfseVerde,
                              tileColor: AppCores.superficie,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                                side: const BorderSide(
                                    color: AppCores.bordaEscura),
                              ),
                              title: const Text(
                                'ISS retido por padrão',
                                style: TextStyle(
                                  color: AppCores.textoBranco,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ], const [2, 3]),
                      ]),
                      _secao('Emissão', Icons.send_rounded, [
                        _linha([
                          NfseCampo(
                            rotulo: 'Série',
                            controller: _serie,
                          ),
                          NfseSeletor<String>(
                            rotulo: 'Ambiente',
                            valor: _ambiente,
                            itens: const [
                              DropdownMenuItem(
                                  value: 'homologacao',
                                  child: Text('Homologação (teste)')),
                              DropdownMenuItem(
                                  value: 'producao',
                                  child: Text('Produção')),
                            ],
                            aoMudar: (v) =>
                                setState(() => _ambiente = v ?? _ambiente),
                          ),
                          NfseSeletor<String>(
                            rotulo: 'Emissor',
                            valor: _emissor,
                            itens: const [
                              DropdownMenuItem(
                                  value: 'nenhum',
                                  child: Text('Nenhum (manual)')),
                              DropdownMenuItem(
                                  value: 'focusnfe', child: Text('Focus NFe')),
                              DropdownMenuItem(
                                  value: 'enotas', child: Text('eNotas')),
                              DropdownMenuItem(
                                  value: 'plugnotas',
                                  child: Text('PlugNotas')),
                              DropdownMenuItem(
                                  value: 'outro', child: Text('Outro')),
                            ],
                            aoMudar: (v) =>
                                setState(() => _emissor = v ?? _emissor),
                          ),
                        ]),
                        NfseCampo(
                          rotulo: 'E-mail para cópia das notas',
                          controller: _emailCopia,
                          icone: Icons.mail_outline_rounded,
                          teclado: TextInputType.emailAddress,
                        ),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppCores.alerta.withValues(alpha: 0.1),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppCores.alerta.withValues(alpha: 0.4),
                            ),
                          ),
                          child: const Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(Icons.lock_outline_rounded,
                                  color: AppCores.alerta, size: 18),
                              SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Chaves e certificado do emissor NÃO são '
                                  'digitados aqui. Quando o emissor for '
                                  'conectado, elas ficam somente nos secrets '
                                  'do Supabase, nunca nesta tela nem no chat.',
                                  style: TextStyle(
                                    color: AppCores.textoPrincipal,
                                    fontSize: 12.5,
                                    height: 1.35,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ]),
                      if (_erro != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _erro!,
                            style: const TextStyle(
                              color: AppCores.despesa,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      Align(
                        alignment: Alignment.centerRight,
                        child: NfseBotao(
                          texto: 'Salvar configuração',
                          icone: Icons.check_rounded,
                          carregando: _salvando,
                          aoPressionar: _salvar,
                        ),
                      ),
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}
