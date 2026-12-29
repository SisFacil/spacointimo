-- Controle da Loja: estrutura do banco de dados no Supabase.
-- Todas as tabelas começam com loja_ para não misturar com outros sistemas do mesmo projeto.
-- Como usar: Supabase > SQL Editor > New query > cole tudo > Run.
-- Pode rodar mais de uma vez sem estragar nada.

-- 1) Equipe: só quem estiver aqui enxerga e altera os dados da loja.
create table if not exists public.loja_equipe (
  user_id uuid primary key references auth.users(id) on delete cascade,
  nome text,
  criado_em timestamptz not null default now()
);
alter table public.loja_equipe enable row level security;
-- Sem regras de acesso: a equipe é gerenciada só pelo painel do Supabase.

create or replace function public.loja_sou_da_equipe() returns boolean
language sql stable security definer set search_path = public
as $$ select exists (select 1 from public.loja_equipe where user_id = auth.uid()) $$;
revoke all on function public.loja_sou_da_equipe() from public, anon;
grant execute on function public.loja_sou_da_equipe() to authenticated;

-- Perfil de cada pessoa: admin (gestão técnica), dona (tudo da loja) ou vendedora.
alter table public.loja_equipe add column if not exists papel text not null default 'vendedora';
alter table public.loja_equipe drop constraint if exists loja_equipe_papel_ok;
alter table public.loja_equipe add constraint loja_equipe_papel_ok check (papel in ('admin','dona','vendedora'));
create or replace function public.loja_meu_perfil() returns json
language sql stable security definer set search_path = public
as $$ select json_build_object('nome',nome,'papel',papel) from public.loja_equipe where user_id = auth.uid() $$;
revoke all on function public.loja_meu_perfil() from public, anon;
grant execute on function public.loja_meu_perfil() to authenticated;

-- Primeiro acesso: a pessoa entra com a senha inicial e é obrigada a criar a dela.
alter table public.loja_equipe add column if not exists troca_senha boolean not null default true;
create or replace function public.loja_meu_perfil() returns json
language sql stable security definer set search_path = public
as $$ select json_build_object('nome',nome,'papel',papel,'troca',troca_senha) from public.loja_equipe where user_id = auth.uid() $$;
create or replace function public.loja_senha_trocada() returns void
language sql security definer set search_path = public
as $$ update public.loja_equipe set troca_senha = false where user_id = auth.uid() $$;
revoke all on function public.loja_senha_trocada() from public, anon;
grant execute on function public.loja_senha_trocada() to authenticated;

-- 2) Tabelas da loja. Os ids são gerados pelo sistema.
create table if not exists public.loja_modelos (
  id bigint primary key,
  nome text not null,
  cat text not null default 'Feminino',
  preco numeric(10,2) not null default 0,
  marca text not null default '',
  sis text not null default '',
  tam text[] not null default '{}',
  cores text[] not null default '{}',
  estoque jsonb not null default '{}'
);
create table if not exists public.loja_cores_extra (
  nome text primary key,
  hex text not null
);
-- Clientes: por enquanto só nome, endereço e observação.
-- "extras" guarda campos que podem ser ligados depois (telefone, CPF, aniversário).
create table if not exists public.loja_clientes (
  id bigint primary key,
  nome text not null,
  endereco text not null default '',
  obs text not null default '',
  extras jsonb not null default '{}'
);
create table if not exists public.loja_vendas (
  id bigint primary key,
  dia date not null,
  hora text not null default '',
  pag text not null default '',
  cli bigint references public.loja_clientes(id) on delete set null,
  cli_nome text not null default '',
  cond bigint,
  itens jsonb not null default '[]',
  -- Nota promissória: lista de parcelas [{n, venc, valor, pago, forma}]
  parcelas jsonb not null default '[]'
);
create table if not exists public.loja_condicionais (
  id bigint primary key,
  cli bigint references public.loja_clientes(id) on delete set null,
  cli_nome text not null default '',
  dia date not null,
  hora text not null default '',
  fechado boolean not null default false,
  fim date,
  ficou int not null default 0,
  itens jsonb not null default '[]',
  prazo int not null default 5
);
-- Caixa: saídas (aluguel, compras…) e outras entradas, por plano de contas.
create table if not exists public.loja_lancamentos (
  id bigint primary key,
  dia date not null,
  hora text not null default '',
  tipo text not null check (tipo in ('entrada','saida')),
  conta text not null,
  valor numeric(10,2) not null check (valor >= 0),
  descr text not null default '',
  forn bigint,
  forn_nome text not null default ''
);
-- Fornecedores (cadastro rápido no lançamento de saídas).
create table if not exists public.loja_fornecedores (
  id bigint primary key,
  nome text not null,
  obs text not null default ''
);

-- 3) Quem alterou e quando (base para o controle por funcionária no futuro).
create or replace function public.loja_marca_alteracao() returns trigger
language plpgsql as $$
begin
  new.alterado_em := now();
  new.alterado_por := auth.uid();
  return new;
end $$;

do $$
declare t text;
begin
  foreach t in array array['loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores'] loop
    execute format('alter table public.%I add column if not exists alterado_em timestamptz not null default now()', t);
    execute format('alter table public.%I add column if not exists alterado_por uuid', t);
    execute format('drop trigger if exists loja_marca_alteracao on public.%I', t);
    execute format('create trigger loja_marca_alteracao before insert or update on public.%I for each row execute function public.loja_marca_alteracao()', t);
    -- Segurança: ninguém sem login acessa; com login, só quem está na equipe.
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from anon', t);
    execute format('drop policy if exists loja_equipe_tudo on public.%I', t);
    execute format('create policy loja_equipe_tudo on public.%I for all to authenticated using (public.loja_sou_da_equipe()) with check (public.loja_sou_da_equipe())', t);
  end loop;
end $$;

-- 4) Liberar uma pessoa (rode depois de criar o usuário em Authentication > Users).
-- Troque o e-mail e o nome e rode só estas linhas:
-- insert into public.loja_equipe (user_id, nome, papel)
-- select id, 'Nome da pessoa', 'vendedora' from auth.users where email = 'email@exemplo.com'
-- (papel: 'admin', 'dona' ou 'vendedora')
-- on conflict (user_id) do nothing;

-- Para tirar o acesso de alguém:
-- delete from public.loja_equipe where user_id = (select id from auth.users where email = 'email@exemplo.com');

-- Para bancos criados antes destas colunas:
alter table loja_modelos add column if not exists marca text not null default '';
alter table loja_vendas add column if not exists parcelas jsonb not null default '[]';
alter table loja_condicionais add column if not exists prazo int not null default 5;
alter table loja_lancamentos add column if not exists forn bigint;
alter table loja_lancamentos add column if not exists forn_nome text not null default '';

-- 6) Histórico de mudanças, lixeira e estorno (dez/2026)
-- Tudo o que alguém cria, muda ou exclui fica registrado aqui, com quem fez e quando.
create table if not exists public.loja_historico (
  id bigserial primary key,
  quando timestamptz not null default now(),
  user_id uuid,
  quem text,
  tabela text not null,
  acao text not null,
  item_id text,
  antes jsonb,
  depois jsonb,
  restaurado_em timestamptz
);
create index if not exists loja_historico_quando on public.loja_historico (quando desc);
alter table public.loja_historico enable row level security;
revoke all on table public.loja_historico from anon, authenticated;
grant select on table public.loja_historico to authenticated;

create or replace function public.loja_papel() returns text
language sql stable security definer set search_path = public
as $$ select papel from public.loja_equipe where user_id = auth.uid() $$;
revoke all on function public.loja_papel() from public, anon;
grant execute on function public.loja_papel() to authenticated;

drop policy if exists loja_historico_ler on public.loja_historico;
create policy loja_historico_ler on public.loja_historico for select to authenticated
  using (public.loja_papel() in ('admin','dona'));

create or replace function public.loja_registra() returns trigger
language plpgsql security definer set search_path = public
as $$
declare a jsonb; d jsonb; idv text;
begin
  if tg_op <> 'INSERT' then a := to_jsonb(old) - 'alterado_em' - 'alterado_por'; end if;
  if tg_op <> 'DELETE' then d := to_jsonb(new) - 'alterado_em' - 'alterado_por'; end if;
  if tg_op = 'UPDATE' and a = d then return null; end if;
  idv := coalesce(d, a) ->> case when tg_table_name = 'loja_cores_extra' then 'nome' else 'id' end;
  insert into public.loja_historico (user_id, quem, tabela, acao, item_id, antes, depois)
  values (auth.uid(), (select nome from public.loja_equipe where user_id = auth.uid()),
          tg_table_name, lower(tg_op), idv, a, d);
  return null;
end $$;

do $$
declare t text;
begin
  foreach t in array array['loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores'] loop
    execute format('drop trigger if exists loja_registra on public.%I', t);
    execute format('create trigger loja_registra after insert or update or delete on public.%I for each row execute function public.loja_registra()', t);
  end loop;
end $$;

-- Movimentação financeira não se apaga: estorna, com motivo.
alter table public.loja_vendas add column if not exists estorno jsonb;
alter table public.loja_lancamentos add column if not exists estorno jsonb;
-- Só o administrador apaga venda ou lançamento. Os outros só conseguem
-- "desfazer" nos primeiros 15 minutos (o id guarda a hora em que foi criado).
do $$
declare t text;
begin
  foreach t in array array['loja_vendas','loja_lancamentos'] loop
    execute format('drop policy if exists loja_equipe_tudo on public.%I', t);
    execute format('drop policy if exists loja_equipe_ler on public.%I', t);
    execute format('drop policy if exists loja_equipe_criar on public.%I', t);
    execute format('drop policy if exists loja_equipe_mudar on public.%I', t);
    execute format('drop policy if exists loja_equipe_apagar on public.%I', t);
    execute format('create policy loja_equipe_ler on public.%I for select to authenticated using (public.loja_sou_da_equipe())', t);
    execute format('create policy loja_equipe_criar on public.%I for insert to authenticated with check (public.loja_sou_da_equipe())', t);
    execute format('create policy loja_equipe_mudar on public.%I for update to authenticated using (public.loja_sou_da_equipe()) with check (public.loja_sou_da_equipe())', t);
    execute format('create policy loja_equipe_apagar on public.%I for delete to authenticated using (public.loja_sou_da_equipe() and (public.loja_papel() = ''admin'' or extract(epoch from now()) * 1000 - id / 1000 < 900000))', t);
  end loop;
end $$;

-- Lixeira: administrador ou dona trazem de volta o que foi excluído.
create or replace function public.loja_restaurar(h bigint) returns text
language plpgsql security definer set search_path = public
as $$
declare r public.loja_historico;
begin
  if public.loja_papel() not in ('admin','dona') then raise exception 'sem permissao'; end if;
  select * into r from public.loja_historico where id = h;
  if r.id is null or r.acao <> 'delete' then raise exception 'nada para restaurar'; end if;
  if r.tabela not in ('loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores') then raise exception 'tabela'; end if;
  execute format('insert into public.%I select * from jsonb_populate_record(null::public.%I, $1) on conflict do nothing', r.tabela, r.tabela) using r.antes;
  update public.loja_historico set restaurado_em = now() where id = h;
  return r.tabela;
end $$;
revoke all on function public.loja_restaurar(bigint) from public, anon;
grant execute on function public.loja_restaurar(bigint) to authenticated;
-- 7) Quem vendeu (dez/2026)
alter table public.loja_vendas add column if not exists vendedora text;
create or replace function public.loja_equipe_nomes() returns setof text
language sql stable security definer set search_path = public
as $$ select nome from public.loja_equipe where public.loja_sou_da_equipe() and papel in ('dona','vendedora') order by nome $$;
revoke all on function public.loja_equipe_nomes() from public, anon;
grant execute on function public.loja_equipe_nomes() to authenticated;
-- 8) Envelopes de dinheiro, caixa administrativo e conciliação (dez/2026)
create table if not exists public.loja_envelopes (
  id bigint primary key,
  pessoa text not null,
  dia date not null,
  abertura numeric not null default 0,
  hora_abre text not null default '',
  fechado boolean not null default false,
  contado numeric,
  hora_fecha text not null default '',
  conferido jsonb
);
create table if not exists public.loja_conciliacao (
  id text primary key,
  dia date not null,
  forma text not null,
  valor numeric not null default 0,
  por text not null default '',
  quando text not null default ''
);
alter table public.loja_lancamentos add column if not exists origem text not null default '';
do $$
declare t text;
begin
  foreach t in array array['loja_envelopes','loja_conciliacao'] loop
    execute format('alter table public.%I add column if not exists alterado_em timestamptz not null default now()', t);
    execute format('alter table public.%I add column if not exists alterado_por uuid', t);
    execute format('drop trigger if exists loja_marca_alteracao on public.%I', t);
    execute format('create trigger loja_marca_alteracao before insert or update on public.%I for each row execute function public.loja_marca_alteracao()', t);
    execute format('drop trigger if exists loja_registra on public.%I', t);
    execute format('create trigger loja_registra after insert or update or delete on public.%I for each row execute function public.loja_registra()', t);
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on table public.%I from anon', t);
    execute format('grant select, insert, update, delete on table public.%I to authenticated', t);
    execute format('drop policy if exists loja_equipe_tudo on public.%I', t);
    execute format('create policy loja_equipe_tudo on public.%I for all to authenticated using (public.loja_sou_da_equipe()) with check (public.loja_sou_da_equipe())', t);
  end loop;
end $$;
-- Envelope não se apaga (só o administrador).
drop policy if exists loja_equipe_tudo on public.loja_envelopes;
drop policy if exists loja_equipe_ler on public.loja_envelopes;
drop policy if exists loja_equipe_criar on public.loja_envelopes;
drop policy if exists loja_equipe_mudar on public.loja_envelopes;
drop policy if exists loja_equipe_apagar on public.loja_envelopes;
create policy loja_equipe_ler on public.loja_envelopes for select to authenticated using (public.loja_sou_da_equipe());
create policy loja_equipe_criar on public.loja_envelopes for insert to authenticated with check (public.loja_sou_da_equipe());
create policy loja_equipe_mudar on public.loja_envelopes for update to authenticated using (public.loja_sou_da_equipe()) with check (public.loja_sou_da_equipe());
create policy loja_equipe_apagar on public.loja_envelopes for delete to authenticated using (public.loja_papel() = 'admin');
-- O "restaurar" do histórico passa a aceitar as tabelas novas.
create or replace function public.loja_restaurar(h bigint) returns text
language plpgsql security definer set search_path = public
as $$
declare r public.loja_historico;
begin
  if public.loja_papel() not in ('admin','dona') then raise exception 'sem permissao'; end if;
  select * into r from public.loja_historico where id = h;
  if r.id is null or r.acao <> 'delete' then raise exception 'nada para restaurar'; end if;
  if r.tabela not in ('loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores','loja_envelopes','loja_conciliacao') then raise exception 'tabela'; end if;
  execute format('insert into public.%I select * from jsonb_populate_record(null::public.%I, $1) on conflict do nothing', r.tabela, r.tabela) using r.antes;
  update public.loja_historico set restaurado_em = now() where id = h;
  return r.tabela;
end $$;
alter table public.loja_envelopes add column if not exists esperado numeric;
-- 9) Contas a pagar (dez/2026)
create table if not exists public.loja_contas (
  id bigint primary key,
  forn bigint,
  forn_nome text not null default '',
  descr text not null default '',
  categoria text not null default '',
  valor numeric not null default 0,
  venc date not null,
  pago jsonb
);
alter table public.loja_contas add column if not exists alterado_em timestamptz not null default now();
alter table public.loja_contas add column if not exists alterado_por uuid;
drop trigger if exists loja_marca_alteracao on public.loja_contas;
create trigger loja_marca_alteracao before insert or update on public.loja_contas for each row execute function public.loja_marca_alteracao();
drop trigger if exists loja_registra on public.loja_contas;
create trigger loja_registra after insert or update or delete on public.loja_contas for each row execute function public.loja_registra();
alter table public.loja_contas enable row level security;
revoke all on table public.loja_contas from anon;
grant select, insert, update, delete on table public.loja_contas to authenticated;
drop policy if exists loja_equipe_tudo on public.loja_contas;
create policy loja_equipe_tudo on public.loja_contas for all to authenticated using (public.loja_sou_da_equipe()) with check (public.loja_sou_da_equipe());
create or replace function public.loja_restaurar(h bigint) returns text
language plpgsql security definer set search_path = public
as $$
declare r public.loja_historico;
begin
  if public.loja_papel() not in ('admin','dona') then raise exception 'sem permissao'; end if;
  select * into r from public.loja_historico where id = h;
  if r.id is null or r.acao <> 'delete' then raise exception 'nada para restaurar'; end if;
  if r.tabela not in ('loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores','loja_envelopes','loja_conciliacao','loja_contas') then raise exception 'tabela'; end if;
  execute format('insert into public.%I select * from jsonb_populate_record(null::public.%I, $1) on conflict do nothing', r.tabela, r.tabela) using r.antes;
  update public.loja_historico set restaurado_em = now() where id = h;
  return r.tabela;
end $$;
-- 10) Dados completos do fornecedor (dez/2026)
alter table public.loja_fornecedores add column if not exists razao text not null default '';
alter table public.loja_fornecedores add column if not exists cnpj text not null default '';
alter table public.loja_fornecedores add column if not exists ie text not null default '';
alter table public.loja_fornecedores add column if not exists fone text not null default '';
alter table public.loja_fornecedores add column if not exists endereco text not null default '';
-- 11) Usuários: o administrador vê a equipe e redefine a senha (volta para 123456 e obriga trocar)
create or replace function public.loja_usuarios() returns table(user_id uuid, nome text, papel text, troca_senha boolean, ultimo_acesso timestamptz)
language sql stable security definer set search_path = public
as $$ select e.user_id, e.nome, e.papel, e.troca_senha, u.last_sign_in_at
      from public.loja_equipe e join auth.users u on u.id = e.user_id
      where public.loja_papel() = 'admin' order by e.nome $$;
revoke all on function public.loja_usuarios() from public, anon;
grant execute on function public.loja_usuarios() to authenticated;

create or replace function public.loja_redefinir_senha(uid uuid) returns void
language plpgsql security definer set search_path = public, extensions
as $$
begin
  if public.loja_papel() is distinct from 'admin' then raise exception 'sem permissao'; end if;
  if uid = auth.uid() then raise exception 'use a troca de senha normal'; end if;
  if not exists (select 1 from public.loja_equipe where user_id = uid) then raise exception 'usuario nao e da equipe'; end if;
  update auth.users set encrypted_password = extensions.crypt('123456', extensions.gen_salt('bf')), updated_at = now() where id = uid;
  update public.loja_equipe set troca_senha = true where user_id = uid;
end $$;
revoke all on function public.loja_redefinir_senha(uuid) from public, anon;
grant execute on function public.loja_redefinir_senha(uuid) to authenticated;
-- 12) Login único do balcão + "quem fez" escolhido em cada tarefa (dez/2026)
alter table public.loja_equipe drop constraint if exists loja_equipe_papel_ok;
alter table public.loja_equipe add constraint loja_equipe_papel_ok check (papel in ('admin','dona','vendedora','loja'));
do $$
declare t text;
begin
  foreach t in array array['loja_vendas','loja_condicionais','loja_lancamentos','loja_envelopes','loja_contas','loja_modelos','loja_clientes'] loop
    execute format('alter table public.%I add column if not exists quem text not null default ''''', t);
  end loop;
end $$;
-- O histórico usa a pessoa escolhida na tela ("Nome|marca"), quando ela mudou nesta alteração.
create or replace function public.loja_registra() returns trigger
language plpgsql security definer set search_path = public
as $$
declare a jsonb; d jsonb; idv text; q text; eu text; pp text;
begin
  if tg_op <> 'INSERT' then a := to_jsonb(old) - 'alterado_em' - 'alterado_por'; end if;
  if tg_op <> 'DELETE' then d := to_jsonb(new) - 'alterado_em' - 'alterado_por'; end if;
  if tg_op = 'UPDATE' and a - 'quem' = d - 'quem' then return null; end if;
  idv := coalesce(d, a) ->> case when tg_table_name = 'loja_cores_extra' then 'nome' else 'id' end;
  select nome, papel into eu, pp from public.loja_equipe where user_id = auth.uid();
  if tg_op = 'INSERT' then q := d->>'quem';
  elsif tg_op = 'UPDATE' and (d->>'quem') is distinct from (a->>'quem') then q := d->>'quem';
  elsif tg_op = 'DELETE' then q := null;
  end if;
  q := nullif(split_part(coalesce(q,''), '|', 1), '');
  insert into public.loja_historico (user_id, quem, tabela, acao, item_id, antes, depois)
  values (auth.uid(), case when q is null then eu when pp = 'loja' then q || ' (balcão)' else q end,
          tg_table_name, lower(tg_op), idv, a - 'quem', d - 'quem');
  return null;
end $$;
-- 13) Pessoas que aparecem em "quem está fazendo" (independe de login)
create table if not exists public.loja_pessoas (nome text primary key, ativo boolean not null default true, ordem int not null default 0);
alter table public.loja_pessoas enable row level security;
revoke all on table public.loja_pessoas from anon;
grant select on table public.loja_pessoas to authenticated;
drop policy if exists loja_equipe_ler on public.loja_pessoas;
create policy loja_equipe_ler on public.loja_pessoas for select to authenticated using (public.loja_sou_da_equipe());
insert into public.loja_pessoas (nome, ordem) values ('Inez',1),('Caroline',2),('Fabiana',3) on conflict do nothing;
create or replace function public.loja_equipe_nomes() returns setof text
language sql stable security definer set search_path = public
as $$ select nome from public.loja_pessoas where public.loja_sou_da_equipe() and ativo order by ordem, nome $$;
-- 14) Desconto da venda e contagens de turno do caixa (29/12/2026)
alter table public.loja_vendas add column if not exists desconto numeric not null default 0;
alter table public.loja_envelopes add column if not exists contagens jsonb not null default '[]'::jsonb;
