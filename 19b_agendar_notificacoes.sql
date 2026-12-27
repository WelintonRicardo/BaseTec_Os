-- =====================================================================
-- BaseTec OS | Agenda o envio de notificações (a cada 10 minutos)
--
-- ANTES DE RODAR:
--  1. Publique a função:
--     npx supabase functions deploy processar-notificacoes --no-verify-jwt --project-ref keskfeosicebeewcowwg
--  2. Invente uma senha longa e aleatória (ex.: 40 letras e números) e grave-a
--     como secret (use aspas simples no PowerShell):
--     npx supabase secrets set CRON_SECRET='SUA_SENHA_LONGA' --project-ref keskfeosicebeewcowwg
--  3. Troque COLE_AQUI_A_MESMA_SENHA abaixo pela MESMA senha e rode este arquivo
--     no SQL Editor. NÃO cole a senha no chat.
--
-- Para parar o envio:  select cron.unschedule('basetec-notificacoes');
-- =====================================================================

create extension if not exists pg_cron;
create extension if not exists pg_net;

select cron.unschedule('basetec-notificacoes')
 where exists (select 1 from cron.job where jobname = 'basetec-notificacoes');

select cron.schedule(
  'basetec-notificacoes',
  '*/10 * * * *',
  $job$
  select net.http_post(
    url := 'https://keskfeosicebeewcowwg.supabase.co/functions/v1/processar-notificacoes',
    headers := jsonb_build_object(
      'Content-Type', 'application/json',
      'x-cron-secret', 'senha_nova aqui'
    ),
    body := '{}'::jsonb,
    timeout_milliseconds := 30000
  );
  $job$
);

-- Conferência (depois de alguns minutos):
-- select status, return_message, start_time from cron.job_run_details order by start_time desc limit 5;
-- select id, status_code, content from net._http_response order by created desc limit 5;
