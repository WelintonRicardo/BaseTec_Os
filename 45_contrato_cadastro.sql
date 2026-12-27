-- 45_contrato_cadastro.sql
-- Contrato assinado no cadastro da empresa.
--
--  * contratos_versoes : texto de cada versão do contrato (só uma "vigente").
--  * contratos_aceites : quem aceitou, quando, de onde (IP), hash do texto.
--  * contrato_vigente(): o app lê o texto por aqui (até sem login).
--  * meu_contrato()    : o gestor vê o contrato que a empresa assinou.
--
-- ANTES de publicar a função cadastrar-empresa nova, rode este arquivo.
--
-- PARA ATUALIZAR O CONTRATO NO FUTURO (sem mexer no app):
--   1) update public.contratos_versoes set vigente = false where vigente;
--   2) insert into public.contratos_versoes (versao, titulo, texto, vigente)
--      values ('2027-03-v2', 'Contrato ...', $c$ texto novo $c$, true);
--   Quem já assinou continua ligado à versão que assinou.
--
-- IMPORTANTE: este texto é um modelo inicial. Peça a revisão de um advogado e
-- complete os dados da CONTRATADA (razão social e CNPJ) antes do lançamento.

create extension if not exists pgcrypto;

-- ---------------------------------------------------------------------
-- Versões do contrato
-- ---------------------------------------------------------------------
create table if not exists public.contratos_versoes (
  versao     text primary key,
  titulo     text not null,
  texto      text not null,
  vigente    boolean not null default false,
  criado_em  timestamptz not null default now()
);

create unique index if not exists contratos_versoes_uma_vigente
  on public.contratos_versoes (vigente) where vigente;

alter table public.contratos_versoes enable row level security;
revoke all on table public.contratos_versoes from anon, authenticated;

-- ---------------------------------------------------------------------
-- Aceites (assinaturas)
-- ---------------------------------------------------------------------
create table if not exists public.contratos_aceites (
  id           uuid primary key default gen_random_uuid(),
  empresa_id   uuid,
  user_id      uuid not null,
  versao       text not null references public.contratos_versoes (versao),
  texto_sha256 text not null,
  assinatura   text not null,
  documento    text,
  email        text,
  ip           text,
  user_agent   text,
  aceito_em    timestamptz not null default now(),
  unique (user_id, versao)
);

create index if not exists contratos_aceites_empresa_idx
  on public.contratos_aceites (empresa_id);

alter table public.contratos_aceites enable row level security;
revoke all on table public.contratos_aceites from anon, authenticated;

-- ---------------------------------------------------------------------
-- O app lê o contrato vigente (a pessoa ainda não tem login)
-- ---------------------------------------------------------------------
create or replace function public.contrato_vigente()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select to_jsonb(c) - 'vigente' - 'criado_em'
    from public.contratos_versoes c
   where c.vigente
   limit 1;
$$;

revoke all on function public.contrato_vigente() from public;
grant execute on function public.contrato_vigente() to anon, authenticated, service_role;

-- ---------------------------------------------------------------------
-- Grava o aceite (só a função de cadastro, com a chave de serviço)
-- ---------------------------------------------------------------------
create or replace function public.registrar_aceite_contrato(
  p_user_id    uuid,
  p_versao     text,
  p_hash       text,
  p_assinatura text,
  p_documento  text,
  p_email      text,
  p_ip         text,
  p_agente     text
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_emp uuid;
  v_id  uuid;
begin
  select p.empresa_id
    into v_emp
    from public.perfis p
   where to_jsonb(p)->>'id' = p_user_id::text
      or to_jsonb(p)->>'user_id' = p_user_id::text
   limit 1;

  insert into public.contratos_aceites
    (empresa_id, user_id, versao, texto_sha256, assinatura, documento, email, ip, user_agent)
  values
    (v_emp, p_user_id, p_versao, p_hash, p_assinatura, p_documento, p_email, p_ip, p_agente)
  on conflict (user_id, versao) do update
    set assinatura = excluded.assinatura
  returning id into v_id;

  return v_id;
end;
$$;

revoke all on function public.registrar_aceite_contrato(uuid, text, text, text, text, text, text, text)
  from public, anon, authenticated;
grant execute on function public.registrar_aceite_contrato(uuid, text, text, text, text, text, text, text)
  to service_role;

-- ---------------------------------------------------------------------
-- O gestor vê o contrato que a empresa dele assinou
-- ---------------------------------------------------------------------
create or replace function public.meu_contrato()
returns jsonb
language sql
stable
security definer
set search_path = public
as $$
  select jsonb_build_object(
           'versao', a.versao,
           'titulo', v.titulo,
           'texto', v.texto,
           'assinatura', a.assinatura,
           'aceito_em', a.aceito_em,
           'ip', a.ip,
           'texto_sha256', a.texto_sha256
         )
    from public.contratos_aceites a
    join public.contratos_versoes v on v.versao = a.versao
   where a.empresa_id = public.minha_empresa_id()
   order by a.aceito_em desc
   limit 1;
$$;

revoke all on function public.meu_contrato() from public, anon;
grant execute on function public.meu_contrato() to authenticated;

-- ---------------------------------------------------------------------
-- Texto do contrato — versão 1
-- ---------------------------------------------------------------------
insert into public.contratos_versoes (versao, titulo, texto, vigente)
values (
  '2026-12-v1',
  'Contrato de Prestação de Serviços — BaseTec OS',
  $contrato$CONTRATO DE PRESTAÇÃO DE SERVIÇOS DE SOFTWARE (BaseTec OS)

Este contrato é firmado entre o BaseTec OS ("CONTRATADA", site basetecos.com.br, contato atendimento@basetecos.com.br) e a empresa ou pessoa que se cadastra no sistema ("CONTRATANTE"), identificada nos dados informados no cadastro.

1. OBJETO
1.1. A CONTRATADA concede à CONTRATANTE o direito de usar, pela internet, o sistema BaseTec OS, de gestão de ordens de serviço, agenda, rotas, técnicos, financeiro e funções relacionadas, conforme o plano escolhido.
1.2. O sistema é fornecido como serviço (software por assinatura). A CONTRATANTE não recebe o código-fonte nem outros direitos além do uso descrito aqui.

2. CADASTRO E ACESSO
2.1. A pessoa que faz o cadastro declara ter poderes para representar a CONTRATANTE e que os dados informados são verdadeiros. Ela responde por manter esses dados atualizados.
2.2. O login e a senha são pessoais. A CONTRATANTE é responsável por guardar as senhas, pelos usuários que cadastrar (gestores, administradores e técnicos) e por tudo o que for feito com os acessos dela.
2.3. A assinatura deste contrato é feita no cadastro, digitando o nome completo do responsável e marcando o aceite. A CONTRATADA registra a versão do contrato, a data e a hora e o endereço de IP como comprovação. Uma cópia é enviada ao e-mail informado.

3. TESTE GRÁTIS
3.1. Toda empresa nova recebe 30 dias de teste do plano Premium, sem cobrança.
3.2. Ao fim do teste, para continuar usando o sistema, a CONTRATANTE deve contratar um plano. Sem contratação, o acesso pode ser limitado ou bloqueado, conforme informado no sistema.

4. PLANOS, PREÇOS E PAGAMENTO
4.1. Os planos, os limites de cada um (ordens de serviço e técnicos) e os preços vigentes são os mostrados na tela de planos do sistema no momento da contratação. Técnicos adicionais são cobrados à parte, quando o plano permitir.
4.2. O pagamento é por assinatura recorrente (mensal ou anual), feito por meio de empresa de pagamentos parceira (Asaas), por Pix, boleto ou cartão. Os dados de cartão são tratados pela empresa de pagamentos e não ficam guardados no BaseTec OS.
4.3. Uma ordem de serviço passa a contar no limite do plano quando entra em execução. O limite renova a cada ciclo da assinatura. O sistema avisa a CONTRATANTE ao chegar perto do limite.
4.4. Condições promocionais (como preço de lançamento) valem para quem contratar dentro das condições informadas na oferta.
4.5. A CONTRATADA pode reajustar os preços, avisando a CONTRATANTE com antecedência pelo sistema ou por e-mail. O novo valor vale a partir da renovação seguinte ao aviso.

5. ATRASO E SUSPENSÃO
5.1. Se um pagamento atrasar, a CONTRATANTE será avisada e terá o prazo de tolerância informado no sistema para regularizar.
5.2. Sem a regularização, a CONTRATADA pode bloquear o acesso até o pagamento. Os dados não são apagados por causa do atraso.

6. CANCELAMENTO
6.1. A CONTRATANTE pode cancelar a assinatura a qualquer momento, pelo próprio sistema (Planos e assinatura). O acesso continua até o fim do período já pago.
6.2. Valores já pagos por período iniciado não são devolvidos, salvo quando a lei determinar de outra forma.
6.3. A CONTRATADA pode encerrar o contrato, com aviso, se houver uso ilegal do sistema, fraude ou violação grave destes termos.

7. DADOS E PRIVACIDADE (LGPD)
7.1. Os dados que a CONTRATANTE cadastra (clientes, ordens de serviço, técnicos, valores, fotos, laudos e outros) pertencem a ela. A CONTRATANTE é a controladora desses dados; a CONTRATADA os trata como operadora, apenas para prestar o serviço.
7.2. A CONTRATANTE declara ter base legal para cadastrar os dados de seus clientes e funcionários no sistema e é responsável por informá-los quando a lei exigir.
7.3. O sistema registra a jornada dos técnicos e administradores (horários de entrada e saída e localização aproximada) e o deslocamento nas ordens de serviço (trajeto e km). A CONTRATANTE é responsável por avisar seus funcionários sobre esse registro. Os dados de jornada são apagados automaticamente após 90 dias.
7.4. Arquivos como laudos e fotos podem ser abertos por quem receber o link, para que terceiros (como seguradoras e clientes) possam consultá-los. A CONTRATANTE deve compartilhar esses links com cuidado.
7.5. A CONTRATADA adota medidas de segurança adequadas, mas nenhum sistema é totalmente livre de riscos. Em caso de incidente relevante, a CONTRATANTE será avisada.
7.6. Ao encerrar o contrato, a CONTRATANTE pode pedir uma cópia dos seus dados. A CONTRATADA pode manter os dados que a lei exigir.
7.7. O tratamento de dados do site e do sistema segue a Política de Privacidade, disponível em basetecos.com.br/privacidade.

8. DISPONIBILIDADE E SUPORTE
8.1. A CONTRATADA faz o possível para manter o sistema disponível, mas não garante funcionamento sem interrupções. Podem ocorrer manutenções, atualizações e falhas de terceiros (internet, provedores, mapas, GPS e pagamentos).
8.2. O suporte é prestado pelo e-mail atendimento@basetecos.com.br.

9. USO CORRETO E LIMITES DE RESPONSABILIDADE
9.1. Rotas, distâncias, km, horários e estimativas do sistema dependem de GPS, mapas e da conexão do aparelho e podem ter diferenças em relação ao real. Servem de apoio e não substituem a conferência da CONTRATANTE.
9.2. A CONTRATANTE é responsável pelas informações que lança, por seus atendimentos, preços, orçamentos e relação com os próprios clientes e técnicos.
9.3. A responsabilidade da CONTRATADA fica limitada ao valor pago pela CONTRATANTE nos 12 meses anteriores ao fato, salvo nos casos em que a lei não permita essa limitação. A CONTRATADA não responde por lucros cessantes nem por danos indiretos.

10. PROPRIEDADE INTELECTUAL
10.1. O nome BaseTec OS, a logo, o código, as telas e os textos do sistema são da CONTRATADA. É proibido copiar, revender, fazer engenharia reversa ou usar o sistema para criar um serviço concorrente.

11. ALTERAÇÕES DESTE CONTRATO
11.1. A CONTRATADA pode atualizar este contrato. Mudanças relevantes serão avisadas pelo sistema ou por e-mail, e podem exigir novo aceite. Se a CONTRATANTE não concordar, pode cancelar nos termos da cláusula 6.

12. DISPOSIÇÕES GERAIS
12.1. Este contrato vale por prazo indeterminado, enquanto a assinatura estiver ativa ou em teste.
12.2. A aceitação digital tem validade como assinatura eletrônica, nos termos da legislação brasileira.
12.3. Este contrato segue as leis do Brasil. Fica eleito o foro da comarca da sede da CONTRATADA para resolver dúvidas, sem prejuízo de direitos garantidos por lei à CONTRATANTE.$contrato$,
  true
)
on conflict (versao) do nothing;

-- Conferência:
-- select versao, vigente, length(texto) from public.contratos_versoes;
-- select public.contrato_vigente() ->> 'versao';
