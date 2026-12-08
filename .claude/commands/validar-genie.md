---
description: Registra o teste de uma pergunta no Genie comparando com o SQL de referência
argument-hint: [número da pergunta] [texto da pergunta]
---

Vamos registrar a validação de uma pergunta feita ao Genie. Pergunta: $ARGUMENTS

Passos:
1. Se ainda não existir, escreva o **SQL de referência** em `genie/sql_referencia/pNN_tema.sql`,
   com comentário no topo explicando a lógica. Use só as tabelas da camada gold.
2. Peça ao usuário para colar: (a) a resposta do Genie, (b) o SQL que o Genie gerou
   (botão "Show code"), (c) o resultado do SQL de referência.
3. Compare os dois resultados e classifique:
   - **Correta**: mesmo resultado.
   - **Parcial**: resultado próximo, mas com filtro, agregação ou recorte diferente.
   - **Incorreta**: resultado diferente ou interpretação errada.
   - **Não respondível**: os dados não permitem responder com segurança.
4. Explique a causa da divergência em linguagem simples (ex.: "o Genie contou linhas em vez de
   alunos distintos").
5. Proponha o ajuste (instrução, sinônimo, exemplo de SQL ou comentário de coluna) e atualize
   `genie/instrucoes_genie.md` se o usuário aprovar.
6. Acrescente uma linha em `docs/genie_validacao.md`:

| Nº | Pergunta | Resultado Genie | Resultado SQL ref. | Classificação | Causa da divergência | Ajuste feito | Reteste após ajuste |
|---|---|---|---|---|---|---|---|

Não invente a resposta do Genie: sem o texto colado pelo usuário, o registro fica pendente.
