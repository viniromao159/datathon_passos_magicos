---
name: passos-magicos-databricks
description: Regras para escrever ou revisar código que roda no Databricks Free Edition neste repositório (notebooks bronze, silver, gold, análises e SQL de referência do Genie) da base PEDE 2022-2025. Use sempre que for criar ou alterar notebook, SQL ou tabela do projeto, mesmo que o pedido não cite "Databricks".
---

# Código Databricks (Free Edition) — Datathon Passos Mágicos

**O `.claude/CLAUDE.md` do repositório manda.** Esta skill só junta o que é específico do
Databricks Free Edition e da base PEDE. Se algo aqui conflitar com o CLAUDE.md ou com
`docs/decisoes.md`, siga o CLAUDE.md e as decisões, e avise o usuário do conflito.

## 1. Antes de escrever código

1. Leia `docs/decisoes.md`. As decisões D01 a D13 já resolvem a ingestão e a padronização.
   Não refaça nem contradiga uma decisão registrada sem perguntar.
2. Leia `references/armadilhas-base-pede.md` (o que a base tem de estranho e onde já foi tratado).
3. Leia `references/regras-free-edition.md` (o que não roda no ambiente).

## 2. O que já existe no repositório

| Camada | Notebook | Tabela |
|---|---|---|
| bronze | `notebooks/01_bronze/01_ingestao_bronze.py` | `workspace.bronze.pede_2022` … `pede_2025` (tudo STRING, D13) |
| silver | `notebooks/02_silver/02_tratamento_silver.sql` | `workspace.silver.aluno_ano` (1 linha por `ra` por `ano`) |
| gold | `notebooks/03_gold/` | a construir — nomes seguem o CLAUDE.md |

Colunas da silver: `ano, ra, nome, fase_original, fase_num, turma, fase_ideal, defasagem,
data_nasc, ano_nasc, idade, genero, ano_ingresso, instituicao_ensino, escola, inde, pedra, ian,
ida, ieg, iaa, ips, ipp, ipv, nota_mat, nota_por, nota_ing, n_av, atingiu_pv, indicado`.
Confirme com `DESCRIBE workspace.silver.aluno_ano` antes de usar.

## 3. Regras de código (complementam o CLAUDE.md)

- Catálogo `workspace`, schemas `bronze`, `silver`, `gold`; sempre nome de 3 partes
  (`workspace.gold.tabela`).
- Notebook em formato fonte (`-- Databricks notebook source`, células separadas por
  `-- COMMAND ----------`), primeira célula com Objetivo, Entradas, Saídas, Como rodar.
- Idempotente: `CREATE OR REPLACE TABLE` / `CREATE SCHEMA IF NOT EXISTS`. Nunca DROP, DELETE ou
  TRUNCATE na bronze.
- Comparar fases entre anos só com a tabela de equivalência da decisão D03 (gold). `fase_num`
  sozinho só vale dentro do mesmo ano.
- Use o INDE e a Pedra da base; não recalcule (D10). Limites das faixas de Pedra: decisão D02.
- Toda tabela e coluna da gold com `COMMENT`: o Genie usa os comentários para escolher colunas.
  Escreva o significado e a limitação ("NULL em 2022", "comparar anos por X").
- Médias sobre a linha do aluno, sempre com o `n` ao lado (`COUNT(coluna)`), nunca média de médias.
- Ao final de cada notebook, células de conferência com o valor esperado escrito no comentário
  (como na silver: 860 / 1014 / 1156 / 1062).
- Todo número citado em análise vem de uma consulta salva em `notebooks/04_analises/` ou
  `genie/sql_referencia/`.

## 4. Como rodar

Commit na branch → *Pull* no Git folder do workspace Databricks → rodar o notebook (Run all).
A CLI (`databricks`) é opcional; se for usá-la, carregue `databricks-core`.

## 5. Skills oficiais da Databricks para cada tarefa

| Tarefa | Skill |
|---|---|
| Sintaxe e boas práticas de SQL no Databricks | `databricks-dbsql` |
| Schemas, volumes, COMMENT, perfil de dados | `databricks-unity-catalog` |
| Métricas governadas para Genie e dashboard (se o grupo optar por metric views) | `databricks-metric-views` |
| Configurar o Genie, instruções, perguntas de exemplo, benchmarks | `databricks-genie-agents` |
| AI/BI Dashboard | `databricks-aibi-dashboards` |
| CLI, autenticação | `databricks-core` |
| Rodar job serverless pela CLI | `databricks-execution-compute`, `databricks-serverless` |
| Tema não coberto | `databricks-docs` |

As skills oficiais assumem um ambiente completo e às vezes sugerem Python, SDK ou bundles.
Aqui vale o CLAUDE.md: SQL primeiro, código linear, nada de bibliotecas extras.
