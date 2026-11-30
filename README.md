# ioió Vintage

Vitrine com produtos do Supabase, favoritos e sacola de consulta por WhatsApp.
Painel em `admin.html`: login, cadastro/edição/exclusão, até dez fotos, preço,
medidas, categoria, estoque, destaque e publicação.

## Acesso

- Vitrine: https://duartecnologia.github.io/ioio/
- Administração: https://duartecnologia.github.io/ioio/admin.html
- Use o usuário criado em Supabase Authentication e autorizado em `ioio_admins`.
- A senha nunca deve ir para o repositório. `config.js` contém apenas URL e chave
  publishable públicas; RLS controla a leitura e a escrita.

## Primeira peça

1. Entre no painel e clique em Nova peça.
2. Preencha nome, categoria, preço, tamanho/medidas e conservação.
3. Envie fotos JPEG, PNG ou WebP de até 5 MiB cada (primeira foto é a capa).
4. Para vender: Disponível, estoque positivo e Publicar na vitrine.
5. Salve e abra a vitrine em outra aba. Recarregue para buscar atualizações.

Rascunho é oculto. Reservado/Vendido deve ter estoque zero. Essas peças podem
permanecer visíveis, mas não entram na sacola. O painel ajusta o estoque para zero
quando a situação passa para Reservado ou Vendido.

## Pedidos e estoque

A sacola persiste no navegador. Na finalização, o site relê disponibilidade,
quantidade e preço e solicita nova conferência se algo mudar. Depois prepara o
link do WhatsApp; o visitante confirma o envio lá. Não há cobrança, pedido salvo,
reserva automática nem garantia de estoque durante a conversa. Frete e pagamento
são combinados com a loja. O administrador precisa atualizar o estoque manualmente.

## Fotos

`ioio-products` é público, inclusive para imagens de rascunhos. Envie somente fotos
de produtos. Remover a foto do formulário ou excluir uma peça não apaga o arquivo
já salvo no bucket, para não quebrar referências de outras peças. Arquivos sem uso
podem ser removidos manualmente no Supabase Storage.

## Desenvolvimento e publicação

É um site estático com módulos JS, sem build. Sirva por HTTP para testar; não abra
via `file://`. No GitHub Pages, use a branch `main` e a pasta raiz. Todos os arquivos
HTML, JS e CSS precisam estar publicados juntos. Não é mais um HTML autossuficiente.

Requer Node 20+ somente para `npm test` (sem instalar dependências).
Scripts de banco e permissões: [supabase/README.md](supabase/README.md).
A sessão administrativa fica na aba (sessionStorage) e renova o token quando preciso.

## Validação de implantação

- Login com administrador e usuário comum: somente o autorizado edita.
- Criar uma peça em rascunho: não deve aparecer anonimamente.
- Publicar uma peça real: conferir fotos, preço e tamanho em outra aba.
- Sacola: adicionar/remover, alterar quantidade e conferir subtotal.
- Alterar preço/estoque no painel antes de finalizar: a sacola precisa avisar.
- Reservada/vendida não pode ser adicionada ou enviada como disponível.
- Em celular, conferir formulário, galeria, modais e botão de WhatsApp.

O banco foi consultado anonimamente com sucesso e estava sem produtos no momento
da implementação. Login real, escrita autenticada e upload precisam de validação
com o administrador, cuja senha não foi fornecida. Testes automatizados cobrem
moeda, segurança da renderização, reconciliação da sacola, sessão e requisições
usando respostas simuladas, sem gravar peças fictícias no banco.
