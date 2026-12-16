-- MODO APRESENTAÇÃO (sem senha)
-- Rode DEPOIS do supabase.sql.
-- Enquanto estiver aberto, qualquer pessoa que tiver o endereço do site consegue ver e
-- alterar os dados. Use só com dados de teste: nada de clientes reais.

-- ABRIR (rode este bloco para a apresentação):
do $$
declare t text;
begin
  foreach t in array array['loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores'] loop
    execute format('grant select, insert, update, delete on table public.%I to anon', t);
    execute format('drop policy if exists loja_apresentacao on public.%I', t);
    execute format('create policy loja_apresentacao on public.%I for all to anon using (true) with check (true)', t);
  end loop;
end $$;

-- FECHAR (quando for usar de verdade, com login e senha):
-- 1) Apague os dados de teste no próprio sistema ("Apagar só os exemplos") ou no Table Editor.
-- 2) Tire os dois tracinhos do começo de cada linha abaixo e rode:
-- do $$
-- declare t text;
-- begin
--   foreach t in array array['loja_modelos','loja_cores_extra','loja_clientes','loja_vendas','loja_condicionais','loja_lancamentos','loja_fornecedores'] loop
--     execute format('drop policy if exists loja_apresentacao on public.%I', t);
--     execute format('revoke all on table public.%I from anon', t);
--   end loop;
-- end $$;
-- 3) No site/config.js, troque semSenha: true por semSenha: false.
