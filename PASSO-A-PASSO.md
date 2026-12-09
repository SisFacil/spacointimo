# Controle da Loja: como colocar online

São 4 partes: banco de dados, usuários, chaves e colocar o site no ar.
Leva uns 20 minutos.

## Arquivos

- `site/index.html`: o sistema.
- `site/config.js`: onde ficam o endereço e a chave pública do Supabase.
- `supabase.sql`: cria as tabelas e as regras de segurança.

## 1. Criar o banco no Supabase

1. Entre em https://supabase.com com a mesma conta do projeto da prótese.
2. Clique em **New project**.
   - Nome: `controle-loja`
   - Região: **South America (São Paulo)**
   - Crie uma senha forte para o banco e guarde num lugar seguro. O sistema não usa essa senha.
3. Espere o projeto ficar pronto (1 a 2 minutos).
4. No menu da esquerda, abra **SQL Editor** e clique em **New query**.
5. Cole todo o conteúdo do arquivo `supabase.sql` e clique em **Run**.
   Deve aparecer "Success".

## 2. Criar os usuários da loja

1. Abra **Authentication > Sign In / Providers** e **desligue** a opção
   "Allow new users to sign up". Assim ninguém cria conta sozinho.
2. Abra **Authentication > Users > Add user > Create new user**.
   - Coloque o e-mail e uma senha para sua mãe.
   - Marque "Auto Confirm User".
3. Volte ao **SQL Editor** e rode, trocando o e-mail e o nome:

   ```sql
   insert into public.loja_equipe (user_id, nome)
   select id, 'Mãe' from auth.users where email = 'email-da-sua-mae@exemplo.com'
   on conflict (user_id) do nothing;
   ```

4. Repita para você e para quem mais for usar.
   Quem não estiver na tabela `loja_equipe` consegue fazer login, mas não vê nenhum dado.

## 3. Pegar as chaves

1. Abra **Project Settings > API** (ou **Data API**).
2. Copie:
   - **Project URL**, algo como `https://abcdxyz.supabase.co`
   - **anon public** key, um texto longo que começa com `eyJ`
3. Abra o `site/config.js` e cole os dois entre as aspas:

   ```js
   window.LOJA_CFG = {
     url: 'https://abcdxyz.supabase.co',
     key: 'eyJ...'
   };
   ```

   A chave **anon public** pode ficar no site: sem login e sem estar na equipe, ela não
   abre nada. **Nunca** use a chave **service_role**.

## 4. Colocar o site no ar

**Opção mais simples: Netlify Drop**

1. Entre em https://app.netlify.com/drop (crie a conta grátis se pedir).
2. Arraste a pasta `site` inteira para a página. Só ela: o resto não vai para o ar.
3. Pronto: aparece um endereço como `https://nome-qualquer.netlify.app`.
   Em "Site configuration" dá para trocar o nome do endereço.
4. Para atualizar depois, entre no site no Netlify, abra **Deploys** e arraste a pasta de novo.

**Opção com atualização automática: GitHub**

Se você conectar o GitHub ao Claude, o Claude consegue enviar as atualizações direto,
sem você arrastar arquivos.

## Depois de no ar

- Abra o endereço no computador da loja e entre com o e-mail e a senha da sua mãe.
- No canto de cima aparece **"Tudo salvo"**. Se aparecer **"Sem conexão"**, o sistema
  guarda e tenta de novo sozinho. Não feche a página enquanto isso aparecer.
- O sistema começa vazio. Na tela inicial dá para **carregar dados de exemplo** e depois
  **apagar só os exemplos**.

## Dados de clientes

Por enquanto o cadastro pede só **nome completo, endereço e observação**.
Telefone, CPF e aniversário já estão previstos no sistema, mas desligados.
Para ligar um deles depois, basta mudar uma linha no código (`ativo:false` para
`ativo:true`). O Claude faz isso quando vocês decidirem.

## Cópias de segurança

No plano gratuito, o Supabase não garante cópias automáticas.
Até termos a cópia automática no próprio sistema, faça de vez em quando:
**Table Editor**, abra cada tabela, **Export > Export to CSV**, e guarde os arquivos.
