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
