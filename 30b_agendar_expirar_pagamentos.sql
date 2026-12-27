-- =====================================================================
-- BaseTec OS | Agenda a expiração de pagamentos em aberto (a cada 15 min)
--
-- ANTES DE RODAR:
--  1. Publique a função:
--     npx supabase functions deploy expirar-pagamentos --no-verify-jwt --project-ref keskfeosicebeewcowwg
--  2. O secret CRON_SECRET já existe (o mesmo do agendamento de notificações).
--  3. Troque COLE_AQUI_A_MESMA_SENHA pela MESMA senha do CRON_SECRET e rode
--     este arquivo no SQL Editor. NÃO cole a senha no chat.
--
-- Para parar:  select cron.unschedule('basetec-expirar-pagamentos');
-- =====================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

select cron.unschedule('basetec-expirar-pagamentos')
 where exists (select 1 from cron.job where jobname = 'basetec-expirar-pagamentos');

select cron.schedule(
  'basetec-expirar-pagamentos',
  '*/15 * * * *',
  $job$
  select net.http_post(
    url := 'https://keskfeosicebeewcowwg.supabase.co/functions/v1/expirar-pagamentos',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', 'COLE_AQUI_A_MESMA_SENHA'
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $job$
);
