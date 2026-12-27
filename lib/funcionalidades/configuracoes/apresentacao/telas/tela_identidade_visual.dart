import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:basetec_os/compartilhado/tema_cores.dart';

/// Identidade visual da empresa: logotipo, cores e modelo dos PDFs.
/// Usa as mesmas colunas já lidas pelo sistema de PDF
/// (empresas.logo_url, pdf_template, pdf_cor_primaria, pdf_cor_secundaria),
/// então todos os documentos passam a seguir esta configuração.
class TelaIdentidadeVisual extends StatefulWidget {
  const TelaIdentidadeVisual({super.key});

  @override
  State<TelaIdentidadeVisual> createState() => _TelaIdentidadeVisualState();
}

class _TelaIdentidadeVisualState extends State<TelaIdentidadeVisual> {
  final SupabaseClient _client = Supabase.instance.client;

  static const _paleta = <String>[
    '#3B82F6', '#2563EB', '#1D4ED8', '#0EA5E9', '#06B6D4', '#14B8A6',
    '#10B981', '#22C55E', '#84CC16', '#EAB308', '#F59E0B', '#F97316',
    '#EF4444', '#DC2626', '#EC4899', '#A855F7', '#8B5CF6', '#6366F1',
    '#0F172A', '#334155', '#64748B', '#94A3B8',
  ];

  bool _carregando = true;
  bool _salvando = false;
  bool _alterado = false;
  String? _erro;

  String? _empresaId;
  String _nomeEmpresa = '';
  String? _logoUrl;
  Uint8List? _logoNova; // logo escolhida e ainda não enviada
  String _logoNovaExt = 'png';
  bool _removerLogo = false;

  String _template = 'clean';
  String _corPrimaria = '#3B82F6';
  String _corSecundaria = '#0F172A';

  final _hexPrimaria = TextEditingController();
  final _hexSecundaria = TextEditingController();

  @override
  void initState() {
    super.initState();
    _carregar();
  }

  @override
  void dispose() {
    _hexPrimaria.dispose();
    _hexSecundaria.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------- dados

  Future<void> _carregar() async {
    try {
      final user = _client.auth.currentUser;
      if (user == null) throw 'Sessão expirada. Entre novamente.';

      final perfil = await _client
          .from('perfis')
          .select('empresa_id')
          .eq('id', user.id)
          .maybeSingle();
      final id = perfil?['empresa_id']?.toString();
      if (id == null) throw 'Empresa não encontrada para este usuário.';

      final e = await _client
          .from('empresas')
          .select(
              'nome, nome_fantasia, logo_url, pdf_template, pdf_cor_primaria, pdf_cor_secundaria')
          .eq('id', id)
          .maybeSingle();

      if (!mounted) return;
      setState(() {
        _empresaId = id;
        final fantasia = (e?['nome_fantasia'] ?? '').toString().trim();
        _nomeEmpresa =
            fantasia.isNotEmpty ? fantasia : (e?['nome'] ?? '').toString();
        _logoUrl = (e?['logo_url'] as String?)?.trim().isEmpty ?? true
            ? null
            : e!['logo_url'] as String;
        final t = (e?['pdf_template'] ?? 'clean').toString();
        _template = t == 'dark' ? 'dark' : 'clean';
        _corPrimaria = _normalizarHex(e?['pdf_cor_primaria']) ?? '#3B82F6';
        _corSecundaria = _normalizarHex(e?['pdf_cor_secundaria']) ?? '#0F172A';
        _hexPrimaria.text = _corPrimaria;
        _hexSecundaria.text = _corSecundaria;
        _carregando = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _erro = e.toString();
        _carregando = false;
      });
    }
  }

  String? _normalizarHex(dynamic v) {
    if (v == null) return null;
    var h = v.toString().trim().toUpperCase().replaceAll('#', '');
    if (h.length == 8) h = h.substring(2); // ARGB -> RGB
    if (!RegExp(r'^[0-9A-F]{6}$').hasMatch(h)) return null;
    return '#$h';
  }

  Color _cor(String hex) {
    final h = hex.replaceAll('#', '');
    return Color(int.parse('FF$h', radix: 16));
  }

  Future<void> _escolherLogo() async {
    try {
      final img = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1200,
        maxHeight: 1200,
        imageQuality: 90,
      );
      if (img == null) return;
      final bytes = await img.readAsBytes();
      if (bytes.lengthInBytes > 3 * 1024 * 1024) {
        _aviso('A imagem é muito grande. Use um arquivo de até 3 MB.');
        return;
      }
      final nome = img.name.toLowerCase();
      final ext = nome.endsWith('.jpg') || nome.endsWith('.jpeg')
          ? 'jpg'
          : nome.endsWith('.webp')
              ? 'webp'
              : 'png';
      setState(() {
        _logoNova = bytes;
        _logoNovaExt = ext;
        _removerLogo = false;
        _alterado = true;
      });
    } catch (e) {
      _aviso('Não foi possível abrir a imagem: $e');
    }
  }

  void _removerLogoAtual() {
    setState(() {
      _logoNova = null;
      _removerLogo = true;
      _alterado = true;
    });
  }

  void _definirCor({required bool primaria, required String hex}) {
    setState(() {
      if (primaria) {
        _corPrimaria = hex;
        _hexPrimaria.text = hex;
      } else {
        _corSecundaria = hex;
        _hexSecundaria.text = hex;
      }
      _alterado = true;
    });
  }

  void _digitouHex(bool primaria, String texto) {
    final h = _normalizarHex(texto);
    if (h == null) return;
    setState(() {
      if (primaria) {
        _corPrimaria = h;
      } else {
        _corSecundaria = h;
      }
      _alterado = true;
    });
  }

  Future<void> _salvar() async {
    if (_empresaId == null || _salvando) return;
    setState(() => _salvando = true);
    try {
      String? logoFinal = _logoUrl;

      if (_logoNova != null) {
        final nome =
            'logo_${_empresaId}_${DateTime.now().millisecondsSinceEpoch}.$_logoNovaExt';
        await _client.storage.from('logos').uploadBinary(
              nome,
              _logoNova!,
              fileOptions: FileOptions(
                upsert: true,
                contentType: _logoNovaExt == 'jpg'
                    ? 'image/jpeg'
                    : 'image/$_logoNovaExt',
              ),
            );
        logoFinal = _client.storage.from('logos').getPublicUrl(nome);
      } else if (_removerLogo) {
        logoFinal = null;
      }

      await _client.from('empresas').update({
        'logo_url': logoFinal,
        'pdf_template': _template,
        'pdf_cor_primaria': _corPrimaria,
        'pdf_cor_secundaria': _corSecundaria,
      }).eq('id', _empresaId!);

      if (!mounted) return;
      setState(() {
        _logoUrl = logoFinal;
        _logoNova = null;
        _removerLogo = false;
        _alterado = false;
        _salvando = false;
      });
      _aviso('Identidade visual salva. Os novos PDFs já usam esta configuração.',
          ok: true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _salvando = false);
      _aviso('Erro ao salvar: $e');
    }
  }

  void _aviso(String msg, {bool ok = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(msg),
      backgroundColor: ok ? AppCores.concluido : Colors.redAccent,
    ));
  }

  Future<bool> _confirmarSaida() async {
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

  // ------------------------------------------------------------------- UI

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_alterado,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        final sair = await _confirmarSaida();
        if (sair && context.mounted) Navigator.of(context).pop();
      },
      child: Scaffold(
        backgroundColor: AppCores.fundoEscuro,
        appBar: AppBar(
          backgroundColor: AppCores.navbar,
          foregroundColor: AppCores.textoPrincipal,
          elevation: 0,
          title: const Text('Identidade visual'),
        ),
        body: _carregando
            ? const Center(child: CircularProgressIndicator())
            : _erro != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_erro!,
                          textAlign: TextAlign.center,
                          style:
                              const TextStyle(color: AppCores.textoSecundario)),
                    ),
                  )
                : _corpo(),
        bottomNavigationBar: (_carregando || _erro != null) ? null : _barra(),
      ),
    );
  }

  Widget _corpo() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 900),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _previa(),
              const SizedBox(height: 16),
              _secao('Logotipo', Icons.image_outlined, _blocoLogo()),
              _secao('Cores da marca', Icons.palette_outlined, _blocoCores()),
              _secao('Modelo dos documentos', Icons.description_outlined,
                  _blocoTemplate()),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }

  Widget _secao(String titulo, IconData icone, Widget filho) {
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
            Text(titulo,
                style: const TextStyle(
                    color: AppCores.textoPrincipal,
                    fontSize: 16,
                    fontWeight: FontWeight.w700)),
          ]),
          const SizedBox(height: 14),
          filho,
        ],
      ),
    );
  }

  // Prévia do cabeçalho de um documento.
  Widget _previa() {
    final escuro = _template == 'dark';
    final fundo = escuro ? const Color(0xFF0F172A) : Colors.white;
    final texto = escuro ? Colors.white : const Color(0xFF0F172A);
    final sub = escuro ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final prim = _cor(_corPrimaria);
    final sec = _cor(_corSecundaria);

    return Container(
      decoration: BoxDecoration(
        color: fundo,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppCores.bordaEscura),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(height: 6, color: prim),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                _logoWidget(64, fundoClaro: !escuro),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _nomeEmpresa.isEmpty ? 'Sua empresa' : _nomeEmpresa,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                            color: texto,
                            fontSize: 17,
                            fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text('Ordem de Serviço nº 0001',
                          style: TextStyle(color: sub, fontSize: 12)),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                      color: prim, borderRadius: BorderRadius.circular(20)),
                  child: const Text('CONCLUÍDA',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w800)),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                Container(
                    width: 4,
                    height: 34,
                    decoration: BoxDecoration(
                        color: sec, borderRadius: BorderRadius.circular(2))),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Prévia de como o cabeçalho dos seus documentos ficará.',
                    style: TextStyle(color: sub, fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _logoWidget(double tam, {bool fundoClaro = true}) {
    Widget img;
    if (_logoNova != null) {
      img = Image.memory(_logoNova!, fit: BoxFit.contain);
    } else if (_logoUrl != null && !_removerLogo) {
      img = Image.network(_logoUrl!,
          fit: BoxFit.contain,
          errorBuilder: (_, _, _) => _logoVazia());
    } else {
      img = _logoVazia();
    }
    return Container(
      width: tam,
      height: tam,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: fundoClaro ? const Color(0xFFF1F5F9) : Colors.white,
        borderRadius: BorderRadius.circular(12),
      ),
      child: img,
    );
  }

  Widget _logoVazia() => const Icon(Icons.business_rounded,
      color: Color(0xFF94A3B8), size: 30);

  Widget _blocoLogo() {
    final temLogo = _logoNova != null || (_logoUrl != null && !_removerLogo);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            _logoWidget(96),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Aparece no topo das OS, orçamentos e relatórios em PDF.',
                    style:
                        TextStyle(color: AppCores.textoSecundario, fontSize: 13),
                  ),
                  const SizedBox(height: 4),
                  const Text('PNG, JPG ou WEBP, até 3 MB. Fundo transparente fica melhor.',
                      style: TextStyle(color: AppCores.textoCinza, fontSize: 12)),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 10,
          runSpacing: 8,
          children: [
            ElevatedButton.icon(
              onPressed: _escolherLogo,
              icon: const Icon(Icons.upload_rounded, size: 18),
              label: Text(temLogo ? 'Trocar logotipo' : 'Enviar logotipo'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppCores.primaria,
                foregroundColor: Colors.white,
              ),
            ),
            if (temLogo)
              OutlinedButton.icon(
                onPressed: _removerLogoAtual,
                icon: const Icon(Icons.delete_outline_rounded, size: 18),
                label: const Text('Remover'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.redAccent,
                  side: const BorderSide(color: Colors.redAccent),
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _blocoCores() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _seletorCor('Cor principal', 'Títulos, selos e destaques.', true),
        const SizedBox(height: 18),
        _seletorCor('Cor secundária', 'Detalhes e linhas de apoio.', false),
      ],
    );
  }

  Widget _seletorCor(String titulo, String dica, bool primaria) {
    final atual = primaria ? _corPrimaria : _corSecundaria;
    final ctrl = primaria ? _hexPrimaria : _hexSecundaria;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: _cor(atual),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppCores.bordaEscura),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(titulo,
                      style: const TextStyle(
                          color: AppCores.textoPrincipal,
                          fontWeight: FontWeight.w600)),
                  Text(dica,
                      style: const TextStyle(
                          color: AppCores.textoCinza, fontSize: 12)),
                ],
              ),
            ),
            SizedBox(
              width: 110,
              child: TextField(
                controller: ctrl,
                maxLength: 7,
                textCapitalization: TextCapitalization.characters,
                style: const TextStyle(color: AppCores.textoPrincipal),
                decoration: InputDecoration(
                  counterText: '',
                  isDense: true,
                  hintText: '#3B82F6',
                  filled: true,
                  fillColor: AppCores.fundoEscuro,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                    borderSide: const BorderSide(color: AppCores.bordaEscura),
                  ),
                ),
                onChanged: (t) => _digitouHex(primaria, t),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final hex in _paleta)
              GestureDetector(
                onTap: () => _definirCor(primaria: primaria, hex: hex),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 150),
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: _cor(hex),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: atual == hex
                          ? Colors.white
                          : AppCores.bordaEscura,
                      width: atual == hex ? 3 : 1,
                    ),
                  ),
                  child: atual == hex
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _blocoTemplate() {
    Widget opcao(String id, String nome, String desc, Color fundo, Color traco) {
      final sel = _template == id;
      return Expanded(
        child: GestureDetector(
          onTap: () => setState(() {
            _template = id;
            _alterado = true;
          }),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 150),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppCores.fundoEscuro,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                  color: sel ? AppCores.primaria : AppCores.bordaEscura,
                  width: sel ? 2 : 1),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  height: 70,
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: fundo,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppCores.bordaEscura),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                          height: 6,
                          width: 40,
                          decoration: BoxDecoration(
                              color: _cor(_corPrimaria),
                              borderRadius: BorderRadius.circular(3))),
                      const SizedBox(height: 6),
                      for (var i = 0; i < 3; i++)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Container(
                              height: 4,
                              width: i == 2 ? 50 : double.infinity,
                              color: traco),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Row(children: [
                  Expanded(
                    child: Text(nome,
                        style: const TextStyle(
                            color: AppCores.textoPrincipal,
                            fontWeight: FontWeight.w700)),
                  ),
                  if (sel)
                    const Icon(Icons.check_circle,
                        size: 18, color: AppCores.primaria),
                ]),
                Text(desc,
                    style: const TextStyle(
                        color: AppCores.textoCinza, fontSize: 12)),
              ],
            ),
          ),
        ),
      );
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        opcao('clean', 'Claro', 'Fundo branco, ideal para imprimir.',
            Colors.white, const Color(0xFFE2E8F0)),
        const SizedBox(width: 12),
        opcao('dark', 'Escuro', 'Visual moderno para enviar digitalmente.',
            const Color(0xFF0F172A), const Color(0xFF334155)),
      ],
    );
  }

  Widget _barra() {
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
          constraints: const BoxConstraints(maxWidth: 900),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  _alterado ? 'Alterações não salvas' : 'Tudo salvo',
                  style: TextStyle(
                    color: _alterado
                        ? Colors.orangeAccent
                        : AppCores.textoSecundario,
                    fontSize: 13,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: (_alterado && !_salvando) ? _salvar : null,
                icon: _salvando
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
