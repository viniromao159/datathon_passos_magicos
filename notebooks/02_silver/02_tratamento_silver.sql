-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 02 — Tratamento silver
-- MAGIC
-- MAGIC **Objetivo:** juntar as 4 tabelas da bronze em uma única tabela com **1 linha por aluno por ano**,
-- MAGIC com os mesmos nomes de coluna e os mesmos tipos em todos os anos. A silver só padroniza:
-- MAGIC não recalcula nenhum indicador, não aplica a equivalência de fases 2024 × 2025 (D03) nem a
-- MAGIC convenção de limites das Pedras (D02). Essas duas ficam para a gold.
-- MAGIC
-- MAGIC **Entradas:**
-- MAGIC - `workspace.bronze.pede_2022`, `pede_2023`, `pede_2024`, `pede_2025`
-- MAGIC   (geradas pelo `01_bronze/01_ingestao_bronze.py`; todas as colunas como `STRING`).
-- MAGIC
-- MAGIC **Saídas:**
-- MAGIC - `workspace.silver.aluno_ano` (30 colunas, uma linha por `ra` por `ano`).
-- MAGIC - As visões `vw_silver_2022` a `vw_silver_2025` são **temporárias**: existem só durante a
-- MAGIC   execução do notebook e não ficam gravadas no catálogo.
-- MAGIC
-- MAGIC **Como rodar:**
-- MAGIC 1. Confirme que o notebook `01_ingestao_bronze` já foi rodado (as 4 tabelas bronze existem).
-- MAGIC 2. Rode o notebook inteiro (**Run all**). Pode rodar de novo: a tabela é recriada do zero.
-- MAGIC 3. Confira as 4 últimas células (conferência) e compare com o esperado escrito em cada uma.
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ### Decisões aplicadas (detalhe em `docs/decisoes.md`)
-- MAGIC
-- MAGIC | ID | Resumo |
-- MAGIC |---|---|
-- MAGIC | D04 | Colunas duplicadas `destaque_ipv_1` (2023) e `ativo_inativo_1` (2024) descartadas. |
-- MAGIC | D05 | `fase_num` = número da fase (`ALFA` = 0); texto original em `fase_original`; `turma` como veio. |
-- MAGIC | D06 | Texto → número com `TRY_CAST`, sem arredondar. Texto não numérico (ex.: `INCLUIR`) vira NULL. |
-- MAGIC | D07 | Vazio = NULL. Colunas vazias em 2023–2025 e `ativo_inativo` (sempre "Cursando") ficam fora. `atingiu_pv` e `indicado` ficam (só 2022 tem valor). |
-- MAGIC | D08 | Idade de 2023 gravada como data (`1900-01-08` = 8 anos) vira o número do dia. |
-- MAGIC | D09 | `data_nasc` lida nos dois formatos de 2023 (`6/17/2015` e `2015-12-03`); `ano_nasc` para todos os anos. |
-- MAGIC | D10 | Cada ano usa só o INDE e a Pedra da própria aba; colunas históricas (`pedra_20`, `inde_24`…) ficam fora. |
-- MAGIC | D11 | `genero`: Menina/Menino → Feminino/Masculino. `pedra`: Agata → Ágata, INCLUIR → NULL. |
-- MAGIC | D12 | Nomes dos avaliadores ficam fora; `n_av` (número de avaliações) fica. |
-- MAGIC
-- MAGIC ### Ordem das colunas (igual nas 4 visões, porque o `UNION ALL` junta por posição)
-- MAGIC
-- MAGIC `ano, ra, nome, fase_original, fase_num, turma, fase_ideal, defasagem, data_nasc, ano_nasc,
-- MAGIC idade, genero, ano_ingresso, instituicao_ensino, escola, inde, pedra, ian, ida, ieg, iaa, ips,
-- MAGIC ipp, ipv, nota_mat, nota_por, nota_ing, n_av, atingiu_pv, indicado`

-- COMMAND ----------

-- Célula 1: cria o schema da silver, se ainda não existir.
CREATE SCHEMA IF NOT EXISTS workspace.silver;

-- COMMAND ----------

-- Célula 2: padroniza o ano de 2022.
-- Particularidades de 2022: nome das notas é matem/portug/ingles, defasagem é "defas",
-- idade é "idade_22", só existe o ano de nascimento (sem data), não existe IPP nem escola.
CREATE OR REPLACE TEMPORARY VIEW vw_silver_2022 AS
SELECT
  2022                                                     AS ano,
  ra                                                       AS ra,
  nome                                                     AS nome,
  fase                                                     AS fase_original,
  -- D05: ALFA = 0, nos demais casos, pega os dígitos da fase
  CASE WHEN UPPER(TRIM(fase)) = 'ALFA' THEN 0
       ELSE TRY_CAST(REGEXP_EXTRACT(fase, '[0-9]+', 0) AS INT)
  END                                                      AS fase_num,
  turma                                                    AS turma,
  fase_ideal                                               AS fase_ideal,
  TRY_CAST(defas AS INT)                                   AS defasagem,
  CAST(NULL AS DATE)                                       AS data_nasc,      -- não existe em 2022
  TRY_CAST(ano_nasc AS INT)                                AS ano_nasc,
  TRY_CAST(idade_22 AS INT)                                AS idade,
  -- D11: 2022 usa Menina/Menino, os outros anos usam Feminino/Masculino
  CASE genero WHEN 'Menina' THEN 'Feminino'
              WHEN 'Menino' THEN 'Masculino'
              ELSE genero END                              AS genero,
  TRY_CAST(ano_ingresso AS INT)                            AS ano_ingresso,
  instituicao_de_ensino                                    AS instituicao_ensino,
  CAST(NULL AS STRING)                                     AS escola,         -- não existe em 2022
  -- D10: INDE e Pedra do próprio ano
  TRY_CAST(inde_22 AS DOUBLE)                              AS inde,
  CASE pedra_22 WHEN 'Agata' THEN 'Ágata'
                WHEN 'INCLUIR' THEN NULL
                ELSE pedra_22 END                          AS pedra,
  -- D06: indicadores e notas como número, sem arredondar
  TRY_CAST(ian AS DOUBLE)                                  AS ian,
  TRY_CAST(ida AS DOUBLE)                                  AS ida,
  TRY_CAST(ieg AS DOUBLE)                                  AS ieg,
  TRY_CAST(iaa AS DOUBLE)                                  AS iaa,
  TRY_CAST(ips AS DOUBLE)                                  AS ips,
  CAST(NULL AS DOUBLE)                                     AS ipp,            -- IPP não existe em 2022
  TRY_CAST(ipv AS DOUBLE)                                  AS ipv,
  TRY_CAST(matem AS DOUBLE)                                AS nota_mat,
  TRY_CAST(portug AS DOUBLE)                               AS nota_por,
  TRY_CAST(ingles AS DOUBLE)                               AS nota_ing,
  TRY_CAST(no_av AS INT)                                   AS n_av,
  atingiu_pv                                               AS atingiu_pv,
  indicado                                                 AS indicado
FROM workspace.bronze.pede_2022;

-- COMMAND ----------

-- Célula 3: padroniza o ano de 2023.
-- Particularidades de 2023: INDE e Pedra do ano estão em inde_2023/pedra_2023,
-- fase vem como "ALFA" / "FASE 1", 399 idades vieram como data (D08),
-- data de nascimento em dois formatos (D09).
CREATE OR REPLACE TEMPORARY VIEW vw_silver_2023 AS
SELECT
  2023                                                     AS ano,
  ra                                                       AS ra,
  nome_anonimizado                                         AS nome,
  fase                                                     AS fase_original,
  CASE WHEN UPPER(TRIM(fase)) = 'ALFA' THEN 0
       ELSE TRY_CAST(REGEXP_EXTRACT(fase, '[0-9]+', 0) AS INT)
  END                                                      AS fase_num,
  turma                                                    AS turma,
  fase_ideal                                               AS fase_ideal,
  TRY_CAST(defasagem AS INT)                               AS defasagem,
  -- D09: tenta o formato mês/dia/ano, se não der, tenta ano-mês-dia (10 primeiros caracteres)
  COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
           TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))   AS data_nasc,
  YEAR(COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
                TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))) AS ano_nasc,
  -- D08: "1900-01-08 00:00:00" significa 8 anos -> pega o dia (caracteres 9 e 10)
  CASE WHEN idade LIKE '1900-%' THEN TRY_CAST(SUBSTRING(idade, 9, 2) AS INT)
       ELSE TRY_CAST(idade AS INT)
  END                                                      AS idade,
  CASE genero WHEN 'Menina' THEN 'Feminino'
              WHEN 'Menino' THEN 'Masculino'
              ELSE genero END                              AS genero,
  TRY_CAST(ano_ingresso AS INT)                            AS ano_ingresso,
  instituicao_de_ensino                                    AS instituicao_ensino,
  CAST(NULL AS STRING)                                     AS escola,         -- não existe em 2023
  TRY_CAST(inde_2023 AS DOUBLE)                            AS inde,
  CASE pedra_2023 WHEN 'Agata' THEN 'Ágata'
                  WHEN 'INCLUIR' THEN NULL
                  ELSE pedra_2023 END                      AS pedra,
  TRY_CAST(ian AS DOUBLE)                                  AS ian,
  TRY_CAST(ida AS DOUBLE)                                  AS ida,
  TRY_CAST(ieg AS DOUBLE)                                  AS ieg,
  TRY_CAST(iaa AS DOUBLE)                                  AS iaa,
  TRY_CAST(ips AS DOUBLE)                                  AS ips,
  TRY_CAST(ipp AS DOUBLE)                                  AS ipp,
  TRY_CAST(ipv AS DOUBLE)                                  AS ipv,
  TRY_CAST(mat AS DOUBLE)                                  AS nota_mat,
  TRY_CAST(por AS DOUBLE)                                  AS nota_por,
  TRY_CAST(ing AS DOUBLE)                                  AS nota_ing,
  TRY_CAST(no_av AS INT)                                   AS n_av,
  atingiu_pv                                               AS atingiu_pv,     -- vazia em 2023 (D07)
  indicado                                                 AS indicado        -- vazia em 2023 (D07)
FROM workspace.bronze.pede_2023;

-- COMMAND ----------

-- Célula 4: padroniza o ano de 2024.
-- Particularidades de 2024: fase vem como fase + turma ("1A", "8E") ou "ALFA",
-- fase "9" são os Formados (doc. 2025), com INDE e Pedra = "INCLUIR" (viram NULL, D06/D11).
CREATE OR REPLACE TEMPORARY VIEW vw_silver_2024 AS
SELECT
  2024                                                     AS ano,
  ra                                                       AS ra,
  nome_anonimizado                                         AS nome,
  fase                                                     AS fase_original,
  CASE WHEN UPPER(TRIM(fase)) = 'ALFA' THEN 0
       ELSE TRY_CAST(REGEXP_EXTRACT(fase, '[0-9]+', 0) AS INT)
  END                                                      AS fase_num,
  turma                                                    AS turma,
  fase_ideal                                               AS fase_ideal,
  TRY_CAST(defasagem AS INT)                               AS defasagem,
  COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
           TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))   AS data_nasc,
  YEAR(COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
                TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))) AS ano_nasc,
  TRY_CAST(idade AS INT)                                   AS idade,
  CASE genero WHEN 'Menina' THEN 'Feminino'
              WHEN 'Menino' THEN 'Masculino'
              ELSE genero END                              AS genero,
  TRY_CAST(ano_ingresso AS INT)                            AS ano_ingresso,
  instituicao_de_ensino                                    AS instituicao_ensino,
  escola                                                   AS escola,
  TRY_CAST(inde_2024 AS DOUBLE)                            AS inde,
  CASE pedra_2024 WHEN 'Agata' THEN 'Ágata'
                  WHEN 'INCLUIR' THEN NULL
                  ELSE pedra_2024 END                      AS pedra,
  TRY_CAST(ian AS DOUBLE)                                  AS ian,
  TRY_CAST(ida AS DOUBLE)                                  AS ida,
  TRY_CAST(ieg AS DOUBLE)                                  AS ieg,
  TRY_CAST(iaa AS DOUBLE)                                  AS iaa,
  TRY_CAST(ips AS DOUBLE)                                  AS ips,
  TRY_CAST(ipp AS DOUBLE)                                  AS ipp,
  TRY_CAST(ipv AS DOUBLE)                                  AS ipv,
  TRY_CAST(mat AS DOUBLE)                                  AS nota_mat,
  TRY_CAST(por AS DOUBLE)                                  AS nota_por,
  TRY_CAST(ing AS DOUBLE)                                  AS nota_ing,
  TRY_CAST(no_av AS INT)                                   AS n_av,
  atingiu_pv                                               AS atingiu_pv,     -- vazia em 2024 (D07)
  indicado                                                 AS indicado        -- vazia em 2024 (D07)
FROM workspace.bronze.pede_2024;

-- COMMAND ----------

-- Célula 5: padroniza o ano de 2025.
-- Particularidades de 2025: nova estrutura de fases (vai até "10A", "10M", "11A" = Casa Mágica),
-- a coluna de nome volta a se chamar "nome". A equivalência com 2024 NÃO é aplicada aqui (D03 é gold).
CREATE OR REPLACE TEMPORARY VIEW vw_silver_2025 AS
SELECT
  2025                                                     AS ano,
  ra                                                       AS ra,
  nome                                                     AS nome,
  fase                                                     AS fase_original,
  CASE WHEN UPPER(TRIM(fase)) = 'ALFA' THEN 0
       ELSE TRY_CAST(REGEXP_EXTRACT(fase, '[0-9]+', 0) AS INT)
  END                                                      AS fase_num,
  turma                                                    AS turma,
  fase_ideal                                               AS fase_ideal,
  TRY_CAST(defasagem AS INT)                               AS defasagem,
  COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
           TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))   AS data_nasc,
  YEAR(COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
                TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd'))) AS ano_nasc,
  TRY_CAST(idade AS INT)                                   AS idade,
  CASE genero WHEN 'Menina' THEN 'Feminino'
              WHEN 'Menino' THEN 'Masculino'
              ELSE genero END                              AS genero,
  TRY_CAST(ano_ingresso AS INT)                            AS ano_ingresso,
  instituicao_de_ensino                                    AS instituicao_ensino,
  escola                                                   AS escola,
  TRY_CAST(inde_2025 AS DOUBLE)                            AS inde,
  CASE pedra_2025 WHEN 'Agata' THEN 'Ágata'
                  WHEN 'INCLUIR' THEN NULL
                  ELSE pedra_2025 END                      AS pedra,
  TRY_CAST(ian AS DOUBLE)                                  AS ian,
  TRY_CAST(ida AS DOUBLE)                                  AS ida,
  TRY_CAST(ieg AS DOUBLE)                                  AS ieg,
  TRY_CAST(iaa AS DOUBLE)                                  AS iaa,
  TRY_CAST(ips AS DOUBLE)                                  AS ips,
  TRY_CAST(ipp AS DOUBLE)                                  AS ipp,
  TRY_CAST(ipv AS DOUBLE)                                  AS ipv,
  TRY_CAST(mat AS DOUBLE)                                  AS nota_mat,
  TRY_CAST(por AS DOUBLE)                                  AS nota_por,
  TRY_CAST(ing AS DOUBLE)                                  AS nota_ing,
  TRY_CAST(no_av AS INT)                                   AS n_av,
  atingiu_pv                                               AS atingiu_pv,     -- vazia em 2025 (D07)
  indicado                                                 AS indicado        -- vazia em 2025 (D07)
FROM workspace.bronze.pede_2025;

-- COMMAND ----------

-- Célula 6: junta os 4 anos na tabela silver.
-- UNION ALL empilha as linhas sem remover nada, funciona porque as 4 visões têm
-- as mesmas colunas na mesma ordem. CREATE OR REPLACE recria a tabela a cada execução.
CREATE OR REPLACE TABLE workspace.silver.aluno_ano
COMMENT 'Silver: 1 linha por aluno (ra) por ano, 2022 a 2025, colunas padronizadas. Fonte: workspace.bronze.pede_AAAA. Decisões D04 a D12 em docs/decisoes.md.'
AS
SELECT * FROM vw_silver_2022
UNION ALL
SELECT * FROM vw_silver_2023
UNION ALL
SELECT * FROM vw_silver_2024
UNION ALL
SELECT * FROM vw_silver_2025;

-- COMMAND ----------

-- Conferência 1: linhas por ano. Esperado: 860 / 1014 / 1156 / 1062, todas com status OK.
SELECT
  ano,
  COUNT(*) AS linhas,
  CASE ano WHEN 2022 THEN 860 WHEN 2023 THEN 1014
           WHEN 2024 THEN 1156 WHEN 2025 THEN 1062 END AS esperado,
  IF(COUNT(*) = CASE ano WHEN 2022 THEN 860 WHEN 2023 THEN 1014
                         WHEN 2024 THEN 1156 WHEN 2025 THEN 1062 END,
     'OK', 'DIVERGENTE') AS status
FROM workspace.silver.aluno_ano
GROUP BY ano
ORDER BY ano;

-- COMMAND ----------

-- Conferência 2: RA repetido dentro do mesmo ano. Esperado: 0 em todos os anos.
-- linhas - RAs distintos = quantas linhas sobram por repetição de RA.
SELECT
  ano,
  COUNT(*)                          AS linhas,
  COUNT(DISTINCT ra)                AS ras_distintos,
  COUNT(*) - COUNT(DISTINCT ra)     AS ra_duplicado,
  SUM(IF(ra IS NULL, 1, 0))         AS ra_nulo
FROM workspace.silver.aluno_ano
GROUP BY ano
ORDER BY ano;

-- COMMAND ----------

-- Conferência 3: nulos dos indicadores principais por ano, com n.
-- UNPIVOT transforma as colunas de indicador em linhas (uma linha por ano x indicador),
-- INCLUDE NULLS mantém os valores nulos, que são justamente o que queremos contar.
SELECT
  ano,
  indicador,
  COUNT(*)                                           AS n_alunos,
  COUNT(*) - COUNT(valor)                            AS n_nulos,
  ROUND(100.0 * (COUNT(*) - COUNT(valor)) / COUNT(*), 1) AS pct_nulos
FROM workspace.silver.aluno_ano
UNPIVOT INCLUDE NULLS (valor FOR indicador IN (inde, ian, ida, ieg, iaa, ips, ipp, ipv))
GROUP BY ano, indicador
ORDER BY indicador, ano;

-- COMMAND ----------

-- Conferência 4: valores distintos de fase_num por ano, com n e exemplos do texto original.
-- Esperado: 2022 de 0 a 7, 2023 de 0 a 8, 2024 de 0 a 9, 2025 de 0 a 11, nenhum fase_num nulo.
SELECT
  ano,
  fase_num,
  COUNT(*)                                     AS n_alunos,
  ARRAY_JOIN(SLICE(ARRAY_SORT(COLLECT_SET(fase_original)), 1, 5), ', ') AS exemplos_fase_original
FROM workspace.silver.aluno_ano
GROUP BY ano, fase_num
ORDER BY ano, fase_num;
