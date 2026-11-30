# Configuração do Supabase — ioió

## 1. Banco
No projeto dgowdzepbokvpqpfqwpm (URL fornecida pelo responsável), abra SQL Editor > New query.
Use a URL real: https://dgowdzepbokvpqpfqwpm.supabase.co.
Copie o conteúdo inteiro de 01_schema.sql e execute.
Não é necessário adicionar senha ou API key ao SQL.

Cria ioio_products, ioio_admins, atualização de updated_at e o bucket ioio-products.
Preço é armazenado em centavos (R$ 59,90 = 5990).
Produtos novos ficam em rascunho e não aparecem para visitantes.
Somente administradores autorizados podem alterar produtos ou fotos.
Fotos no bucket são públicas, mesmo se a peça ainda estiver em rascunho.
O script não cria pedidos nem reservas automáticas; o carrinho é uma seleção
para consulta no WhatsApp, com disponibilidade revalidada antes de abrir a conversa.

## 2. Administrador
Em Authentication > Users, crie o usuário da loja com e-mail e senha.
Não publique a senha no GitHub e não envie a senha pelo chat.
Copie 02_authorize_admin.sql para outra consulta, substitua somente o e-mail
marcado e execute. Criar um usuário não concede acesso administrativo sozinho.
Usuários comuns não podem editar ioio_admins ou promover a própria conta.

## 3. Validação
- Table Editor: confirme as duas tabelas e RLS habilitado.
- Storage: confirme bucket ioio-products, público, limite 5 MiB, JPEG/PNG/WebP.
- Sem login: apenas produtos publicados podem ser lidos; escrita deve ser negada.
- Com usuário comum: escrita e promoção para admin devem ser negadas.
- Com admin: cadastro e edição de produtos e fotos devem funcionar.
- Disponível exige estoque positivo. Reservado/vendido exige estoque zero.
- Depois da integração: testar cadastro, publicação, filtros e carrinho em outro navegador.

## Integração
Painel em ../admin.html e vitrine em ../index.html, conectados por config.js.
O responsável confirmou a execução do schema e a autorização do administrador.
O acesso anônimo ao catálogo foi verificado. Valide login, cadastro e upload
com o administrador usando sua senha localmente.
A chave publishable identifica a aplicação; não substitui as regras de acesso.
Nunca usar secret key ou service_role no frontend.


## 4. Pedidos e reservas
Execute o arquivo inteiro 03_orders.sql no SQL Editor. Não reaplique o script de
administrador para ativar esta etapa. Atualize o painel e abra a aba Pedidos.
As tabelas ioio_orders e ioio_order_items são privadas e as alterações acontecem
pelas funções ioio_create_order e ioio_transition_order. Somente administradores
autorizados podem executá-las. Não é necessário trocar a chave pública.

O script foi testado em PostgreSQL local via PGlite. A aplicação no Supabase
ainda depende da execução pelo responsável e da validação no painel real.
