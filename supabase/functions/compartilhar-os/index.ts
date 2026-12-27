import {
  clienteAdmin,
  corsHeaders,
  ErroNegocio,
  resposta,
  usuarioAutenticado,
} from '../_shared/comum.ts';

const texto = (valor: unknown, max = 100) => String(valor ?? '').trim().slice(0, max);

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });
  if (req.method !== 'POST') return resposta({ erro: 'Método não permitido.' }, 405);

  try {
    const usuario = await usuarioAutenticado(req);
    const corpo = await req.json().catch(() => null);
    if (!corpo || typeof corpo !== 'object') {
      throw new ErroNegocio(400, 'Dados inválidos.', 'invalido');
    }

    const db = clienteAdmin();
    const { data: perfil } = await db
      .from('perfis')
      .select('empresa_id, acesso')
      .or(`id.eq.${usuario.id},user_id.eq.${usuario.id}`)
      .limit(1)
      .maybeSingle();

    const empresaId = perfil?.empresa_id?.toString();
    const acesso = String(perfil?.acesso ?? '').toUpperCase();
    if (!empresaId || !['GESTOR', 'ADMIN', 'ADM', 'ADMINISTRADOR'].includes(acesso)) {
      throw new ErroNegocio(403, 'Somente gestor ou administrador pode compartilhar OS.', 'sem_permissao');
    }
    const acao = texto(corpo.acao, 20) || 'criar';
    const osId = Number(corpo.os_id);
    if (!Number.isSafeInteger(osId) || osId <= 0) {
      throw new ErroNegocio(400, 'OS inválida.', 'os_invalida');
    }
    const [osResult, permissaoResult] = await Promise.all([
      db.from('ordens_servico')
        .select('id').eq('id', osId).eq('empresa_id', empresaId).maybeSingle(),
      acesso === 'ADMINISTRADOR'
        ? db.from('empresa_permissoes_admin')
            .select('gerenciar_os').eq('empresa_id', empresaId).maybeSingle()
        : Promise.resolve({ data: null, error: null }),
    ]);
    const { data: os } = osResult;
    const { data: permissoes } = permissaoResult;
    if (permissoes?.gerenciar_os === false) {
      throw new ErroNegocio(403, 'Sua conta não pode compartilhar ordens de serviço.', 'sem_permissao');
    }
    if (!os) throw new ErroNegocio(404, 'OS não encontrada.', 'os_nao_encontrada');

    if (acao === 'listar') {
      const { data, error } = await db
        .from('compartilhamentos_os')
        .select('id, criado_em, expira_em, revogado_em, acessos, ultimo_acesso_em')
        .eq('empresa_id', empresaId)
        .eq('ordem_servico_id', osId)
        .order('criado_em', { ascending: false });
      if (error) throw error;
      return resposta({ links: data ?? [] });
    }

    if (acao === 'revogar') {
      const linkId = texto(corpo.link_id, 50);
      if (!linkId) throw new ErroNegocio(400, 'Link inválido.', 'link_invalido');
      const { data, error } = await db
        .from('compartilhamentos_os')
        .update({ revogado_em: new Date().toISOString() })
        .eq('id', linkId)
        .eq('empresa_id', empresaId)
        .eq('ordem_servico_id', osId)
        .is('revogado_em', null)
        .select('id')
        .maybeSingle();
      if (error) throw error;
      if (!data) throw new ErroNegocio(404, 'Link não encontrado ou já revogado.', 'nao_encontrado');
      return resposta({ ok: true });
    }

    if (acao !== 'criar') throw new ErroNegocio(400, 'Ação inválida.', 'acao_invalida');
    const bytes = crypto.getRandomValues(new Uint8Array(32));
    const token = btoa(String.fromCharCode(...bytes))
      .replaceAll('+', '-').replaceAll('/', '_').replaceAll('=', '');
    const hash = new Uint8Array(await crypto.subtle.digest('SHA-256', new TextEncoder().encode(token)));
    const tokenHash = Array.from(hash, (b) => b.toString(16).padStart(2, '0')).join('');
    const agora = new Date();
    const alvoMes = agora.getMonth() + 1;
    const ano = agora.getFullYear() + Math.floor(alvoMes / 12);
    const mes = alvoMes % 12;
    const ultimoDia = new Date(ano, mes + 1, 0).getDate();
    const expiraEm = new Date(agora);
    expiraEm.setFullYear(ano, mes, Math.min(agora.getDate(), ultimoDia));

    const { error } = await db.from('compartilhamentos_os').insert({
      empresa_id: empresaId,
      ordem_servico_id: osId,
      token_hash: tokenHash,
      criado_por: usuario.id,
      expira_em: expiraEm.toISOString(),
    });
    if (error) throw error;
    return resposta({ token, expira_em: expiraEm.toISOString() });
  } catch (e) {
    if (e instanceof ErroNegocio) return resposta({ erro: e.message, codigo: e.codigo }, e.status);
    console.error('compartilhar-os:', e);
    return resposta({ erro: 'Não foi possível gerenciar o compartilhamento.', codigo: 'interno' }, 500);
  }
});
