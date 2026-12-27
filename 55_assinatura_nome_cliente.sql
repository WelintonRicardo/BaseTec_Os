-- Nome de quem acompanhou o atendimento (sai junto da assinatura do cliente)
alter table public.execucoes_os
  add column if not exists assinante_cliente_nome text;
