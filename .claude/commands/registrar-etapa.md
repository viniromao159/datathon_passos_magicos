---
description: Cria a entrada do diário de bordo da etapa que acabou de ser feita
argument-hint: [autor] [tema curto]
---

Crie uma entrada de diário em `docs/diario/` sobre o trabalho feito nesta conversa.

Argumentos recebidos: $ARGUMENTS (autor e tema). Se faltar o autor, pergunte.

Nome do arquivo: `docs/diario/AAAA-MM-DD_autor_tema.md` (data de hoje, sem acento, snake_case).

Use exatamente este modelo:

```markdown
# <Tema da etapa>

- **Data:** AAAA-MM-DD
- **Autor(es):** <nome>
- **Etapa CRISP-DM:** Entendimento do negócio | Entendimento dos dados | Preparação | Modelagem/Análise | Avaliação | Implantação
- **Arquivos alterados:** <lista com caminho>

## Objetivo
<1 a 3 frases: o que se queria resolver>

## O que foi feito
<passos numerados, em linguagem simples, na ordem em que um colega repetiria>

## Decisões e justificativas
<cada decisão com o motivo. Se for nova, também adicionar em docs/decisoes.md com número Dxx>

## Resultados
<números e achados. Cada número com a consulta ou o arquivo .sql de origem>

## Problemas e limitações
<o que deu errado, o que ficou sem resposta, o que os dados não permitem afirmar>

## Próximos passos
<lista curta>
```

Regras:
- Escreva só o que realmente aconteceu nesta conversa. Não invente resultados.
- Se uma seção não se aplicar, escreva "Não se aplica".
- Se houver decisão nova, adicione a linha em `docs/decisoes.md`
  (colunas: ID | Data | Decisão | Motivo | Alternativas consideradas | Autor).
- No fim, mostre o caminho do arquivo criado.
