---
description: Monta ou atualiza o relatório acadêmico a partir do diário, decisões e validações
argument-hint: [seção opcional, ex.: metodologia]
---

Atualize `docs/relatorio_academico.md` usando **somente** o conteúdo de:
`docs/diario/*.md`, `docs/decisoes.md`, `docs/qualidade.md`, `docs/genie_validacao.md`,
`docs/dicionario_gold.md` e os arquivos `.sql` citados neles.

Seção pedida: $ARGUMENTS (se vazio, atualize todas).

Estrutura do relatório (não mude a ordem):
1. Resumo
2. Introdução (contexto da Passos Mágicos e objetivo)
3. Base de dados (origem, anos, variáveis, indicadores)
4. Metodologia (CRISP-DM: arquitetura bronze/silver/gold, tratamentos, regras de negócio)
5. Qualidade dos dados (checagens e resultados)
6. Resultados por pergunta de negócio (Q1 a Q11)
7. Genie: configuração, perguntas sugeridas e validação
8. Discussão e recomendações
9. Limitações
10. Reprodutibilidade (como rodar do zero)
11. Referências
Apêndice A: Registro de decisões · Apêndice B: Dicionário da camada gold

Regras:
- Não acrescente fatos ou números que não estejam nas fontes acima. Se faltar algo, deixe
  `[PENDENTE: o que falta]`.
- Escrita acadêmica, mas simples: terceira pessoa, frases curtas, termos técnicos explicados.
- Ao citar um número, indique o arquivo `.sql` de origem entre parênteses.
- Ao final, liste as seções que ainda têm `[PENDENTE]`.
