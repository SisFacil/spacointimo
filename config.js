// Configuração do Controle da Loja.
// Preencha com os dados do seu projeto Supabase (Project Settings > API).
// A "anon public key" pode ficar aqui: ela é feita para ficar no site, e o banco
// só libera os dados para quem fizer login e estiver na tabela "equipe".
// NUNCA coloque aqui a "service_role key" nem a senha do banco.
// Com os dois campos vazios, o sistema abre em "modo demonstração", guardando os
// dados só neste navegador.
window.LOJA_CFG = {
  url: 'https://qgvdfohymgkuqjfowsqt.supabase.co',
  key: 'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InFndmRmb2h5bWdrdXFqZm93c3F0Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY4NTU4NjUsImV4cCI6MjExMjQzMTg2NX0.J_FdTa7LY1jUUaUB0A52TncC9LshO62QoEWwZmnMsXk',
  // true = modo apresentação: entra só com o nome, sem senha.
  // Use só com dados de teste. Para usar de verdade, troque para false
  // e rode a parte "FECHAR" do arquivo supabase-apresentacao.sql.
  semSenha: false
};
