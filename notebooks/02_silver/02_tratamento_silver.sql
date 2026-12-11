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
-- MAGIC   (geradas pelo `01_bronze/01_ingestao_bronze.py`; colunas do Excel como `STRING`, D13).
-- MAGIC   As colunas de metadados (`_arquivo_fonte`, `_data_ingestao`…) não são lidas.
-- MAGIC
-- MAGIC **Saídas:**
-- MAGIC - `workspace.silver.aluno_ano` (32 colunas, uma linha por `ra` por `ano`), com comentário na
-- MAGIC   tabela e em cada coluna (significado, origem por ano e decisão aplicada).
-- MAGIC   Para seguir o mesmo aluno entre anos, use `id_aluno` (não `ra`): ver D14 abaixo.
-- MAGIC - As visões `vw_bronze_2022` … `vw_bronze_2025`, `vw_bronze_unificada`, `vw_aluno_ano`,
-- MAGIC   `vw_vinculo_candidatos` e `vw_vinculo_2025` são **temporárias**: existem só durante a execução
-- MAGIC   do notebook e não ficam gravadas no catálogo.
-- MAGIC
-- MAGIC **Como rodar:**
-- MAGIC 1. Confirme que o notebook `01_ingestao_bronze` já foi rodado (as 4 tabelas bronze existem).
-- MAGIC 2. Rode o notebook inteiro (**Run all**). Pode rodar de novo: a tabela é recriada do zero.
-- MAGIC 3. Confira as 9 células de conferência no final e compare com o esperado escrito em cada uma.
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ### Como o notebook está organizado
-- MAGIC
-- MAGIC | Etapa | Células | O que faz |
-- MAGIC |---|---|---|
-- MAGIC | 1. De-para | 2 a 6 | Cada ano ganha os nomes da silver. **Só renomeia**, tudo continua texto. É aqui que mora a diferença entre os anos. |
-- MAGIC | 2. Regras | 7 | Converte tipos e padroniza valores **uma única vez**, para os 4 anos juntos. Cada regra cita a sua decisão. |
-- MAGIC | 3. Vínculo 2025 | 8 e 9 | Liga cada aluno de 2025 ao seu RA dos anos anteriores ("impressão digital", D14). |
-- MAGIC | 4. Gravação | 10 | Grava a tabela final com `id_aluno` e `metodo_vinculo`. |
-- MAGIC | 5. Documentação | 11 | Comentário em cada coluna da tabela final (o Genie usa esses textos). |
-- MAGIC | 6. Conferência | 12 a 20 | Contagens com o valor esperado escrito no comentário. |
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
-- MAGIC | D09 | `data_nasc` lida nos dois formatos (`6/17/2015` e `2015-12-03`); `ano_nasc` para todos os anos. Correção D15: em 2023 o formato `2015-12-03` está com dia e mês trocados. |
-- MAGIC | D10 | Cada ano usa só o INDE e a Pedra da própria aba; colunas históricas (`pedra_20`, `inde_24`…) ficam fora. |
-- MAGIC | D11 | `genero`: Menina/Menino → Feminino/Masculino. `pedra`: Agata → Ágata, INCLUIR → NULL. |
-- MAGIC | D12 | Nomes dos avaliadores ficam fora; `n_av` (número de avaliações) fica. |
-- MAGIC | D14 | Paliativo: aluno de 2025 ligado ao RA anterior por "impressão digital". `id_aluno` é a chave entre anos. |
-- MAGIC | D15 | Correção da D09: datas `aaaa-mm-dd` de 2023 lidas como `aaaa-dd-mm`. |
-- MAGIC
-- MAGIC ### RA de 2025 e a coluna `id_aluno` (D14, paliativo)
-- MAGIC
-- MAGIC A numeração do `ra` foi refeita em 2025: o mesmo `ra` tem o mesmo ano de nascimento em ~99% dos
-- MAGIC casos entre 2022, 2023 e 2024, mas em só ~6–8% entre esses anos e 2025 (conferência 6).
-- MAGIC Enquanto a Passos Mágicos não responder se existe um de-para oficial, a silver liga cada aluno
-- MAGIC de 2025 ao seu RA anterior por uma **"impressão digital"**: gênero + ano de nascimento + INDE
-- MAGIC histórico que a própria aba 2025 traz (INDE 24, 23 ou 22), comparado com o INDE oficial do ano
-- MAGIC na aba correspondente. Só vale quando a combinação aponta para **um único** aluno dos dois lados.
-- MAGIC Por último, tenta data de nascimento completa + gênero contra 2024.
-- MAGIC
-- MAGIC - `id_aluno`: chave para seguir o aluno entre anos. 2022–2024 = `ra`. 2025 ligado = RA anterior.
-- MAGIC   2025 sem vínculo = `RA2025-N` (evita confundir com o `RA-N` antigo, que é outra criança).
-- MAGIC - `metodo_vinculo`: qual critério ligou o aluno (ou "sem vínculo").
-- MAGIC - O `ra` continua como veio na base.

-- COMMAND ----------

-- Célula 1: cria o schema da silver, se ainda não existir.
CREATE SCHEMA IF NOT EXISTS workspace.silver;

-- COMMAND ----------

-- Célula 2: de-para de 2022 (só renomeia, tudo continua texto).
-- Particularidades: notas em matem/portug/ingles, defasagem em "defas", idade em "idade_22",
-- só o ano de nascimento (sem data), sem IPP e sem escola.
CREATE OR REPLACE TEMPORARY VIEW vw_bronze_2022 AS
SELECT
  2022                    AS ano,
  ra,
  nome,
  fase,
  turma,
  fase_ideal,
  defas                   AS defasagem,
  CAST(NULL AS STRING)    AS data_de_nasc,   -- não existe em 2022
  ano_nasc,
  idade_22                AS idade,
  genero,
  ano_ingresso,
  instituicao_de_ensino   AS instituicao_ensino,
  CAST(NULL AS STRING)    AS escola,         -- não existe em 2022
  inde_22                 AS inde,           -- D10: INDE do próprio ano
  pedra_22                AS pedra,          -- D10: Pedra do próprio ano
  ian, ida, ieg, iaa, ips,
  CAST(NULL AS STRING)    AS ipp,            -- IPP não existe em 2022
  ipv,
  matem                   AS nota_mat,
  portug                  AS nota_por,
  ingles                  AS nota_ing,
  no_av                   AS n_av,
  atingiu_pv,
  indicado
FROM workspace.bronze.pede_2022;

-- COMMAND ----------

-- Célula 3: de-para de 2023 (só renomeia, tudo continua texto).
-- Particularidades: INDE e Pedra do ano em inde_2023/pedra_2023 (inde_23 e pedra_23 estão vazias),
-- nome em nome_anonimizado, ano de nascimento só dentro da data.
CREATE OR REPLACE TEMPORARY VIEW vw_bronze_2023 AS
SELECT
  2023                    AS ano,
  ra,
  nome_anonimizado        AS nome,
  fase,
  turma,
  fase_ideal,
  defasagem,
  data_de_nasc,
  CAST(NULL AS STRING)    AS ano_nasc,       -- D09: sai da data_de_nasc na célula 7
  idade,
  genero,
  ano_ingresso,
  instituicao_de_ensino   AS instituicao_ensino,
  CAST(NULL AS STRING)    AS escola,         -- não existe em 2023
  inde_2023               AS inde,
  pedra_2023              AS pedra,
  ian, ida, ieg, iaa, ips, ipp, ipv,
  mat                     AS nota_mat,
  por                     AS nota_por,
  ing                     AS nota_ing,
  no_av                   AS n_av,
  atingiu_pv,                                -- vazia em 2023 (D07)
  indicado                                   -- vazia em 2023 (D07)
FROM workspace.bronze.pede_2023;

-- COMMAND ----------

-- Célula 4: de-para de 2024 (só renomeia, tudo continua texto).
-- Particularidades: fase vem como fase + turma ("1A", "8E") ou "ALFA", fase "9" = Formados.
CREATE OR REPLACE TEMPORARY VIEW vw_bronze_2024 AS
SELECT
  2024                    AS ano,
  ra,
  nome_anonimizado        AS nome,
  fase,
  turma,
  fase_ideal,
  defasagem,
  data_de_nasc,
  CAST(NULL AS STRING)    AS ano_nasc,       -- D09: sai da data_de_nasc na célula 7
  idade,
  genero,
  ano_ingresso,
  instituicao_de_ensino   AS instituicao_ensino,
  escola,
  inde_2024               AS inde,
  pedra_2024              AS pedra,
  ian, ida, ieg, iaa, ips, ipp, ipv,
  mat                     AS nota_mat,
  por                     AS nota_por,
  ing                     AS nota_ing,
  no_av                   AS n_av,
  atingiu_pv,                                -- vazia em 2024 (D07)
  indicado                                   -- vazia em 2024 (D07)
FROM workspace.bronze.pede_2024;

-- COMMAND ----------

-- Célula 5: de-para de 2025 (só renomeia, tudo continua texto).
-- Particularidades: nova estrutura de fases (até "10A", "10M", "11A" = Casa Mágica),
-- a coluna de nome volta a se chamar "nome". A equivalência com 2024 NÃO é aplicada aqui (D03 é gold).
CREATE OR REPLACE TEMPORARY VIEW vw_bronze_2025 AS
SELECT
  2025                    AS ano,
  ra,
  nome,
  fase,
  turma,
  fase_ideal,
  defasagem,
  data_de_nasc,
  CAST(NULL AS STRING)    AS ano_nasc,       -- D09: sai da data_de_nasc na célula 7
  idade,
  genero,
  ano_ingresso,
  instituicao_de_ensino   AS instituicao_ensino,
  escola,
  inde_2025               AS inde,
  pedra_2025              AS pedra,
  ian, ida, ieg, iaa, ips, ipp, ipv,
  mat                     AS nota_mat,
  por                     AS nota_por,
  ing                     AS nota_ing,
  no_av                   AS n_av,
  atingiu_pv,                                -- vazia em 2025 (D07)
  indicado                                   -- vazia em 2025 (D07)
FROM workspace.bronze.pede_2025;

-- COMMAND ----------

-- Célula 6: empilha os 4 anos, ainda como texto.
-- UNION ALL junta por posição: por isso as 4 visões acima têm as mesmas colunas na mesma ordem.
CREATE OR REPLACE TEMPORARY VIEW vw_bronze_unificada AS
SELECT * FROM vw_bronze_2022
UNION ALL
SELECT * FROM vw_bronze_2023
UNION ALL
SELECT * FROM vw_bronze_2024
UNION ALL
SELECT * FROM vw_bronze_2025;

-- COMMAND ----------

-- Célula 7: aplica as regras (tipos e padronizações) uma única vez, para os 4 anos juntos.
-- Cada regra cita a decisão de docs/decisoes.md. O resultado ainda é uma visão temporária:
-- a tabela só é gravada na célula 10, depois do vínculo de 2025.
CREATE OR REPLACE TEMPORARY VIEW vw_aluno_ano AS
SELECT
  ano,
  ra,
  nome,
  fase                                                       AS fase_original,
  -- D05: ALFA = 0, nos demais casos pega os dígitos da fase ("FASE 3" -> 3, "10M" -> 10)
  CASE WHEN UPPER(TRIM(fase)) = 'ALFA' THEN 0
       ELSE TRY_CAST(REGEXP_EXTRACT(fase, '[0-9]+', 0) AS INT)
  END                                                        AS fase_num,
  turma,
  fase_ideal,
  TRY_CAST(defasagem AS INT)                                 AS defasagem,
  -- D09: tenta mês/dia/ano ("6/17/2015"), se não der usa os 10 primeiros caracteres ("2015-12-03").
  -- D15: em 2023 esse segundo formato está com dia e mês trocados ("2015-12-03" = 12 de março),
  --      por isso em 2023 ele é lido como ano-dia-mês. Em 2024 e 2025 o formato está certo.
  COALESCE(TRY_TO_DATE(data_de_nasc, 'M/d/yyyy'),
           CASE WHEN ano = 2023 THEN TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-dd-MM')
                ELSE TRY_TO_DATE(LEFT(data_de_nasc, 10), 'yyyy-MM-dd') END)  AS data_nasc,
  -- D09: 2022 traz o ano pronto, os outros anos tiram o ano da data_nasc calculada na linha acima
  COALESCE(TRY_CAST(ano_nasc AS INT), YEAR(data_nasc))       AS ano_nasc,
  -- D08: em 2023, "1900-01-08 00:00:00" significa 8 anos -> pega o dia (caracteres 9 e 10)
  CASE WHEN ano = 2023 AND idade LIKE '1900-%' THEN TRY_CAST(SUBSTRING(idade, 9, 2) AS INT)
       ELSE TRY_CAST(idade AS INT)
  END                                                        AS idade,
  -- D11: 2022 usa Menina/Menino, os outros anos usam Feminino/Masculino
  CASE genero WHEN 'Menina' THEN 'Feminino'
              WHEN 'Menino' THEN 'Masculino'
              ELSE genero END                                AS genero,
  TRY_CAST(ano_ingresso AS INT)                              AS ano_ingresso,
  instituicao_ensino,
  escola,
  -- D06: indicadores e notas como número, sem arredondar ("INCLUIR" vira NULL)
  TRY_CAST(inde AS DOUBLE)                                   AS inde,
  -- D11: grafia única da Pedra, "INCLUIR" vira NULL
  CASE pedra WHEN 'Agata' THEN 'Ágata'
             WHEN 'INCLUIR' THEN NULL
             ELSE pedra END                                  AS pedra,
  TRY_CAST(ian AS DOUBLE)                                    AS ian,
  TRY_CAST(ida AS DOUBLE)                                    AS ida,
  TRY_CAST(ieg AS DOUBLE)                                    AS ieg,
  TRY_CAST(iaa AS DOUBLE)                                    AS iaa,
  TRY_CAST(ips AS DOUBLE)                                    AS ips,
  TRY_CAST(ipp AS DOUBLE)                                    AS ipp,
  TRY_CAST(ipv AS DOUBLE)                                    AS ipv,
  TRY_CAST(nota_mat AS DOUBLE)                               AS nota_mat,
  TRY_CAST(nota_por AS DOUBLE)                               AS nota_por,
  TRY_CAST(nota_ing AS DOUBLE)                               AS nota_ing,
  TRY_CAST(n_av AS INT)                                      AS n_av,
  atingiu_pv,
  indicado
FROM vw_bronze_unificada;

-- COMMAND ----------

-- Célula 8: candidatos a vínculo entre cada aluno de 2025 e um RA dos anos anteriores (D14).
-- A aba 2025 traz o INDE histórico do aluno (inde_24, inde_23, inde_22). Ele é comparado com o
-- INDE oficial do ano na aba daquele ano, junto com gênero e ano de nascimento.
-- O INDE é arredondado em 3 casas porque as abas guardam o mesmo valor com precisões diferentes.
-- Critérios, em ordem de prioridade:
--   1 = INDE 2024 + gênero + ano de nascimento   (contra a aba 2024)
--   2 = INDE 2023 + gênero + ano de nascimento   (contra a aba 2023)
--   3 = INDE 2022 + gênero + ano de nascimento   (contra a aba 2022)
--   4 = data de nascimento completa + gênero     (contra a aba 2024)
CREATE OR REPLACE TEMPORARY VIEW vw_vinculo_candidatos AS
WITH aluno_2025 AS (
  SELECT
    s.ra                                         AS ra_2025,
    s.genero,
    s.ano_nasc,
    s.data_nasc,
    ROUND(TRY_CAST(b.inde_24 AS DOUBLE), 3)      AS inde_24,
    ROUND(TRY_CAST(b.inde_23 AS DOUBLE), 3)      AS inde_23,
    ROUND(TRY_CAST(b.inde_22 AS DOUBLE), 3)      AS inde_22
  FROM vw_aluno_ano s
  JOIN workspace.bronze.pede_2025 b ON b.ra = s.ra
  WHERE s.ano = 2025
),
aluno_anterior AS (
  SELECT ano, ra, genero, ano_nasc, data_nasc, ROUND(inde, 3) AS inde
  FROM vw_aluno_ano
  WHERE ano < 2025
)
SELECT 1 AS prioridade, 'INDE 2024 + gênero + ano de nascimento' AS metodo_vinculo, a.ra_2025, p.ra AS ra_anterior
FROM aluno_2025 a JOIN aluno_anterior p
  ON p.ano = 2024 AND p.inde = a.inde_24 AND p.genero = a.genero AND p.ano_nasc = a.ano_nasc
UNION ALL
SELECT 2, 'INDE 2023 + gênero + ano de nascimento', a.ra_2025, p.ra
FROM aluno_2025 a JOIN aluno_anterior p
  ON p.ano = 2023 AND p.inde = a.inde_23 AND p.genero = a.genero AND p.ano_nasc = a.ano_nasc
UNION ALL
SELECT 3, 'INDE 2022 + gênero + ano de nascimento', a.ra_2025, p.ra
FROM aluno_2025 a JOIN aluno_anterior p
  ON p.ano = 2022 AND p.inde = a.inde_22 AND p.genero = a.genero AND p.ano_nasc = a.ano_nasc
UNION ALL
SELECT 4, 'data de nascimento + gênero', a.ra_2025, p.ra
FROM aluno_2025 a JOIN aluno_anterior p
  ON p.ano = 2024 AND p.data_nasc = a.data_nasc AND p.genero = a.genero;

-- COMMAND ----------

-- Célula 9: escolhe o vínculo de cada aluno de 2025.
-- 1) Dentro de cada critério, só vale o par 1 para 1: o aluno de 2025 tem um único candidato
--    E o RA anterior só foi apontado por esse aluno. Combinação repetida = ambígua, descartada.
-- 2) Se o aluno foi ligado por mais de um critério, fica o de maior prioridade (menor número).
--    A conferência 7 confirma que os critérios nunca apontam para RAs anteriores diferentes.
CREATE OR REPLACE TEMPORARY VIEW vw_vinculo_2025 AS
WITH par_unico AS (
  SELECT *
  FROM vw_vinculo_candidatos
  QUALIFY COUNT(*) OVER (PARTITION BY prioridade, ra_2025) = 1
      AND COUNT(*) OVER (PARTITION BY prioridade, ra_anterior) = 1
)
SELECT ra_2025, ra_anterior, metodo_vinculo
FROM par_unico
QUALIFY ROW_NUMBER() OVER (PARTITION BY ra_2025 ORDER BY prioridade) = 1;

-- COMMAND ----------

-- Célula 10: grava a tabela silver = regras (célula 7) + vínculo de 2025 (célula 9).
-- CREATE OR REPLACE recria a tabela a cada execução.
CREATE OR REPLACE TABLE workspace.silver.aluno_ano
COMMENT 'Silver: 1 linha por aluno por ano, 2022 a 2025, colunas e tipos padronizados. Para seguir o aluno entre anos use id_aluno (o ra de 2025 foi renumerado, D14). Fonte: workspace.bronze.pede_2022 a pede_2025. Regras: decisões D04 a D15 em docs/decisoes.md. Gerada por notebooks/02_silver/02_tratamento_silver.sql.'
AS
SELECT
  s.*,
  -- D14: chave do aluno entre os anos
  CASE WHEN s.ano < 2025              THEN s.ra
       WHEN v.ra_anterior IS NOT NULL THEN v.ra_anterior
       ELSE REPLACE(s.ra, 'RA-', 'RA2025-')
  END                                                        AS id_aluno,
  CASE WHEN s.ano < 2025              THEN 'ra da base (2022 a 2024)'
       WHEN v.ra_anterior IS NOT NULL THEN v.metodo_vinculo
       ELSE 'sem vínculo'
  END                                                        AS metodo_vinculo
FROM vw_aluno_ano s
LEFT JOIN vw_vinculo_2025 v
  ON s.ano = 2025 AND v.ra_2025 = s.ra;

-- COMMAND ----------

-- Célula 11: comentário em cada coluna (significado, origem por ano e decisão).
-- O Genie usa estes textos para escolher colunas, e quem abre o Catalog vê o de-para sem abrir o código.
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ano                COMMENT 'Ano da avaliação PEDE (2022 a 2025). Vem da aba de origem.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ra                 COMMENT 'Registro do aluno como veio na base. Em 2025 a numeração foi refeita: para seguir o aluno entre anos use id_aluno, não ra (D14).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN nome               COMMENT 'Nome anonimizado (Aluno-N). Origem: nome (2022, 2025), nome_anonimizado (2023, 2024).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN fase_original      COMMENT 'Fase como veio na base: número (2022), ALFA/FASE N (2023), fase+turma como 1A ou 10M (2024, 2025).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN fase_num           COMMENT 'Número da fase no próprio ano (ALFA = 0). D05. Não comparar entre 2024 e 2025 sem a equivalência D03 (gold).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN turma              COMMENT 'Turma como veio na base.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN fase_ideal         COMMENT 'Fase ideal para a idade, texto da base (ex.: Fase 2 (5º e 6º ano)). Em 2025 segue a nova estrutura de fases.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN defasagem          COMMENT 'Defasagem = fase efetiva - fase ideal, valor da base. Negativo = atrasado. Origem: defas (2022), defasagem (2023 a 2025).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN data_nasc          COMMENT 'Data de nascimento. NULL em 2022 (a base só tem o ano). D09. Em 2023, 399 datas vinham com dia e mês trocados e foram corrigidas (D15).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ano_nasc           COMMENT 'Ano de nascimento. 2022: coluna ano_nasc, 2023 a 2025: ano de data_nasc. D09.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN idade              COMMENT 'Idade em anos, valor da base. Origem: idade_22 (2022), idade (2023 a 2025). Em 2023, 399 idades vinham como data do Excel e foram corrigidas (D08).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN genero             COMMENT 'Feminino ou Masculino. Em 2022 a base usava Menina/Menino (D11).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ano_ingresso       COMMENT 'Ano de ingresso na Passos Mágicos.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN instituicao_ensino COMMENT 'Tipo de instituição de ensino, texto da base (as categorias mudam entre os anos).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN escola             COMMENT 'Nome da escola. Só existe em 2024 e 2025 (NULL em 2022 e 2023).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN inde               COMMENT 'INDE do ano, valor oficial da base (não recalculado). Origem: inde_22, inde_2023, inde_2024, inde_2025 (D10). INCLUIR (2024) vira NULL (D06).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN pedra              COMMENT 'Pedra do ano (Quartzo, Ágata, Ametista, Topázio), valor oficial da base. Origem: pedra_22, pedra_2023, pedra_2024, pedra_2025 (D10, D11).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ian                COMMENT 'IAN, adequação de nível (0 a 10), valor da base.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ida                COMMENT 'IDA, desempenho acadêmico (0 a 10), valor da base.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ieg                COMMENT 'IEG, engajamento (0 a 10), valor da base.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN iaa                COMMENT 'IAA, autoavaliação (0 a 10), valor da base. Em 2024 há valores de 10,002 mantidos como vieram (D06).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ips                COMMENT 'IPS, psicossocial (0 a 10), valor da base.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ipp                COMMENT 'IPP, psicopedagógico (0 a 10), valor da base. NULL em 2022 (não existe nesse ano).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN ipv                COMMENT 'IPV, ponto de virada (0 a 10), valor da base. Em 2023 há valores até 10,01 mantidos como vieram (D06).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN nota_mat           COMMENT 'Nota de Matemática. Origem: matem (2022), mat (2023 a 2025).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN nota_por           COMMENT 'Nota de Português. Origem: portug (2022), por (2023 a 2025).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN nota_ing           COMMENT 'Nota de Inglês. Origem: ingles (2022), ing (2023 a 2025). Muitos nulos: nem todas as fases têm inglês.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN n_av               COMMENT 'Número de avaliações do aluno no ano. Origem: no_av (Nº Av). Nomes dos avaliadores ficam fora (D12).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN atingiu_pv         COMMENT 'Atingiu o ponto de virada (Sim/Não). Só preenchido em 2022, NULL de 2023 a 2025 (D07).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN indicado           COMMENT 'Indicado (Sim/Não). Só preenchido em 2022, NULL de 2023 a 2025 (D07).';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN id_aluno           COMMENT 'Chave do aluno entre os anos (D14, paliativo). 2022 a 2024 = ra. 2025 = RA anterior do mesmo aluno, encontrado por impressão digital (ver metodo_vinculo), ou RA2025-N se não foi ligado (aluno novo ou sem vínculo seguro). Use esta coluna, e não ra, para trajetórias.';
ALTER TABLE workspace.silver.aluno_ano ALTER COLUMN metodo_vinculo     COMMENT 'Como o id_aluno foi definido: ra da base (2022 a 2024), INDE 2024/2023/2022 + gênero + ano de nascimento, data de nascimento + gênero, ou sem vínculo (D14). Vínculo é paliativo até a Passos Mágicos confirmar um de-para oficial.';

-- COMMAND ----------

-- Conferência 1 (célula 12): linhas por ano. Esperado: 860 / 1014 / 1156 / 1062, todas OK.
SELECT
  ano,
  COUNT(*) AS linhas,
  CASE ano WHEN 2022 THEN 860 WHEN 2023 THEN 1014
           WHEN 2024 THEN 1156 WHEN 2025 THEN 1062 END AS esperado,
  IF(COUNT(*) = esperado, 'OK', 'DIVERGENTE') AS status
FROM workspace.silver.aluno_ano
GROUP BY ALL
ORDER BY ano;

-- COMMAND ----------

-- Conferência 2 (célula 13): RA e id_aluno repetidos ou nulos dentro do mesmo ano.
-- Esperado: 0 em todas as colunas, em todos os anos.
-- linhas - valores distintos = quantas linhas sobram por repetição.
SELECT
  ano,
  COUNT(*)                              AS linhas,
  COUNT(*) - COUNT(DISTINCT ra)         AS ra_duplicado,
  COUNT_IF(ra IS NULL)                  AS ra_nulo,
  COUNT(*) - COUNT(DISTINCT id_aluno)   AS id_aluno_duplicado,
  COUNT_IF(id_aluno IS NULL)            AS id_aluno_nulo
FROM workspace.silver.aluno_ano
GROUP BY ALL
ORDER BY ano;

-- COMMAND ----------

-- Conferência 3 (célula 14): nulos dos indicadores principais por ano, com n.
-- UNPIVOT transforma as colunas de indicador em linhas (uma linha por ano x indicador),
-- INCLUDE NULLS mantém os nulos, que são o que queremos contar.
-- Esperado (n_nulos): 2022 e 2025 = 0 em tudo, exceto ipp 2022 = 860 (não existe).
--   2023: inde 83, ida 77, ieg 76, iaa 63, ips 69, ipp 76, ipv 76, ian 0.
--   2024: inde 102 (inclui 38 INCLUIR), ida 101, ieg 0, iaa 102, ips 102, ipp 102, ipv 102, ian 0.
SELECT
  ano,
  indicador,
  COUNT(*)                                                AS n_alunos,
  COUNT_IF(valor IS NULL)                                 AS n_nulos,
  ROUND(100.0 * COUNT_IF(valor IS NULL) / COUNT(*), 1)    AS pct_nulos
FROM workspace.silver.aluno_ano
UNPIVOT INCLUDE NULLS (valor FOR indicador IN (inde, ian, ida, ieg, iaa, ips, ipp, ipv))
GROUP BY ALL
ORDER BY indicador, ano;

-- COMMAND ----------

-- Conferência 4 (célula 15): valores distintos de fase_num por ano, com n e exemplos do texto original.
-- Esperado: 2022 de 0 a 7, 2023 de 0 a 8, 2024 de 0 a 9 (9 = 38 Formados), 2025 de 0 a 11,
-- nenhum fase_num nulo.
SELECT
  ano,
  fase_num,
  COUNT(*)                                                               AS n_alunos,
  ARRAY_JOIN(SLICE(ARRAY_SORT(COLLECT_SET(fase_original)), 1, 5), ', ')  AS exemplos_fase_original
FROM workspace.silver.aluno_ano
GROUP BY ALL
ORDER BY ano, fase_num;

-- COMMAND ----------

-- Conferência 5 (célula 16): indicadores fora da escala 0 a 10 (D06: mantidos como vieram).
-- Esperado: só iaa 2024 (122 valores, máximo 10,002) e ipv 2023 (26 valores, máximo 10,01).
-- Registrar o resultado em docs/qualidade.md.
SELECT
  ano,
  indicador,
  COUNT(valor)                              AS n_com_valor,
  COUNT_IF(valor < 0 OR valor > 10)         AS n_fora_0_10,
  MIN(valor)                                AS minimo,
  MAX(valor)                                AS maximo
FROM workspace.silver.aluno_ano
UNPIVOT (valor FOR indicador IN (inde, ian, ida, ieg, iaa, ips, ipp, ipv))
GROUP BY ALL
HAVING COUNT_IF(valor < 0 OR valor > 10) > 0
ORDER BY indicador, ano;

-- COMMAND ----------

-- Conferência 6 (célula 17): o mesmo ra é o mesmo aluno entre os anos? (pendência do RA de 2025)
-- Compara o ano de nascimento do mesmo ra em cada par de anos.
-- Esperado: 2022-2023, 2022-2024 e 2023-2024 com ~99% de ano de nascimento igual,
-- e qualquer par com 2025 com só ~6 a 8% (sinal de que o ra de 2025 foi renumerado).
SELECT
  a.ano                                                   AS ano_a,
  b.ano                                                   AS ano_b,
  COUNT(*)                                                AS ras_em_comum,
  COUNT_IF(a.ano_nasc = b.ano_nasc)                       AS n_mesmo_ano_nasc,
  ROUND(100.0 * COUNT_IF(a.ano_nasc = b.ano_nasc) / COUNT(*), 1) AS pct_mesmo_ano_nasc
FROM workspace.silver.aluno_ano a
JOIN workspace.silver.aluno_ano b
  ON a.ra = b.ra AND a.ano < b.ano
GROUP BY ALL
ORDER BY ano_a, ano_b;

-- COMMAND ----------

-- Conferência 7 (célula 18): resultado do vínculo de 2025 (D14), por critério.
-- Esperado: INDE 2024 + gênero + ano de nascimento = 734, INDE 2023 + gênero + ano
-- de nascimento = 12, data de nascimento + gênero = 12, sem vínculo = 304 (289 deles ingressaram em
-- 2025, ou seja, alunos novos). INDE 2022 não aparece: não liga ninguém que os critérios 1 e 2 já
-- não tenham ligado. Total = 1062. Os 6 alunos ligados por data + gênero que dizem ter ingressado
-- em 2025 são os vínculos menos seguros (podem ser retornos ou coincidência).
SELECT
  metodo_vinculo,
  COUNT(*)                          AS n_alunos_2025,
  COUNT_IF(ano_ingresso = 2025)     AS n_ingresso_em_2025,
  COUNT_IF(ano_ingresso < 2025)     AS n_ingresso_antes_de_2025
FROM workspace.silver.aluno_ano
WHERE ano = 2025
GROUP BY ALL
ORDER BY n_alunos_2025 DESC;

-- COMMAND ----------

-- Conferência 8 (célula 19): conflitos no vínculo de 2025 (D14). Esperado: 0.
-- Conflito = aluno de 2025 que dois critérios ligariam a RAs anteriores diferentes.
-- (O caso inverso, dois alunos de 2025 no mesmo RA anterior, aparece na conferência 2
--  como id_aluno_duplicado em 2025.)
WITH par_unico AS (
  SELECT *
  FROM vw_vinculo_candidatos
  QUALIFY COUNT(*) OVER (PARTITION BY prioridade, ra_2025) = 1
      AND COUNT(*) OVER (PARTITION BY prioridade, ra_anterior) = 1
)
SELECT COUNT(*) AS alunos_2025_com_conflito
FROM (
  SELECT ra_2025
  FROM par_unico
  GROUP BY ra_2025
  HAVING COUNT(DISTINCT ra_anterior) > 1
);

-- COMMAND ----------

-- Conferência 9 (célula 20): o mesmo id_aluno é o mesmo aluno entre os anos?
-- Mesma conta da conferência 6, agora com id_aluno no lugar de ra.
-- Esperado: 2024-2025: 758 alunos, 100% com o mesmo ano e 758 com a mesma data de
-- nascimento. 2023-2025: 505 alunos, 100% mesmo ano, 499 mesma data. 2022-2025: 330 alunos, 99,1%
-- mesmo ano (2022 não tem data completa). Os pares sem 2025 repetem a conferência 6.
SELECT
  a.ano                                                   AS ano_a,
  b.ano                                                   AS ano_b,
  COUNT(*)                                                AS alunos_em_comum,
  COUNT_IF(a.ano_nasc = b.ano_nasc)                       AS n_mesmo_ano_nasc,
  ROUND(100.0 * COUNT_IF(a.ano_nasc = b.ano_nasc) / COUNT(*), 1) AS pct_mesmo_ano_nasc,
  COUNT_IF(a.data_nasc = b.data_nasc)                     AS n_mesma_data_nasc
FROM workspace.silver.aluno_ano a
JOIN workspace.silver.aluno_ano b
  ON a.id_aluno = b.id_aluno AND a.ano < b.ano
GROUP BY ALL
ORDER BY ano_a, ano_b;
