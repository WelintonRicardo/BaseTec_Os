import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from '../_shared/comum.ts';

const bucket = 'execucoes-os';
const campoSeguro = (obj: Record<string, unknown>, nomes: string[]) =>
  Object.fromEntries(nomes.filter((n) => obj[n] !== undefined).map((n) => [n, obj[n]]));
const respostaPrivada = (corpo: unknown, status = 200) => {
  const r = resposta(corpo, status);
  const headers = new Headers(r.headers);
  headers.set('Cache-Control', 'no-store, private');
  headers.set('Pragma', 'no-cache');
  return new Response(r.body, { status, headers });
};

function caminhoArquivo(valor: unknown): string | null {
  const bruto = String(valor ?? '').trim();
  if (!bruto) return null;
  if (!bruto.startsWith('http://') && !bruto.startsWith('https://')) {
    return bruto.replace(/^\/+/, '');
  }
  try {
    const partes = new URL(bruto).pathname.split('/').filter(Boolean);
    const i = partes.indexOf(bucket);
    return i >= 0 ? partes.slice(i + 1).join('/') : null;
  } catch {
    return null;
  }
}

async function assinar(db: ReturnType<typeof clienteAdmin>, valor: unknown) {
  const path = caminhoArquivo(valor);
  if (!path) return null;
  const { data, error } = await db.storage.from(bucket).createSignedUrl(path, 300);
  if (error) {
    console.error('assinatura de evidência:', error.message);
    return null;
  }
  return data.signedUrl;
}

/** Monta os dados da OS (mesmo formato para o link público e para o gestor). */
async function montarPayload(
  db: ReturnType<typeof clienteAdmin>,
  empresaId: string,
  osId: number | string,
  expiraEm: string | null,
  interno = false,
) {
  const [osResult, execResult] = await Promise.all([
    db.from('ordens_servico')
      .select('*').eq('id', osId).eq('empresa_id', empresaId).maybeSingle(),
    db.from('execucoes_os')
      .select('*').eq('ordem_servico_id', osId)
      .order('criado_em', { ascending: false }).limit(10),
  ]);
  const { data: os, error: osError } = osResult;
  if (osError || !os) return null;
  // Identidade da empresa (nome, logo, cor) para o topo da página.
  const { data: empresaBase } = await db
    .from('empresas')
    .select('nome, logo_url, pdf_cor_primaria')
    .eq('id', empresaId)
    .maybeSingle();
  // Contato: melhor esforço (se a coluna não existir, simplesmente fica vazio).
  const { data: empresaContato } = await db
    .from('empresas')
    .select('telefone, email')
    .eq('id', empresaId)
    .maybeSingle();

  // Garantia: só vai na OS se a empresa escolheu "todas as OS e orçamentos".
  let garantia = '';
  try {
    const { data: cfg } = await db
      .from('empresa_config_comercial')
      .select('garantia_dias, termos_garantia, garantia_exibir')
      .eq('empresa_id', empresaId)
      .maybeSingle();
    if (cfg && (cfg.garantia_exibir ?? 'todos') === 'todos') {
      const dias = Number(cfg.garantia_dias ?? 0);
      const termos = String(cfg.termos_garantia ?? '').trim();
      garantia = [
        dias > 0 ? `${dias} dias sobre o serviço realizado.` : '',
        termos,
      ].filter(Boolean).join('\n\n');
    }
  } catch (_) {
    // Coluna nova ainda não criada (SQL 67): segue sem garantia.
  }

  const { data: execucoes, error: execError } = execResult;
  if (execError) throw execError;
  const execucao = (execucoes ?? []).find((e) => String(e.status_execucao).toLowerCase() === 'finalizado')
    ?? (execucoes ?? [])[0] ?? {};

  // Nome do técnico direto do cadastro (tabela tecnicos), da mesma empresa.
  let tecnicoNome: string | null = null;
  const tecnicoId = execucao.tecnico_id ?? os.tecnico_id ?? null;
  if (tecnicoId) {
    const { data: tec } = await db
      .from('tecnicos')
      .select('nome')
      .eq('id', tecnicoId)
      .eq('empresa_id', empresaId)
      .maybeSingle();
    tecnicoNome = tec?.nome ?? null;
  }

  const [fotoInicio, fotoFim, assinaturaCliente, assinaturaTecnico] = await Promise.all([
    assinar(db, execucao.foto_inicio),
    assinar(db, execucao.foto_fim),
    assinar(db, execucao.assinatura_cliente_url),
    assinar(db, execucao.assinatura_tecnico_url),
  ]);

  return {
    os: campoSeguro(os, [
      'numero_os', 'numero_assistencia', 'nome_segurado', 'seguradora', 'cliente',
      'endereco', 'rua', 'logradouro', 'numero', 'complemento', 'bairro', 'cidade', 'uf', 'cep',
      'servico', 'tipo_servico', 'equipamento', 'tipo_equipamento', 'marca', 'modelo', 'descricao',
      'informacoes_adicionais', 'status', 'data_agendamento', 'hora_inicio', 'hora_fim',
      'valor_mao_obra', 'valor_deslocamento_km', 'valor_pecas', 'valor_total',
      // Telefone só aparece para a equipe da empresa (nunca no link público).
      ...(interno ? ['telefone'] : []),
    ]),
    execucao: campoSeguro(execucao, [
      'solicitacao_cliente', 'defeito_constatado', 'solucao_aplicada', 'observacao_final',
      'status_final', 'inicio_execucao', 'fim_execucao', 'reparo_efetuado',
      'modelo_checklist', 'checklist', 'dados_tecnicos', 'assinante_cliente_nome',
    ]),
    tecnico_nome: tecnicoNome,
    garantia,
    evidencias: {
      foto_inicio: fotoInicio,
      foto_fim: fotoFim,
      assinatura_cliente: assinaturaCliente,
      assinatura_tecnico: assinaturaTecnico,
    },
    empresa: {
      nome: empresaBase?.nome ?? null,
      logo_url: empresaBase?.logo_url ?? null,
      cor: empresaBase?.pdf_cor_primaria ?? null,
      telefone: empresaContato?.telefone ?? null,
      email: empresaContato?.email ?? null,
    },
    expira_em: expiraEm,
  };
}

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return resposta({ erro: 'Método não permitido.' }, 405);

  try {
    const corpo = await req.json().catch(() => null);

    // Gestor/administrador vendo a OS dentro do app (sem criar link e sem
    // contar como acesso do link compartilhado).
    if (corpo?.os_id !== undefined && corpo?.os_id !== null) {
      const usuario = await usuarioAutenticado(req);
      const dbGestor = clienteAdmin();
      const { data: perfil } = await dbGestor
        .from('perfis')
        .select('empresa_id, acesso')
        .or(`id.eq.${usuario.id},user_id.eq.${usuario.id}`)
        .limit(1)
        .maybeSingle();
      const empresaId = perfil?.empresa_id?.toString();
      const acesso = String(perfil?.acesso ?? '').toUpperCase();
      if (!empresaId || !['GESTOR', 'ADMIN', 'ADM', 'ADMINISTRADOR'].includes(acesso)) {
        throw new ErroNegocio(403, 'Somente gestor ou administrador pode ver esta OS.', 'sem_permissao');
      }
      const osId = Number(corpo.os_id);
      if (!Number.isSafeInteger(osId) || osId <= 0) {
        throw new ErroNegocio(400, 'OS inválida.', 'os_invalida');
      }
      const payload = await montarPayload(dbGestor, empresaId, osId, null, true);
      if (!payload) return respostaPrivada({ erro: 'OS não encontrada.' }, 404);
      return respostaPrivada(payload);
    }

    const token = String(corpo?.token ?? '').trim();
    if (!/^[A-Za-z0-9_-]{40,50}$/.test(token)) {
      return respostaPrivada({ erro: 'Este link é inválido ou expirou.' }, 404);
    }
    const hashBytes = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(token)));
    const tokenHash = Array.from(hashBytes, (b) => b.toString(16).padStart(2, '0')).join('');
    const db = clienteAdmin();
    const agora = new Date().toISOString();
    const { data: link, error: linkError } = await db
      .from('compartilhamentos_os')
      .select('id, empresa_id, ordem_servico_id, expira_em')
      .eq('token_hash', tokenHash)
      .is('revogado_em', null)
      .gt('expira_em', agora)
      .maybeSingle();
    if (linkError || !link) return respostaPrivada({ erro: 'Este link é inválido ou expirou.' }, 404);

    const { error: acessoError } = await db.rpc('registrar_acesso_compartilhamento_os', {
      p_link_id: link.id,
      p_acessado_em: agora,
    });
    if (acessoError) console.error('registro de acesso:', acessoError.message);

    const payload = await montarPayload(db, link.empresa_id, link.ordem_servico_id, link.expira_em);
    if (!payload) return respostaPrivada({ erro: 'OS não encontrada.' }, 404);
    return respostaPrivada(payload);
  } catch (e) {
    if (e instanceof ErroNegocio) return respostaPrivada({ erro: e.message, codigo: e.codigo }, e.status);
    console.error('visualizar-os-compartilhado:', e);
    return respostaPrivada({ erro: 'Não foi possível abrir este compartilhamento.' }, 500);
  }
});
