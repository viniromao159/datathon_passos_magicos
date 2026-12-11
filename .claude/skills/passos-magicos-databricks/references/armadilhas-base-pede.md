# Armadilhas da base PEDE

Fonte: `BASE DE DADOS PEDE - DATATHON.xlsx` (abas PEDE2022 a PEDE2025), `Dicionário Dados Datathon.pdf`
e `PEDE_ Pontos importantes - 2025.pdf`. A coluna "Onde" indica se o repositório já trata o ponto.

## Já tratadas na bronze/silver

| Ponto | Anos | Onde |
|---|---|---|
| Nomes de coluna com espaço, acento e duplicata | todos | D13 (bronze) |
| Colunas duplicadas `Destaque IPV` (2023) e `Ativo/ Inativo` (2024) | 2023, 2024 | D04 |
| Fase: número (2022), `ALFA`/`FASE n` (2023), fase+turma `1A`/`10M` (2024–25) | todos | D05 (`fase_num`, ALFA = 0) |
| `INCLUIR` no INDE e na Pedra (38 linhas) | 2024 | D06, D11 → NULL |
| Indicadores pouco acima de 10 (IAA 10,002; IPV 10,01) | 2024, 2023 | D06 (mantidos; registrar em `docs/qualidade.md`) |
| Colunas vazias, `Ativo/Inativo` sempre "Cursando" | 2023–25 | D07 |
| Idade gravada como data do Excel (`1900-01-08` = 8) | 2023 | D08 |
| Data de nascimento em dois formatos; 2022 só tem o ano | 2022, 2023 | D09 |
| INDE/Pedra históricos repetidos nas abas seguintes | 2023–25 | D10 (cada ano usa a própria aba) |
| `Menina/Menino` × `Feminino/Masculino`; `Agata` sem acento | 2022, 2024–25 | D11 |
| IPP não existe | 2022 | NULL |
| `Atingiu PV`, `Indicado` só preenchidos | 2022 | D07 (NULL nos demais anos) |
3. **RA de 2025 × anos anteriores: verificar antes de qualquer análise longitudinal.**


## Pendentes (precisam de decisão do grupo)

1. **Equivalência de fases 2024 × 2025 (D03).** Tabela oficial do documento de 2025:
   Alfa G0/G1 e G2/G3 → Alfa e Fase 1; F1→F2; F2→F3; F3→F4; F4→F5; F5→F6 e F7; F6→F8 e F9;
   F7→F10; F7 turma 7E→F11 (Casa Mágica); F8→F12 (Universitários); F9→F13 (Formados).
   A correspondência é de 1 para 2 em alguns casos: o grupo precisa decidir o sentido da conversão.
2. **Limites das faixas de Pedra (D02).** O dicionário (até 2024) usa Quartzo 2,405–5,506;
   Ágata 5,506–6,868; Ametista 6,868–8,230; Topázio 8,230–9,294. O documento de 2025 mostra outra
   escala (2,7 / 6,2 / 7,4 / 8,5 / 9,8). Como D10 usa a Pedra da base, isso só importa se alguém
   recalcular a Pedra.


## Outros pontos de atenção na análise

- **Fórmula do INDE varia por fase em 2025:** Casa Mágica (Fase 11) usa ITP e OE, sem IAN;
  Fase 12 tem outra ponderação. ITP e OE não existem como colunas (limitação).
- **Faixas de defasagem coerentes com o IAN da base:** defasagem ≥ 0 → IAN 10; −1 e −2 → IAN 5;
  ≤ −3 → IAN 2,5 (conferir com `SELECT defasagem, ian, COUNT(*) ... GROUP BY ALL`).
- **Alunos sem avaliação:** IDA nulo em 77 linhas de 2023 e 101 de 2024 (inclui fases 8–9,
  universitários). Filtrar nulos nas médias e informar o n.
- **Viés de sobrevivência:** quem está em fases e Pedras altas é quem permaneceu no programa
  (pergunta 10).
