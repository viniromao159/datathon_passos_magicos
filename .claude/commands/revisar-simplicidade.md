---
description: Revisa um notebook ou arquivo e sugere como deixá-lo mais simples e reprodutível
argument-hint: [caminho do arquivo]
---

Revise o arquivo $ARGUMENTS segundo a seção 1 do `.claude/CLAUDE.md`.

Responda com uma lista curta, nesta ordem:
1. **Um colega entenderia?** Sim/Não, e o trecho mais difícil de entender.
2. **Roda do zero?** Dependências escondidas, caminhos fixos, ordem de execução, tabelas que
   precisam existir antes.
3. **Dá para simplificar?** Trechos em Python que poderiam ser SQL, funções ou abstrações que
   podem virar código linear, bibliotecas extras.
4. **Está documentado?** Célula de cabeçalho (Objetivo, Entradas, Saídas, Como rodar),
   comentários por célula, decisão registrada em `docs/decisoes.md`.

Não reescreva o arquivo sem o usuário pedir. Mostre só os trechos sugeridos.
