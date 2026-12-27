-- 39_tutorial_primeiros_passos.sql
-- Guarda a escolha de cada pessoa sobre o tutorial de primeiros passos
-- (começar, deixar para mais tarde, escolher outro dia, não mostrar mais).
-- Os passos concluídos NÃO ficam aqui: o app confere os dados reais da empresa.

create table if not exists public.tutorial_primeiros_passos (
  usuario_id    uuid primary key references auth.users(id) on delete cascade,
  empresa_id    uuid,
  status        text not null default 'novo'
                check (status in ('novo','em_andamento','adiado','concluido','dispensado')),
  adiar_ate     date,
  atualizado_em timestamptz not null default now()
);

alter table public.tutorial_primeiros_passos enable row level security;

drop policy if exists tutorial_select_proprio on public.tutorial_primeiros_passos;
create policy tutorial_select_proprio on public.tutorial_primeiros_passos
  for select to authenticated using (usuario_id = auth.uid());

drop policy if exists tutorial_insert_proprio on public.tutorial_primeiros_passos;
create policy tutorial_insert_proprio on public.tutorial_primeiros_passos
  for insert to authenticated with check (usuario_id = auth.uid());

drop policy if exists tutorial_update_proprio on public.tutorial_primeiros_passos;
create policy tutorial_update_proprio on public.tutorial_primeiros_passos
  for update to authenticated
  using (usuario_id = auth.uid()) with check (usuario_id = auth.uid());

grant select, insert, update on public.tutorial_primeiros_passos to authenticated;
