
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'enums/pdf_template_type.dart';
import 'gerador_pdf_cliente_ausente.dart';
import 'repositorios/pdf_empresa_repository.dart';
import 'widgets/pdf_footer.dart';
import 'widgets/pdf_header.dart';
import 'widgets/pdf_signature.dart';
import '../storage/evidencias_storage_service.dart';
import '../assinatura_util.dart';

class GeradorPdfOs {
  /// Texto da garantia para o laudo. Vazio quando a empresa escolheu mostrar
  /// só nos orçamentos ou em nenhum lugar (Configurações > Informações
  /// comerciais).
  static Future<String> _garantiaDaEmpresa() async {
    try {
      final client = Supabase.instance.client;
      final user = client.auth.currentUser;
      if (user == null) return '';

      final perfil = await client
          .from('perfis')
          .select('empresa_id')
          .eq('id', user.id)
          .maybeSingle();
      final empresaId = perfil?['empresa_id'];
      if (empresaId == null) return '';

      final c = await client
          .from('empresa_config_comercial')
          .select()
          .eq('empresa_id', empresaId)
          .maybeSingle();
      if (c == null) return '';

      final exibir = (c['garantia_exibir'] ?? 'todos').toString();
      if (exibir != 'todos') return '';

      final dias = int.tryParse('${c['garantia_dias'] ?? 0}') ?? 0;
      final termos = (c['termos_garantia'] ?? '').toString().trim();

      return [
        if (dias > 0) '$dias dias sobre o serviço realizado.',
        if (termos.isNotEmpty) termos,
      ].join('\n\n');
    } catch (_) {
      return '';
    }
  }

  static Future<Uint8List> gerar({
    required Map<String, dynamic> os,
    required Map<String, dynamic> tecnico,
  }) async {
    // Visita sem atendimento (cliente ausente / residência não localizada)
    // tem relatório próprio, no mesmo padrão visual.
    final visita = await GeradorPdfClienteAusente.tentar(
      os: os,
      tecnico: tecnico,
    );
    if (visita != null) return visita;

    // FONTES
    final regularFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Regular.ttf'),
    );

    final boldFont = pw.Font.ttf(
      await rootBundle.load('assets/fonts/Roboto-Bold.ttf'),
    );

    final pdf = pw.Document(
      theme: pw.ThemeData.withFont(
        base: regularFont,
        bold: boldFont,
      ),
    );

    // CONFIGURAÇÃO DA EMPRESA
    final empresaConfig =
        await PdfEmpresaRepository().buscarConfiguracoes();

    final templateString =
        empresaConfig?['pdf_template']?.toString() ?? 'clean';

    final template = templateString == 'dark'
        ? PdfTemplateType.dark
        : PdfTemplateType.clean;

    // LOGO
    pw.MemoryImage? logoImage;

    try {
      final logoUrl = empresaConfig?['logo_url']?.toString();

      if (logoUrl != null && logoUrl.trim().isNotEmpty) {
        final response = await http.get(Uri.parse(logoUrl));

        if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
          logoImage = pw.MemoryImage(response.bodyBytes);
        }
      }
    } catch (_) {}

    // EXECUÇÃO
    Map<String, dynamic>? execucao;

    final execucoes = os['execucoes_os'];

    if (execucoes is List && execucoes.isNotEmpty) {
      for (final item in execucoes) {
        if (item is Map &&
            item['status_execucao']?.toString().toLowerCase() ==
                'finalizado') {
          execucao = Map<String, dynamic>.from(item);
          break;
        }
      }

      execucao ??= Map<String, dynamic>.from(execucoes.first);
    }

    // FUNÇÕES AUXILIARES
    String texto(dynamic valor) {
      if (valor == null) return '';
      return valor.toString().trim();
    }

    Map<String, dynamic> converterMapa(dynamic valor) {
      try {
        if (valor is Map) {
          return Map<String, dynamic>.from(valor);
        }

        if (valor is String && valor.trim().isNotEmpty) {
          final decoded = jsonDecode(valor);

          if (decoded is Map) {
            return Map<String, dynamic>.from(decoded);
          }
        }
      } catch (_) {}

      return {};
    }

    Future<Uint8List?> baixarImagem(String url) async {
      try {
        if (url.trim().isEmpty) return null;

        final urlAutorizada = await EvidenciasStorageService.urlAssinada(url);
        if (urlAutorizada == null) return null;
        final response = await http.get(Uri.parse(urlAutorizada));

        if (response.statusCode == 200 &&
            response.bodyBytes.isNotEmpty) {
          return response.bodyBytes;
        }
      } catch (_) {}

      return null;
    }

    // DADOS GERAIS
    final empresa = texto(empresaConfig?['nome']).isNotEmpty
        ? texto(empresaConfig?['nome'])
        : 'Empresa';

    final numeroOs = texto(os['numero_os']).isNotEmpty
        ? texto(os['numero_os'])
        : '---';

    final status = texto(execucao?['status_final']).isNotEmpty
        ? texto(execucao?['status_final'])
        : texto(os['status']);

    final cliente = texto(os['nome_segurado']).isNotEmpty
        ? texto(os['nome_segurado'])
        : texto(os['cliente']);

    final telefone = texto(os['telefone']);
    final cidade = texto(os['cidade']);
    final rua = texto(os['rua']);
    final numero = texto(os['numero']);

    final endereco = [
      if (rua.isNotEmpty) rua,
      if (numero.isNotEmpty) numero,
      if (cidade.isNotEmpty) cidade,
    ].join(', ');

    // TÉCNICO
    final tecnicoExecucao = execucao?['tecnico'];

    final dadosTecnicoExecucao = tecnicoExecucao is Map
        ? Map<String, dynamic>.from(tecnicoExecucao)
        : <String, dynamic>{};

    final nomeTecnicoExecucao =
        texto(dadosTecnicoExecucao['nome']);

    final tecnicoNome = nomeTecnicoExecucao.isNotEmpty
        ? nomeTecnicoExecucao
        : texto(tecnico['nome']).isNotEmpty
            ? texto(tecnico['nome'])
            : 'Técnico';

    // DATA DO ATENDIMENTO
    final dataRelatorio =
        DateTime.tryParse(texto(execucao?['fim_execucao']))?.toLocal() ??
        DateTime.tryParse(texto(execucao?['inicio_execucao']))?.toLocal() ??
        DateTime.now();

    final dataGeracao = DateTime.now();

    // DADOS DA EXECUÇÃO
    final solicitacao = texto(execucao?['solicitacao_cliente']);
    final defeito = texto(execucao?['defeito_constatado']);
    final solucao = texto(execucao?['solucao_aplicada']);
    final observacoes = texto(execucao?['observacao_final']);

    // DADOS TÉCNICOS
    final dadosTecnicos = converterMapa(execucao?['dados_tecnicos']);

    final equipamento = texto(dadosTecnicos['equipamento']);
    final marca = texto(dadosTecnicos['marca']);
    final marcaOutro = texto(dadosTecnicos['marca_outro']);
    final modelo = texto(dadosTecnicos['modelo']);
    final numeroSerie = texto(dadosTecnicos['numero_serie']);

    final marcaFinal = marca.toLowerCase() == 'outro' &&
            marcaOutro.isNotEmpty
        ? marcaOutro
        : marca;

    final defeitoReclamado =
        texto(dadosTecnicos['defeito_reclamado']);

    final outroDefeito = texto(dadosTecnicos['outro_defeito']);

    final reparoPossivel = dadosTecnicos['reparo_possivel'];

    final pecasNecessarias =
        texto(dadosTecnicos['pecas_necessarias']);

    // HISTÓRICO DO DIAGNÓSTICO
    final List<Map<String, dynamic>> historico = [];

    final historicoRaw = dadosTecnicos['historico_diagnostico'];

    if (historicoRaw is List) {
      for (final item in historicoRaw) {
        if (item is Map) {
          historico.add(Map<String, dynamic>.from(item));
        }
      }
    }

    // FOTOS
    final fotoInicioBytes =
        await baixarImagem(texto(execucao?['foto_inicio']));

    final fotoFimBytes =
        await baixarImagem(texto(execucao?['foto_fim']));

    // ASSINATURAS
    final assinaturaClienteBytes = await baixarImagem(
      texto(execucao?['assinatura_cliente_url']),
    );

    final assinaturaTecnicoBytes = await baixarImagem(
      texto(execucao?['assinatura_tecnico_url']),
    );

    final assinaturaCliente = assinaturaClienteBytes != null
        ? pw.MemoryImage(await assinaturaPreta(assinaturaClienteBytes))
        : null;

    final assinaturaTecnico = assinaturaTecnicoBytes != null
        ? pw.MemoryImage(await assinaturaPreta(assinaturaTecnicoBytes))
        : null;

    // CORES
    final corTexto = template == PdfTemplateType.dark
        ? PdfColors.white
        : PdfColors.grey900;

    final corSecundaria = template == PdfTemplateType.dark
        ? PdfColors.grey300
        : PdfColors.grey700;

    final corBorda = template == PdfTemplateType.dark
        ? PdfColors.grey700
        : PdfColors.grey300;

    final corFundo = template == PdfTemplateType.dark
        ? PdfColors.grey900
        : PdfColors.grey100;

    // SEÇÃO COMPACTA
    pw.Widget secao(String titulo, List<pw.Widget> conteudo) {
      return pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(bottom: 7),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          color: corFundo,
          borderRadius: pw.BorderRadius.circular(6),
          border: pw.Border.all(
            color: corBorda,
            width: 0.5,
          ),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text(
              titulo.toUpperCase(),
              style: pw.TextStyle(
                fontSize: 8,
                fontWeight: pw.FontWeight.bold,
                color: corTexto,
              ),
            ),
            pw.SizedBox(height: 4),
            ...conteudo,
          ],
        ),
      );
    }

    // TÍTULO DE SEÇÃO SEM CAIXA
    pw.Widget tituloSecao(String titulo) {
      return pw.Container(
        width: double.infinity,
        margin: const pw.EdgeInsets.only(
          top: 3,
          bottom: 5,
        ),
        padding: const pw.EdgeInsets.only(bottom: 4),
        decoration: pw.BoxDecoration(
          border: pw.Border(
            bottom: pw.BorderSide(
              color: corBorda,
              width: 0.8,
            ),
          ),
        ),
        child: pw.Text(
          titulo.toUpperCase(),
          style: pw.TextStyle(
            fontSize: 9,
            fontWeight: pw.FontWeight.bold,
            color: corTexto,
          ),
        ),
      );
    }

    // CAMPO
    pw.Widget campo(String titulo, String valor) {
      if (valor.trim().isEmpty) {
        return pw.SizedBox();
      }

      return pw.Padding(
        padding: const pw.EdgeInsets.only(bottom: 3),
        child: pw.RichText(
          text: pw.TextSpan(
            children: [
              if (titulo.isNotEmpty)
                pw.TextSpan(
                  text: '$titulo: ',
                  style: pw.TextStyle(
                    fontSize: 8.5,
                    fontWeight: pw.FontWeight.bold,
                    color: corTexto,
                  ),
                ),
              pw.TextSpan(
                text: valor,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  color: corSecundaria,
                ),
              ),
            ],
          ),
        ),
      );
    }

    // TEXTO SIMPLES
    pw.Widget textoLivre(String valor) {
      return pw.Text(
        valor,
        style: pw.TextStyle(
          fontSize: 8.5,
          color: corSecundaria,
        ),
      );
    }

    // CONTEÚDO DO PDF
    final List<pw.Widget> conteudo = [];

    // DADOS DO CLIENTE
    final dadosCliente = <pw.Widget>[
      campo('Cliente', cliente),
      campo('Telefone', telefone),
      campo('Endereço', endereco),
    ];

    if (cliente.isNotEmpty ||
        telefone.isNotEmpty ||
        endereco.isNotEmpty) {
      conteudo.add(
        secao('Dados do cliente', dadosCliente),
      );
    }

    // EQUIPAMENTO
    final dadosEquipamento = <pw.Widget>[
      campo('Equipamento', equipamento),
      campo('Marca', marcaFinal),
      campo('Modelo', modelo),
      campo('Número de série', numeroSerie),
    ];

    if (equipamento.isNotEmpty ||
        marcaFinal.isNotEmpty ||
        modelo.isNotEmpty ||
        numeroSerie.isNotEmpty) {
      conteudo.add(
        secao('Identificação do equipamento', dadosEquipamento),
      );
    }

    // SOLICITAÇÃO
    if (solicitacao.isNotEmpty) {
      conteudo.add(
        secao('Solicitação do cliente', [
          textoLivre(solicitacao),
        ]),
      );
    }

    // DEFEITO
    final defeitoFinal = [
      if (defeito.isNotEmpty) defeito,
      if (defeitoReclamado.isNotEmpty &&
          defeitoReclamado != defeito)
        'Relato no diagnóstico: $defeitoReclamado',
      if (outroDefeito.isNotEmpty)
        'Outro defeito: $outroDefeito',
    ].join('\n');

    if (defeitoFinal.isNotEmpty) {
      conteudo.add(
        secao('Defeito constatado', [
          textoLivre(defeitoFinal),
        ]),
      );
    }

    // DIAGNÓSTICO INTELIGENTE
    if (historico.isNotEmpty) {
      conteudo.add(tituloSecao('Diagnóstico técnico'));

      var numeroPergunta = 0;

      for (final item in historico) {
        final pergunta = texto(item['pergunta']);
        final resposta = texto(item['resposta']);

        if (pergunta.isEmpty && resposta.isEmpty) {
          continue;
        }

        numeroPergunta++;

        // Cada pergunta fica em seu próprio bloco.
        // Assim o histórico pode continuar na próxima página.
        conteudo.add(
          pw.Container(
            width: double.infinity,
            margin: const pw.EdgeInsets.only(bottom: 5),
            padding: const pw.EdgeInsets.only(
              left: 7,
              bottom: 5,
            ),
            decoration: pw.BoxDecoration(
              border: pw.Border(
                left: pw.BorderSide(
                  color: corBorda,
                  width: 2,
                ),
                bottom: pw.BorderSide(
                  color: corBorda,
                  width: 0.4,
                ),
              ),
            ),
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: [
                if (pergunta.isNotEmpty)
                  pw.Text(
                    '$numeroPergunta. $pergunta',
                    style: pw.TextStyle(
                      fontSize: 8.5,
                      fontWeight: pw.FontWeight.bold,
                      color: corTexto,
                    ),
                  ),
                if (resposta.isNotEmpty)
                  pw.Padding(
                    padding: const pw.EdgeInsets.only(
                      left: 7,
                      top: 2,
                    ),
                    child: pw.Text(
                      'Resposta: $resposta',
                      style: pw.TextStyle(
                        fontSize: 8.5,
                        color: corSecundaria,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        );
      }
    }

    // SOLUÇÃO
    if (solucao.isNotEmpty) {
      conteudo.add(
        secao('Solução aplicada', [
          textoLivre(solucao),
        ]),
      );
    }

    // REPARO E PEÇAS
    final dadosReparo = <pw.Widget>[];

    if (reparoPossivel != null) {
      final valor = reparoPossivel is bool
          ? (reparoPossivel ? 'Sim' : 'Não')
          : texto(reparoPossivel);

      if (valor.isNotEmpty) {
        dadosReparo.add(
          campo('Reparo possível', valor),
        );
      }
    }

    if (pecasNecessarias.isNotEmpty) {
      dadosReparo.add(
        campo('Peças necessárias', pecasNecessarias),
      );
    }

    if (dadosReparo.isNotEmpty) {
      conteudo.add(
        secao('Conclusão do atendimento', dadosReparo),
      );
    }

    // OBSERVAÇÕES
    if (observacoes.isNotEmpty) {
      conteudo.add(
        secao('Observações finais', [
          textoLivre(observacoes),
        ]),
      );
    }

    // GARANTIA (só aparece se a empresa escolheu mostrar em todas as OS)
    final garantia = await _garantiaDaEmpresa();

    if (garantia.isNotEmpty) {
      conteudo.add(
        secao('Garantia', [
          textoLivre(garantia),
        ]),
      );
    }

    // FOTOS
    final List<pw.Widget> fotos = [];

    if (fotoInicioBytes != null) {
      fotos.add(
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Foto inicial',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: corTexto,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Container(
                height: 95,
                child: pw.Image(
                  pw.MemoryImage(fotoInicioBytes),
                  fit: pw.BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (fotoFimBytes != null) {
      fotos.add(
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                'Foto final',
                style: pw.TextStyle(
                  fontSize: 8,
                  fontWeight: pw.FontWeight.bold,
                  color: corTexto,
                ),
              ),
              pw.SizedBox(height: 3),
              pw.Container(
                height: 95,
                child: pw.Image(
                  pw.MemoryImage(fotoFimBytes),
                  fit: pw.BoxFit.contain,
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (fotos.isNotEmpty) {
      conteudo.add(
        secao('Registro fotográfico', [
          pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: fotos,
          ),
        ]),
      );
    }

    // ASSINATURAS
    final List<pw.Widget> assinaturas = [];

    if (assinaturaTecnico != null) {
      assinaturas.add(
        pw.Expanded(
          child: PdfSignatureWidget.build(
            template: template,
            titulo: 'Técnico',
            nome: tecnicoNome,
            assinatura: assinaturaTecnico,
          ),
        ),
      );
    }

    if (assinaturaCliente != null) {
      assinaturas.add(
        pw.Expanded(
          child: PdfSignatureWidget.build(
            template: template,
            titulo: 'Cliente',
            nome: texto(execucao?['assinante_cliente_nome']).isNotEmpty
                ? texto(execucao?['assinante_cliente_nome'])
                : cliente,
            assinatura: assinaturaCliente,
          ),
        ),
      );
    }

    if (assinaturas.isNotEmpty) {
      conteudo.add(
        pw.Container(
          margin: const pw.EdgeInsets.only(top: 4),
          child: pw.Row(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: assinaturas,
          ),
        ),
      );
    }

    // GERAÇÃO DO PDF
    pdf.addPage(
      pw.MultiPage(
        pageTheme: pw.PageTheme(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.fromLTRB(
            25,
            18,
            25,
            24,
          ),
        ),
        footer: (context) {
          return PdfFooter.build(
            template: template,
            page: context.pageNumber,
            totalPages: context.pagesCount,
            generatedAt: dataGeracao,
          );
        },
        build: (context) {
          return [
            PdfHeader.build(
              template: template,
              empresa: empresa,
              numeroOs: numeroOs,
              status: status,
              tecnico: tecnicoNome,
              data: dataRelatorio,
              logo: logoImage,
            ),
            pw.SizedBox(height: 8),
            ...conteudo,
          ];
        },
      ),
    );

    return pdf.save();
  }
}
