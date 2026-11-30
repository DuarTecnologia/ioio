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
link do WhatsApp; o visitante confirma o envio lá. A conversa não registra um pedido nem reserva estoque automaticamente. Após o atendimento,
a loja registra o pedido na aba Pedidos e usa as ações de reserva e venda.
Frete e pagamento continuam sendo combinados com a loja.

## Fotos

`ioio-products` é público, inclusive para imagens de rascunhos. Envie somente fotos
de produtos. Remover a foto do formulário ou excluir uma peça não apaga o arquivo
já salvo no bucket, para não quebrar referências de outras peças. Arquivos sem uso
podem ser removidos manualmente no Supabase Storage.

## Desenvolvimento e publicação

É um site estático com módulos JS, sem build. Sirva por HTTP para testar; não abra
via `file://`. No GitHub Pages, use a branch `main` e a pasta raiz. Todos os arquivos
HTML, JS e CSS precisam estar publicados juntos. Não é mais um HTML autossuficiente.

Requer Node 20+ para `npm test` (testes de interface lógica, sem dependências).
Para os testes de banco PostgreSQL local: `npm install` e `npm run test:db`.
A dependência PGlite é apenas de desenvolvimento; não é carregada no site.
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


## Gestão de pedidos

**Ativação:** execute [supabase/03_orders.sql](supabase/03_orders.sql) no SQL Editor
do projeto já configurado. A instalação não movimenta o estoque existente.
Sem a migração, o Acervo continua funcionando; a aba Pedidos mostra como ativá-la.

1. Em Administração > Pedidos > Novo pedido, preencha nome, telefone opcional e peças.
2. Salve o pedido pendente. O banco registra os preços atuais; preços do navegador
   não são aceitos como fonte de verdade. O pedido ainda não retira estoque.
3. Reservar unidades retira o saldo do estoque disponível, em uma transação.
4. Confirmar venda de uma reserva não retira novamente. Também é possível confirmar
   diretamente um pedido pendente, descontando uma única vez.
5. Cancelar pendente não altera saldo. Cancelar reservado devolve as unidades uma vez.
6. Vendidos e cancelados são finais. Devolução de venda concluída não faz parte deste fluxo.

O estoque mostrado no Acervo é o **disponível**, já descontadas as reservas.
Não desconte novamente esse saldo manualmente ao vender um pedido. Se quiser
separar unidades, use um pedido reservado em vez de marcar toda a peça como Reservada.
Com saldo zero, a peça fica Reservada enquanto há outra reserva aberta; depois
da última venda, fica Vendida. Os campos de publicação continuam sendo respeitados.

Os pedidos e contatos são privados: apenas administradores autorizados leem.
A API não permite editar diretamente as tabelas de pedidos. As funções verificam
a associação do usuário, bloqueiam as linhas de estoque em ordem consistente e
revertem a operação inteira se faltar uma peça. Ações repetidas não duplicam a baixa.
Os testes locais cobrem permissões, falhas e transições; concorrência entre múltiplas
conexões em produção deve ser validada após instalar a migração.
Produtos associados a pedidos não podem ser excluídos, para preservar o histórico.
Oculte esses produtos na vitrine quando necessário. Fotos permanecem no Storage.

A listagem carrega 50 pedidos por vez. Busca e filtros consideram os carregados;
use Carregar mais pedidos para acessar os anteriores. Totais não incluem frete.

Valide após instalar: pendente (estoque igual), reserva parcial, venda de reserva
(sem segunda baixa), cancelamento de reserva (reposição), falta de estoque e
usuário não administrador. Os testes usam dados fictícios exclusivamente no banco
local e não cadastram clientes ou pedidos de teste no Supabase de produção.


## Resumo de vendas

Em Administração > Resumo, escolha Hoje, Mês atual ou datas personalizadas e
clique em Atualizar resumo. Não é necessário instalar uma nova migração: o resumo
utiliza as tabelas de pedidos existentes e as permissões do administrador.

- Vendas: somente pedidos Vendidos, filtrados pela data de confirmação
  (completed_at), no fuso America/Sao_Paulo. A data final inclui o dia inteiro.
- Valor das vendas: soma dos totais registrados nos pedidos. Não representa
  pagamento recebido, faturamento fiscal, lucro ou saldo em caixa. Não inclui frete.
- Unidades vendidas: soma das quantidades; valor médio: total dividido pelos pedidos.
- Mais vendidos: até dez peças por unidades, com desempate pelo valor vendido.
  Usa IDs dos produtos e os preços históricos dos itens, não o preço atual da vitrine.
- Reservas abertas e estoque disponível: situação atual de todos os períodos.
  Disponível inclui peças ocultas com saldo positivo e não inclui rascunhos.

O resumo busca todas as páginas necessárias, sem se limitar aos 50 pedidos
carregados na aba Pedidos. As consultas leem somente campos necessários, sem
trazer nomes ou contatos de clientes. Há horário da última consulta; use Atualizar
após movimentações de pedidos ou estoque. Os números são consultas operacionais,
não um fechamento contábil; movimentações durante a consulta podem exigir atualização.

Os testes do resumo verificam virada de dia em UTC/São Paulo, último dia do
período, datas inválidas, preços históricos, situações excluídas, reservas e estoque
atuais, relatório vazio, mais de uma página e falhas de leitura.


## Recebimentos e saldo a receber

**Ativação:** execute [supabase/04_payments.sql](supabase/04_payments.sql) no SQL Editor.
A migração não altera estoque, pedidos ou recebimentos antigos. Vendas existentes
começam sem recebimentos registrados; informe os valores reais manualmente.

- Abra um pedido **Vendido** e use Registrar recebimento. Informe valor, forma
  (Pix, dinheiro ou cartão), data e observação opcional. O registro pode ser parcial.
- O saldo e as situações Não pago, Parcialmente pago e Pago são calculados a partir
  dos lançamentos válidos. O banco impede valor acima do saldo, datas futuras e
  duplicação da mesma requisição. O status da venda permanece separado do pagamento.
- Esta versão registra pagamentos somente depois de confirmar a venda. Não aceita
  sinal financeiro em pedidos pendentes/reservados. Isso mantém o cancelamento das
  reservas separado de dinheiro recebido, enquanto não existe fluxo de devolução.
- Corrigir lançamento é para registro feito por engano: exige motivo, preserva
  o histórico e reabre o saldo. Não é estorno bancário ou devolução ao cliente.
- O site não efetua cobranças ou transferências, não consulta extratos nem confirma
  recebimentos automaticamente. Cartão registra o valor bruto, sem cálculo de taxas
  ou conciliação dos repasses. Frete, lucro, custos e devoluções ficam fora desta etapa.
- Não há baixa adicional no estoque ao registrar ou corrigir recebimentos.

No Resumo, Recebimentos registrados no período usa a data informada no lançamento
(received_on), com os mesmos filtros de data. Pix, dinheiro e cartão aparecem
separados. A receber é o saldo atual de todas as vendas confirmadas, abatidos todos
os recebimentos válidos, independentemente do período selecionado. Os valores
não representam saldo bancário ou lucro. Anular um registro incorreto também
corrige os totais históricos correspondentes à data desse registro.

Os registros financeiros são privados: leitura apenas para administradores e
escrita somente pelas funções ioio_record_payment e ioio_void_payment. As funções
validam o administrador e bloqueiam a linha do pedido antes de calcular o saldo.
Tentar registrar dois recebimentos acima do total resulta em erro, sem gravação
parcial. O UUID de cada lançamento evita duplicações por repetição da requisição.

Validação após instalar: venda de R$ 200,00; registrar R$ 50,00 via Pix (saldo
R$ 150,00, Parcialmente pago), depois R$ 150,00 via dinheiro (saldo zero, Pago).
Confira que o estoque permaneceu igual antes/depois desses lançamentos. Corrigir
um registro incorreto deve manter a venda e recalcular o saldo, com motivo visível.
Os testes de banco usam PostgreSQL local/PGlite; validação autenticada na instância
real fica pendente até o responsável instalar a migração e usar o painel.


## Exportação para Excel

Em Administração > Resumo, escolha o período e clique em Gerar Excel do período.
Depois toque em Baixar Excel (.xlsx). O link permanece disponível para o download
no celular e computador. Alterar o período ou sair do painel remove o link anterior.
Não é necessário executar novo SQL ou conceder novas permissões.

O arquivo é produzido localmente no navegador, sem enviar os dados a um serviço
externo. A leitura continua restrita ao administrador autenticado. Nomes e contatos
incluídos no arquivo devem ser guardados pela loja. A exportação não altera estoque,
pedidos nem recebimentos e não gera cópia automática fora do dispositivo.

Abas:
- Resumo: critérios de datas, valor vendido, recebimentos válidos e saldo atual.
- Pedidos: pedidos criados no período, em qualquer situação.
- Vendas: pedidos com venda confirmada no período, mesmo criados anteriormente.
- Itens: peças dos pedidos presentes nas duas abas, com indicação do recorte.
- Recebimentos: lançamentos pela data de recebimento, incluindo anulados para auditoria.
  A coluna Valor válido é zero nos anulados e permite totalizar os registros ativos.
- A receber: saldo atual de todas as vendas, independentemente do período.

Recebido acumulado e Saldo atual são posições no momento da consulta, não saldos
históricos do último dia selecionado. Vendas e recebimentos usam datas diferentes,
conforme indicado no arquivo. O horário de referência é São Paulo. As consultas
buscam todas as páginas necessárias, não somente as linhas carregadas na tela.
Os valores não incluem frete, custos, lucro, taxas ou conciliação bancária.

O XLSX utiliza OOXML e ZIP sem compressão, sem dependência de CDN. Valores monetários
são números com formato em reais. Telefones e nomes ficam como texto, preservando
zeros e impedindo que um nome iniciado com = seja interpretado como fórmula. Abas
têm cabeçalhos destacados, filtros (exceto Resumo) e a primeira linha congelada.
Os limites de precisão numérica, tamanho de textos e linhas do Excel são validados.
Testes verificam paginação, recortes, anulados, células numéricas e texto literal;
um arquivo de teste também foi reaberto por leitor XLSX independente (openpyxl).
