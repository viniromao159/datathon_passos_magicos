-- Databricks notebook source
-- MAGIC %md
-- MAGIC # 03 — Camada gold
-- MAGIC
-- MAGIC **Objetivo:** montar as tabelas e as métricas que o Dashboard, o Genie e as análises (perguntas 1 a 11)
-- MAGIC usam. A gold não recalcula nenhum indicador oficial (INDE, IAN, IDA… vêm da base): ela só acrescenta
-- MAGIC colunas de leitura (fase comparável, faixas, segmentos) e a visão do aluno de um ano para o seguinte.
-- MAGIC
-- MAGIC **Entradas:**
-- MAGIC - `workspace.silver.aluno_ano` (gerada por `02_silver/02_tratamento_silver.sql`).
-- MAGIC
-- MAGIC **Saídas:**
-- MAGIC
-- MAGIC | Objeto | Grão | Para quê |
-- MAGIC |---|---|---|
-- MAGIC | `workspace.gold.fase_equivalencia` | 1 linha por ano + fase (+ turma 7E) | Referência da D03. Só monta a `aluno_ano` e documenta a regra. |
-- MAGIC | `workspace.gold.aluno_ano` | 1 linha por `id_aluno` por ano | Fato principal: perguntas 1 a 8 e 11. |
-- MAGIC | `workspace.gold.aluno_trajetoria` | 1 linha por `id_aluno` presente no ano t (2022 a 2024) | O aluno do ano t para o t+1: perguntas 2, 7, 9, 10 e evasão. |
-- MAGIC | `workspace.gold.mv_indicadores_aluno` | metric view sobre `aluno_ano` | Médias, contagens e percentuais oficiais para Dashboard e Genie. |
-- MAGIC | `workspace.gold.mv_trajetoria_aluno` | metric view sobre `aluno_trajetoria` | Taxa de saída, mudança de Pedra e variação dos indicadores. |
-- MAGIC
-- MAGIC **Como rodar:**
-- MAGIC 1. Confirme que a silver já foi rodada (`workspace.silver.aluno_ano` existe, com a coluna `id_aluno`).
-- MAGIC 2. Rode o notebook inteiro (**Run all**) num SQL warehouse ou no serverless. Pode rodar de novo:
-- MAGIC    tudo é recriado do zero (`CREATE OR REPLACE`).
-- MAGIC 3. Confira as células de conferência no final e compare com o esperado escrito em cada uma.
-- MAGIC
-- MAGIC ---
-- MAGIC
-- MAGIC ### Decisões aplicadas (detalhe em `docs/decisoes.md`)
-- MAGIC
-- MAGIC | ID | Resumo |
-- MAGIC |---|---|
-- MAGIC | D02 | Pedra é a da base. Nada é recalculado a partir do INDE. |
-- MAGIC | D03 | Fase comparável entre anos no vocabulário de 2025 (tabela oficial) + escala de ano escolar (texto da fase ideal de cada ano). |
-- MAGIC | D14 | `id_aluno` liga o aluno entre anos (vínculo paliativo de 2025). |
-- MAGIC | D16 | `faixa_defasagem` vem do IAN da base: 10 = Em fase, 5 = Moderada, 2,5 = Severa. |
-- MAGIC | D17 | `tipo_instituicao`: Pública, Privada, Concluiu EM / universitário, Outros. |
-- MAGIC | D18 | `segmento` vem da fase comparável. Análises de indicadores usam `tem_indicadores = true`, sempre com n. |
-- MAGIC | D19 | "Não aparece no ano seguinte" é saída aproximada, não evasão. Universitários e formados ficam fora do denominador. |
-- MAGIC | D20 | Duas metric views (uma por grupo de indicadores), com comentário em cada dimensão e medida. |
-- MAGIC | D21 | `grupo_fase`: agrupa também as fases de 2025, para que os 4 anos tenham as mesmas categorias. |
-- MAGIC
-- MAGIC ### Atenção
-- MAGIC - As metric views usam YAML **dentro** do SQL: é a linguagem que o Databricks exige para elas (não é
-- MAGIC   arquivo de configuração). Precisam de Databricks Runtime 17.2 ou mais novo (serverless e SQL warehouse
-- MAGIC   atuais atendem).
-- MAGIC - Toda comparação de fase entre anos é aproximada (±1 fase). Use `grupo_fase` para comparar anos e
-- MAGIC   `fase_num` só dentro do mesmo ano.

-- COMMAND ----------

-- Célula 1: cria o schema da gold, se ainda não existir.
CREATE SCHEMA IF NOT EXISTS workspace.gold;

-- COMMAND ----------

-- Célula 2: tabela de referência das fases (D03 e D21).
-- Uma linha por ano + fase. Em 2023 e 2024 a fase 7 tem duas linhas: turma 7E (Casa Mágica) e demais turmas.
-- Colunas:
--   fase_equivalente_2025 = nome da fase no vocabulário de 2025 (tabela oficial do documento PEDE 2025).
--                           Em 2025 é a própria fase. Em 2022 a 2024 é a fase (ou par de fases) de 2025 equivalente.
--   grupo_fase / grupo_fase_ordem = mesma categoria nos 4 anos (D21): em 2025, Alfa e Fase 1 viram
--                           "Alfa e Fase 1", Fases 6 e 7 viram "Fases 6 e 7", Fases 8 e 9 viram "Fases 8 e 9".
--   segmento             = Ensino básico (grupos 1 a 8), Casa Mágica (9), Universitário (10), Formado (11). D18.
--   descricao_fase_ideal = texto oficial da "Fase ideal" daquele ano, de onde sai o ano escolar.
--   ano_escolar_*        = escala comum de ano escolar (1 a 9 = fundamental, 10 a 12 = 1º a 3º EM, 13 = universitário).
-- Para 2022 e 2023 a equivalência usa a estrutura de 2024 (suposição registrada na D03, a confirmar com a ONG).
-- A turma 7E (2023 e 2024) é a Casa Mágica, que o documento de 2025 descreve como 1º ao 3º EM (10 a 12).
-- A fase 9 de 2024 (Formados) não tem texto de fase ideal: ano escolar fica NULL.
CREATE OR REPLACE TABLE workspace.gold.fase_equivalencia
COMMENT 'Gold: referência da equivalência de fases entre anos (D03, D21). Uma linha por ano + fase (+ turma 7E). Usada para montar gold.aluno_ano. Gerada por notebooks/03_gold/03_camada_gold.sql.'
AS
SELECT
  CAST(ano AS INT)                   AS ano,
  CAST(fase_num AS INT)              AS fase_num,
  casa_magica_7e,
  fase_equivalente_2025,
  grupo_fase,
  CAST(grupo_fase_ordem AS INT)      AS grupo_fase_ordem,
  segmento,
  descricao_fase_ideal,
  CAST(ano_escolar_ini AS INT)       AS ano_escolar_ini,
  CAST(ano_escolar_fim AS INT)       AS ano_escolar_fim,
  CAST(ano_escolar_medio AS DOUBLE)  AS ano_escolar_medio
FROM VALUES
  -- ano, fase_num, casa_magica_7e, fase_equivalente_2025, grupo_fase, grupo_fase_ordem, segmento, descricao_fase_ideal, ano_escolar_ini, ano_escolar_fim, ano_escolar_medio
  (2022, 0, false, 'Alfa e Fase 1',            'Alfa e Fase 1',            1,  'Ensino básico', 'ALFA  (2º e 3º ano)',          2,  3,  2.5),
  (2022, 1, false, 'Fase 2',                   'Fase 2',                   2,  'Ensino básico', 'Fase 1 (4º ano)',              4,  4,  4.0),
  (2022, 2, false, 'Fase 3',                   'Fase 3',                   3,  'Ensino básico', 'Fase 2 (5º e 6º ano)',         5,  6,  5.5),
  (2022, 3, false, 'Fase 4',                   'Fase 4',                   4,  'Ensino básico', 'Fase 3 (7º e 8º ano)',         7,  8,  7.5),
  (2022, 4, false, 'Fase 5',                   'Fase 5',                   5,  'Ensino básico', 'Fase 4 (9º ano)',              9,  9,  9.0),
  (2022, 5, false, 'Fases 6 e 7',              'Fases 6 e 7',              6,  'Ensino básico', 'Fase 5 (1º EM)',               10, 10, 10.0),
  (2022, 6, false, 'Fases 8 e 9',              'Fases 8 e 9',              7,  'Ensino básico', 'Fase 6 (2º EM)',               11, 11, 11.0),
  (2022, 7, false, 'Fase 10',                  'Fase 10',                  8,  'Ensino básico', 'Fase 7 (3º EM)',               12, 12, 12.0),
  (2022, 8, false, 'Fase 12 (Universitários)', 'Fase 12 (Universitários)', 10, 'Universitário', 'Fase 8 (Universitários)',      13, 13, 13.0),
  (2023, 0, false, 'Alfa e Fase 1',            'Alfa e Fase 1',            1,  'Ensino básico', 'ALFA (1° e 2° ano)',           1,  2,  1.5),
  (2023, 1, false, 'Fase 2',                   'Fase 2',                   2,  'Ensino básico', 'Fase 1 (3° e 4° ano)',         3,  4,  3.5),
  (2023, 2, false, 'Fase 3',                   'Fase 3',                   3,  'Ensino básico', 'Fase 2 (5° e 6° ano)',         5,  6,  5.5),
  (2023, 3, false, 'Fase 4',                   'Fase 4',                   4,  'Ensino básico', 'Fase 3 (7° e 8° ano)',         7,  8,  7.5),
  (2023, 4, false, 'Fase 5',                   'Fase 5',                   5,  'Ensino básico', 'Fase 4 (9° ano)',              9,  9,  9.0),
  (2023, 5, false, 'Fases 6 e 7',              'Fases 6 e 7',              6,  'Ensino básico', 'Fase 5 (1° EM)',               10, 10, 10.0),
  (2023, 6, false, 'Fases 8 e 9',              'Fases 8 e 9',              7,  'Ensino básico', 'Fase 6 (2° EM)',               11, 11, 11.0),
  (2023, 7, false, 'Fase 10',                  'Fase 10',                  8,  'Ensino básico', 'Fase 7 (3° EM)',               12, 12, 12.0),
  (2023, 7, true,  'Fase 11 (Casa Mágica)',    'Fase 11 (Casa Mágica)',    9,  'Casa Mágica',   'Turma 7E = Casa Mágica (1º ao 3º EM)', 10, 12, 11.0),
  (2023, 8, false, 'Fase 12 (Universitários)', 'Fase 12 (Universitários)', 10, 'Universitário', 'Fase 8 (Universitários)',      13, 13, 13.0),
  (2024, 0, false, 'Alfa e Fase 1',            'Alfa e Fase 1',            1,  'Ensino básico', 'ALFA (1° e 2° ano)',           1,  2,  1.5),
  (2024, 1, false, 'Fase 2',                   'Fase 2',                   2,  'Ensino básico', 'Fase 1 (3° e 4° ano)',         3,  4,  3.5),
  (2024, 2, false, 'Fase 3',                   'Fase 3',                   3,  'Ensino básico', 'Fase 2 (5° e 6° ano)',         5,  6,  5.5),
  (2024, 3, false, 'Fase 4',                   'Fase 4',                   4,  'Ensino básico', 'Fase 3 (7° e 8° ano)',         7,  8,  7.5),
  (2024, 4, false, 'Fase 5',                   'Fase 5',                   5,  'Ensino básico', 'Fase 4 (9° ano)',              9,  9,  9.0),
  (2024, 5, false, 'Fases 6 e 7',              'Fases 6 e 7',              6,  'Ensino básico', 'Fase 5 (1° EM)',               10, 10, 10.0),
  (2024, 6, false, 'Fases 8 e 9',              'Fases 8 e 9',              7,  'Ensino básico', 'Fase 6 (2° EM)',               11, 11, 11.0),
  (2024, 7, false, 'Fase 10',                  'Fase 10',                  8,  'Ensino básico', 'Fase 7 (3° EM)',               12, 12, 12.0),
  (2024, 7, true,  'Fase 11 (Casa Mágica)',    'Fase 11 (Casa Mágica)',    9,  'Casa Mágica',   'Turma 7E = Casa Mágica (1º ao 3º EM)', 10, 12, 11.0),
  (2024, 8, false, 'Fase 12 (Universitários)', 'Fase 12 (Universitários)', 10, 'Universitário', 'Fase 8 (Universitários)',      13, 13, 13.0),
  (2024, 9, false, 'Fase 13 (Formados)',       'Fase 13 (Formados)',       11, 'Formado',       CAST(NULL AS STRING),           CAST(NULL AS INT), CAST(NULL AS INT), CAST(NULL AS DOUBLE)),
  (2025, 0, false, 'Alfa',                     'Alfa e Fase 1',            1,  'Ensino básico', 'ALFA (1° e 2° ano)',           1,  2,  1.5),
  (2025, 1, false, 'Fase 1',                   'Alfa e Fase 1',            1,  'Ensino básico', 'Fase 1 (3° ano)',              3,  3,  3.0),
  (2025, 2, false, 'Fase 2',                   'Fase 2',                   2,  'Ensino básico', 'Fase 2 (4° ano)',              4,  4,  4.0),
  (2025, 3, false, 'Fase 3',                   'Fase 3',                   3,  'Ensino básico', 'Fase 3 (5° ano)',              5,  5,  5.0),
  (2025, 4, false, 'Fase 4',                   'Fase 4',                   4,  'Ensino básico', 'Fase 4 (6° ano)',              6,  6,  6.0),
  (2025, 5, false, 'Fase 5',                   'Fase 5',                   5,  'Ensino básico', 'Fase 5 (7° ano)',              7,  7,  7.0),
  (2025, 6, false, 'Fase 6',                   'Fases 6 e 7',              6,  'Ensino básico', 'Fase 6 (8° ano)',              8,  8,  8.0),
  (2025, 7, false, 'Fase 7',                   'Fases 6 e 7',              6,  'Ensino básico', 'Fase 7 (9° ano)',              9,  9,  9.0),
  (2025, 8, false, 'Fase 8',                   'Fases 8 e 9',              7,  'Ensino básico', 'Fase 8 (1° EM)',               10, 10, 10.0),
  (2025, 9, false, 'Fase 9',                   'Fases 8 e 9',              7,  'Ensino básico', 'Fase 9 (2° EM)',               11, 11, 11.0),
  (2025, 10, false, 'Fase 10',                 'Fase 10',                  8,  'Ensino básico', 'Fase 10 (3° EM)',              12, 12, 12.0),
  (2025, 11, false, 'Fase 11 (Casa Mágica)',   'Fase 11 (Casa Mágica)',    9,  'Casa Mágica',   'Fase 11 (Casa Mágica)',        10, 12, 11.0)
AS t(ano, fase_num, casa_magica_7e, fase_equivalente_2025, grupo_fase, grupo_fase_ordem, segmento,
     descricao_fase_ideal, ano_escolar_ini, ano_escolar_fim, ano_escolar_medio);

-- COMMAND ----------

-- Célula 3: fato principal, 1 linha por id_aluno por ano.
-- Vem da silver + equivalência de fases (célula 2) + colunas de leitura (D16, D17, D18).
-- Ficam fora: nome e ra (use id_aluno), data_nasc (ano_nasc basta) e escola (nome da escola, não usado).
CREATE OR REPLACE TABLE workspace.gold.aluno_ano
COMMENT 'Gold: fato principal, 1 linha por id_aluno por ano (2022 a 2025). Indicadores oficiais da base (não recalculados) + colunas de leitura: fase comparável entre anos (D03, D21), faixa de defasagem (D16), tipo de instituição (D17), segmento (D18). Para médias de indicadores filtre tem_indicadores = true e informe o n. Gerada por notebooks/03_gold/03_camada_gold.sql.'
AS
SELECT
  s.ano,
  s.id_aluno,
  s.metodo_vinculo,
  -- Fase: dentro do ano (fase_num) e comparável entre anos (grupo_fase), D03 e D21
  s.fase_num,
  s.fase_original,
  s.turma,
  f.fase_equivalente_2025,
  f.grupo_fase,
  f.grupo_fase_ordem,
  f.segmento,                                                -- D18
  f.ano_escolar_ini,
  f.ano_escolar_fim,
  f.ano_escolar_medio,
  s.fase_ideal,
  -- Defasagem: valor da base + faixa pelo IAN da base (D16)
  s.defasagem,
  CASE s.ian WHEN 10  THEN 'Em fase'
             WHEN 5   THEN 'Moderada (1 a 2 fases)'
             WHEN 2.5 THEN 'Severa (3 ou mais fases)'
  END                                                        AS faixa_defasagem,
  CASE s.ian WHEN 10 THEN 1 WHEN 5 THEN 2 WHEN 2.5 THEN 3 END AS faixa_defasagem_ordem,
  -- Perfil do aluno
  s.idade,
  s.ano_nasc,
  s.genero,
  s.ano_ingresso,
  s.ano - s.ano_ingresso                                     AS anos_no_programa,
  -- D17: agrupa as categorias de instituição, que mudam entre os anos
  CASE WHEN s.instituicao_ensino IN ('Escola Pública', 'Pública') THEN 'Pública'
       WHEN s.instituicao_ensino LIKE 'Privada%'
         OR s.instituicao_ensino IN ('Rede Decisão', 'Escola JP II') THEN 'Privada'
       WHEN s.instituicao_ensino LIKE 'Concluiu%'
         OR s.instituicao_ensino LIKE 'Bolsista Universit%' THEN 'Concluiu EM / universitário'
       ELSE 'Outros'
  END                                                        AS tipo_instituicao,
  s.instituicao_ensino,
  -- Indicadores oficiais (não recalculados, D02 e D10)
  s.inde IS NOT NULL                                         AS tem_indicadores,   -- D18
  s.inde,
  s.pedra,
  CASE s.pedra WHEN 'Quartzo' THEN 1 WHEN 'Ágata' THEN 2
               WHEN 'Ametista' THEN 3 WHEN 'Topázio' THEN 4 END AS pedra_ordem,
  s.ian,
  s.ida,
  s.ieg,
  s.iaa,
  s.ips,
  s.ipp,
  s.ipv,
  s.nota_mat,
  s.nota_por,
  s.nota_ing,
  s.n_av,
  s.atingiu_pv,
  s.indicado
FROM workspace.silver.aluno_ano s
LEFT JOIN workspace.gold.fase_equivalencia f
  ON  f.ano = s.ano
  AND f.fase_num = s.fase_num
  -- a turma 7E da fase 7 em 2023 e 2024 é a Casa Mágica (D03)
  AND f.casa_magica_7e = (s.ano IN (2023, 2024) AND s.fase_num = 7 AND s.turma = '7E');

-- COMMAND ----------

-- Célula 4: trajetória, o aluno do ano t para o ano t+1 (t = 2022, 2023, 2024).
-- Uma linha por id_aluno presente no ano t. O ano seguinte é procurado pelo id_aluno (D14).
-- D19: "não aparece no ano seguinte" é saída aproximada (desistência, formatura ou transferência,
--      a base não diz qual). Universitários e formados ficam fora do denominador (elegivel_taxa_saida = false).
-- A transição 2024 -> 2025 depende do vínculo paliativo do id_aluno em 2025 (D14).
CREATE OR REPLACE TABLE workspace.gold.aluno_trajetoria
COMMENT 'Gold: 1 linha por id_aluno presente no ano t (2022 a 2024), com o que aconteceu no ano t+1: permanência, mudança de Pedra e variação dos indicadores. Saída = não aparece no ano seguinte (aproximação, D19). 2024 -> 2025 depende do vínculo paliativo do id_aluno (D14). Gerada por notebooks/03_gold/03_camada_gold.sql.'
AS
SELECT
  a.id_aluno,
  a.ano                                                     AS ano_origem,
  a.ano + 1                                                 AS ano_destino,
  CONCAT(CAST(a.ano AS STRING), ' -> ', CAST(a.ano + 1 AS STRING)) AS transicao,
  -- Permanência e saída (D19)
  b.id_aluno IS NOT NULL                                    AS permaneceu_ano_seguinte,
  a.segmento NOT IN ('Universitário', 'Formado')            AS elegivel_taxa_saida,
  a.segmento NOT IN ('Universitário', 'Formado') AND b.id_aluno IS NULL AS saiu_ano_seguinte,
  b.metodo_vinculo                                          AS metodo_vinculo_destino,
  -- Situação no ano de origem
  a.grupo_fase                                              AS grupo_fase_origem,
  a.grupo_fase_ordem                                        AS grupo_fase_ordem_origem,
  a.segmento                                                AS segmento_origem,
  a.ano_escolar_medio                                       AS ano_escolar_medio_origem,
  a.faixa_defasagem                                         AS faixa_defasagem_origem,
  a.faixa_defasagem_ordem                                   AS faixa_defasagem_ordem_origem,
  a.genero,
  a.idade                                                   AS idade_origem,
  a.tipo_instituicao                                        AS tipo_instituicao_origem,
  a.anos_no_programa                                        AS anos_no_programa_origem,
  a.tem_indicadores                                         AS tem_indicadores_origem,
  a.pedra                                                   AS pedra_origem,
  a.pedra_ordem                                             AS pedra_ordem_origem,
  a.inde                                                    AS inde_origem,
  a.ian                                                     AS ian_origem,
  a.ida                                                     AS ida_origem,
  a.ieg                                                     AS ieg_origem,
  a.iaa                                                     AS iaa_origem,
  a.ips                                                     AS ips_origem,
  a.ipp                                                     AS ipp_origem,
  a.ipv                                                     AS ipv_origem,
  -- Situação no ano seguinte (NULL se não apareceu)
  b.grupo_fase                                              AS grupo_fase_destino,
  b.pedra                                                   AS pedra_destino,
  b.pedra_ordem                                             AS pedra_ordem_destino,
  b.inde                                                    AS inde_destino,
  CASE WHEN a.pedra_ordem IS NULL OR b.pedra_ordem IS NULL THEN NULL
       WHEN b.pedra_ordem > a.pedra_ordem THEN 'Subiu'
       WHEN b.pedra_ordem = a.pedra_ordem THEN 'Manteve'
       ELSE 'Desceu'
  END                                                       AS mudanca_pedra,
  -- Variação dos indicadores (ano seguinte - ano de origem), NULL se faltar um dos dois
  b.inde - a.inde                                           AS var_inde,
  b.ian  - a.ian                                            AS var_ian,
  b.ida  - a.ida                                            AS var_ida,
  b.ieg  - a.ieg                                            AS var_ieg,
  b.iaa  - a.iaa                                            AS var_iaa,
  b.ips  - a.ips                                            AS var_ips,
  b.ipp  - a.ipp                                            AS var_ipp,
  b.ipv  - a.ipv                                            AS var_ipv
FROM workspace.gold.aluno_ano a
LEFT JOIN workspace.gold.aluno_ano b
  ON b.id_aluno = a.id_aluno AND b.ano = a.ano + 1
WHERE a.ano <= 2024;

-- COMMAND ----------

-- Célula 5: comentários das colunas de gold.fase_equivalencia.
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN ano                   COMMENT 'Ano da avaliação PEDE.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN fase_num              COMMENT 'Número da fase no próprio ano (ALFA = 0), igual a silver.aluno_ano.fase_num.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN casa_magica_7e        COMMENT 'true só para a fase 7, turma 7E, de 2023 e 2024 (Casa Mágica).';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN fase_equivalente_2025 COMMENT 'Fase no vocabulário de 2025, pela tabela oficial do documento PEDE 2025 (D03). Em 2025 é a própria fase.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN grupo_fase            COMMENT 'Categoria de fase igual nos 4 anos, para comparar anos (D21).';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN grupo_fase_ordem      COMMENT 'Ordem de grupo_fase (1 = Alfa e Fase 1 até 11 = Formados), para ordenar gráficos.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN segmento              COMMENT 'Ensino básico, Casa Mágica, Universitário ou Formado (D18).';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN descricao_fase_ideal  COMMENT 'Texto oficial da Fase ideal daquele ano, origem do ano escolar.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN ano_escolar_ini       COMMENT 'Primeiro ano escolar coberto pela fase (1 a 9 = fundamental, 10 a 12 = 1º a 3º EM, 13 = universitário).';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN ano_escolar_fim       COMMENT 'Último ano escolar coberto pela fase.';
ALTER TABLE workspace.gold.fase_equivalencia ALTER COLUMN ano_escolar_medio     COMMENT 'Ponto médio da faixa de ano escolar: escala comum entre anos (D03).';

-- COMMAND ----------

-- Célula 6: comentários das colunas de gold.aluno_ano (o Genie usa estes textos).
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano                   COMMENT 'Ano da avaliação PEDE (2022 a 2025).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN id_aluno              COMMENT 'Chave do aluno entre os anos (D14). Use para contar alunos e seguir trajetórias.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN metodo_vinculo        COMMENT 'Como o id_aluno foi definido (em 2025, vínculo paliativo por impressão digital, D14).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN fase_num              COMMENT 'Número da fase no próprio ano (ALFA = 0). Só compare dentro do mesmo ano: entre anos use grupo_fase.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN fase_original         COMMENT 'Fase como veio na base (ex.: ALFA, FASE 3, 3B).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN turma                 COMMENT 'Turma como veio na base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN fase_equivalente_2025 COMMENT 'Fase no vocabulário de 2025, pela tabela oficial (D03). Em 2022 a 2024 pode ser um par de fases (ex.: Fases 6 e 7).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN grupo_fase            COMMENT 'Fase comparável entre os 4 anos, no vocabulário de 2025 (D03, D21). Use esta coluna para comparar fases entre anos. Equivalência aproximada (±1 fase).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN grupo_fase_ordem      COMMENT 'Ordem de grupo_fase (1 = Alfa e Fase 1 até 11 = Formados), para ordenar.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN segmento              COMMENT 'Ensino básico, Casa Mágica, Universitário ou Formado (D18). Universitários e formados não têm INDE nem IDA.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano_escolar_ini       COMMENT 'Primeiro ano escolar coberto pela fase do aluno (D03).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano_escolar_fim       COMMENT 'Último ano escolar coberto pela fase do aluno (D03).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano_escolar_medio     COMMENT 'Ano escolar médio da fase (1 a 9 = fundamental, 10 a 12 = 1º a 3º EM, 13 = universitário). Escala comum entre anos (D03). Use para recortes de Ensino Médio.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN fase_ideal            COMMENT 'Fase ideal para a idade, texto da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN defasagem             COMMENT 'Defasagem = fase efetiva - fase ideal, valor da base. Negativo = atrasado.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN faixa_defasagem       COMMENT 'Faixa de defasagem pelo IAN da base (D16): Em fase (IAN 10, defasagem >= 0), Moderada (IAN 5, 1 a 2 fases), Severa (IAN 2,5, 3 ou mais fases).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN faixa_defasagem_ordem COMMENT 'Ordem de faixa_defasagem: 1 = Em fase, 2 = Moderada, 3 = Severa.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN idade                 COMMENT 'Idade em anos, valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano_nasc              COMMENT 'Ano de nascimento.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN genero                COMMENT 'Feminino ou Masculino.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ano_ingresso          COMMENT 'Ano de ingresso na Passos Mágicos.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN anos_no_programa      COMMENT 'Anos no programa = ano - ano_ingresso (0 = ingressou no próprio ano).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN tipo_instituicao      COMMENT 'Tipo de instituição de ensino agrupado (D17): Pública, Privada (inclui bolsa, apadrinhamento, parceria, Rede Decisão e Escola JP II), Concluiu EM / universitário, Outros.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN instituicao_ensino    COMMENT 'Instituição de ensino como veio na base (categorias mudam entre anos).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN tem_indicadores       COMMENT 'true se o aluno tem INDE no ano. Filtre tem_indicadores = true em médias de indicadores (D18).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN inde                  COMMENT 'INDE do ano, índice global (0 a 10), valor oficial da base, não recalculado.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN pedra                 COMMENT 'Pedra do ano pelo INDE: Quartzo, Ágata, Ametista, Topázio (valor oficial da base, D02).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN pedra_ordem           COMMENT 'Ordem da Pedra: 1 = Quartzo, 2 = Ágata, 3 = Ametista, 4 = Topázio.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ian                   COMMENT 'IAN, adequação de nível (10, 5 ou 2,5), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ida                   COMMENT 'IDA, desempenho acadêmico (0 a 10), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ieg                   COMMENT 'IEG, engajamento (0 a 10), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN iaa                   COMMENT 'IAA, autoavaliação (0 a 10), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ips                   COMMENT 'IPS, psicossocial (0 a 10), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ipp                   COMMENT 'IPP, psicopedagógico (0 a 10), valor da base. NULL em 2022 (não existe).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN ipv                   COMMENT 'IPV, ponto de virada (0 a 10), valor da base.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN nota_mat              COMMENT 'Nota de Matemática.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN nota_por              COMMENT 'Nota de Português.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN nota_ing              COMMENT 'Nota de Inglês (muitos nulos: nem todas as fases têm inglês).';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN n_av                  COMMENT 'Número de avaliações do aluno no ano.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN atingiu_pv            COMMENT 'Atingiu o ponto de virada (Sim/Não). Só existe em 2022.';
ALTER TABLE workspace.gold.aluno_ano ALTER COLUMN indicado              COMMENT 'Indicado (Sim/Não). Só existe em 2022.';

-- COMMAND ----------

-- Célula 7: comentários das colunas de gold.aluno_trajetoria (o Genie usa estes textos).
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN id_aluno                     COMMENT 'Chave do aluno entre os anos (D14).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ano_origem                   COMMENT 'Ano t (2022, 2023 ou 2024).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ano_destino                  COMMENT 'Ano t+1.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN transicao                    COMMENT 'Texto da transição, ex.: 2023 -> 2024.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN permaneceu_ano_seguinte      COMMENT 'true se o aluno aparece no ano seguinte. Em 2024 -> 2025 depende do vínculo paliativo (D14).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN elegivel_taxa_saida          COMMENT 'true se o aluno entra no denominador da taxa de saída: universitários e formados ficam fora (D19).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN saiu_ano_seguinte            COMMENT 'true se é elegível e não aparece no ano seguinte. Saída aproximada (desistência, formatura ou transferência), não é evasão confirmada (D19).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN metodo_vinculo_destino       COMMENT 'Como o id_aluno foi definido no ano seguinte (D14).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN grupo_fase_origem            COMMENT 'Fase comparável no ano de origem (D03, D21).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN grupo_fase_ordem_origem      COMMENT 'Ordem de grupo_fase_origem, para ordenar.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN segmento_origem              COMMENT 'Segmento no ano de origem (D18).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ano_escolar_medio_origem     COMMENT 'Ano escolar médio no ano de origem (10 a 12 = Ensino Médio).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN faixa_defasagem_origem       COMMENT 'Faixa de defasagem no ano de origem (D16).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN faixa_defasagem_ordem_origem COMMENT 'Ordem da faixa de defasagem no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN genero                       COMMENT 'Feminino ou Masculino.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN idade_origem                 COMMENT 'Idade no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN tipo_instituicao_origem      COMMENT 'Tipo de instituição no ano de origem (D17).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN anos_no_programa_origem      COMMENT 'Anos no programa no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN tem_indicadores_origem       COMMENT 'true se o aluno tinha INDE no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN pedra_origem                 COMMENT 'Pedra no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN pedra_ordem_origem           COMMENT 'Ordem da Pedra no ano de origem (1 = Quartzo a 4 = Topázio).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN inde_origem                  COMMENT 'INDE no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ian_origem                   COMMENT 'IAN no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ida_origem                   COMMENT 'IDA no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ieg_origem                   COMMENT 'IEG no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN iaa_origem                   COMMENT 'IAA no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ips_origem                   COMMENT 'IPS no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ipp_origem                   COMMENT 'IPP no ano de origem (NULL em 2022).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN ipv_origem                   COMMENT 'IPV no ano de origem.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN grupo_fase_destino           COMMENT 'Fase comparável no ano seguinte (NULL se não apareceu).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN pedra_destino                COMMENT 'Pedra no ano seguinte (NULL se não apareceu ou sem Pedra).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN pedra_ordem_destino          COMMENT 'Ordem da Pedra no ano seguinte.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN inde_destino                 COMMENT 'INDE no ano seguinte.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN mudanca_pedra                COMMENT 'Subiu, Manteve ou Desceu de Pedra entre os dois anos. NULL se faltar a Pedra em um dos anos.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_inde                     COMMENT 'Variação do INDE (ano seguinte - ano de origem).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ian                      COMMENT 'Variação do IAN.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ida                      COMMENT 'Variação do IDA.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ieg                      COMMENT 'Variação do IEG.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_iaa                      COMMENT 'Variação do IAA.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ips                      COMMENT 'Variação do IPS.';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ipp                      COMMENT 'Variação do IPP (só a partir de 2023 -> 2024).';
ALTER TABLE workspace.gold.aluno_trajetoria ALTER COLUMN var_ipv                      COMMENT 'Variação do IPV.';

-- COMMAND ----------

-- Célula 8: metric view dos indicadores por aluno e ano (D20).
-- Uma fonte só (gold.aluno_ano). Cada medida é calculada na hora da consulta, no recorte pedido
-- (ano, grupo_fase, Pedra…), então média e percentual estão sempre certos para o recorte.
-- Médias ignoram NULL: cada média tem a sua contagem (n_com_...) para informar o n.
-- Consulta: SELECT ano, MEASURE(inde_medio), MEASURE(n_com_inde) FROM workspace.gold.mv_indicadores_aluno GROUP BY ALL
CREATE OR REPLACE VIEW workspace.gold.mv_indicadores_aluno
WITH METRICS
LANGUAGE YAML
AS $$
version: 1.1
source: workspace.gold.aluno_ano
comment: "Indicadores PEDE (Passos Mágicos) por aluno e ano, 2022 a 2025. Valores oficiais da base, não recalculados. Toda média vem com a sua contagem n_com_<indicador>. Para comparar fases entre anos use grupo_fase."
dimensions:
  - name: ano
    expr: ano
    comment: "Ano da avaliação PEDE (2022 a 2025)."
  - name: grupo_fase
    expr: grupo_fase
    comment: "Fase comparável entre anos, no vocabulário de 2025 (equivalência aproximada, ±1 fase)."
  - name: grupo_fase_ordem
    expr: grupo_fase_ordem
    comment: "Ordem de grupo_fase (1 = Alfa e Fase 1 até 11 = Formados)."
  - name: fase_equivalente_2025
    expr: fase_equivalente_2025
    comment: "Fase no vocabulário de 2025. Em 2025 é a fase exata."
  - name: fase_num
    expr: fase_num
    comment: "Número da fase dentro do ano. Não comparar entre anos."
  - name: segmento
    expr: segmento
    comment: "Ensino básico, Casa Mágica, Universitário ou Formado."
  - name: ano_escolar_medio
    expr: ano_escolar_medio
    comment: "Ano escolar médio da fase (10 a 12 = Ensino Médio)."
  - name: pedra
    expr: pedra
    comment: "Pedra do ano (Quartzo, Ágata, Ametista, Topázio)."
  - name: pedra_ordem
    expr: pedra_ordem
    comment: "Ordem da Pedra (1 = Quartzo a 4 = Topázio)."
  - name: faixa_defasagem
    expr: faixa_defasagem
    comment: "Em fase, Moderada (1 a 2 fases) ou Severa (3 ou mais fases), pelo IAN."
  - name: genero
    expr: genero
    comment: "Feminino ou Masculino."
  - name: tipo_instituicao
    expr: tipo_instituicao
    comment: "Pública, Privada, Concluiu EM / universitário ou Outros."
  - name: anos_no_programa
    expr: anos_no_programa
    comment: "Anos desde o ingresso na Passos Mágicos."
  - name: tem_indicadores
    expr: tem_indicadores
    comment: "true se o aluno tem INDE no ano."
measures:
  - name: n_alunos
    expr: COUNT(1)
    comment: "Número de alunos (linhas aluno x ano) no recorte."
  - name: n_alunos_distintos
    expr: COUNT(DISTINCT id_aluno)
    comment: "Número de alunos diferentes (id_aluno). Igual a n_alunos quando o recorte tem um ano só."
  - name: n_com_inde
    expr: COUNT(inde)
    comment: "Alunos com INDE no recorte (n da média de INDE)."
  - name: inde_medio
    expr: AVG(inde)
    comment: "Média do INDE (0 a 10)."
  - name: n_com_ian
    expr: COUNT(ian)
    comment: "Alunos com IAN no recorte."
  - name: ian_medio
    expr: AVG(ian)
    comment: "Média do IAN."
  - name: n_com_ida
    expr: COUNT(ida)
    comment: "Alunos com IDA no recorte."
  - name: ida_medio
    expr: AVG(ida)
    comment: "Média do IDA, desempenho acadêmico (0 a 10)."
  - name: n_com_ieg
    expr: COUNT(ieg)
    comment: "Alunos com IEG no recorte."
  - name: ieg_medio
    expr: AVG(ieg)
    comment: "Média do IEG, engajamento (0 a 10)."
  - name: n_com_iaa
    expr: COUNT(iaa)
    comment: "Alunos com IAA no recorte."
  - name: iaa_medio
    expr: AVG(iaa)
    comment: "Média do IAA, autoavaliação (0 a 10)."
  - name: n_com_ips
    expr: COUNT(ips)
    comment: "Alunos com IPS no recorte."
  - name: ips_medio
    expr: AVG(ips)
    comment: "Média do IPS, psicossocial (0 a 10)."
  - name: n_com_ipp
    expr: COUNT(ipp)
    comment: "Alunos com IPP no recorte (IPP não existe em 2022)."
  - name: ipp_medio
    expr: AVG(ipp)
    comment: "Média do IPP, psicopedagógico (0 a 10)."
  - name: n_com_ipv
    expr: COUNT(ipv)
    comment: "Alunos com IPV no recorte."
  - name: ipv_medio
    expr: AVG(ipv)
    comment: "Média do IPV, ponto de virada (0 a 10)."
  - name: defasagem_media
    expr: AVG(defasagem)
    comment: "Média da defasagem (negativo = atrasado)."
  - name: n_com_faixa_defasagem
    expr: COUNT(faixa_defasagem)
    comment: "Alunos com faixa de defasagem (denominador dos percentuais de defasagem)."
  - name: n_em_fase
    expr: COUNT(1) FILTER (WHERE faixa_defasagem = 'Em fase')
    comment: "Alunos em fase (IAN 10)."
  - name: n_defasagem_moderada
    expr: COUNT(1) FILTER (WHERE faixa_defasagem = 'Moderada (1 a 2 fases)')
    comment: "Alunos com defasagem moderada (IAN 5)."
  - name: n_defasagem_severa
    expr: COUNT(1) FILTER (WHERE faixa_defasagem = 'Severa (3 ou mais fases)')
    comment: "Alunos com defasagem severa (IAN 2,5)."
  - name: pct_em_fase
    expr: MEASURE(n_em_fase) * 100.0 / NULLIF(MEASURE(n_com_faixa_defasagem), 0)
    comment: "Percentual (0 a 100) de alunos em fase."
  - name: pct_defasagem_moderada
    expr: MEASURE(n_defasagem_moderada) * 100.0 / NULLIF(MEASURE(n_com_faixa_defasagem), 0)
    comment: "Percentual (0 a 100) de alunos com defasagem moderada."
  - name: pct_defasagem_severa
    expr: MEASURE(n_defasagem_severa) * 100.0 / NULLIF(MEASURE(n_com_faixa_defasagem), 0)
    comment: "Percentual (0 a 100) de alunos com defasagem severa."
  - name: n_com_pedra
    expr: COUNT(pedra)
    comment: "Alunos com Pedra no recorte (denominador dos percentuais de Pedra)."
  - name: n_quartzo
    expr: COUNT(1) FILTER (WHERE pedra = 'Quartzo')
    comment: "Alunos na Pedra Quartzo."
  - name: n_agata
    expr: COUNT(1) FILTER (WHERE pedra = 'Ágata')
    comment: "Alunos na Pedra Ágata."
  - name: n_ametista
    expr: COUNT(1) FILTER (WHERE pedra = 'Ametista')
    comment: "Alunos na Pedra Ametista."
  - name: n_topazio
    expr: COUNT(1) FILTER (WHERE pedra = 'Topázio')
    comment: "Alunos na Pedra Topázio."
  - name: pct_quartzo
    expr: MEASURE(n_quartzo) * 100.0 / NULLIF(MEASURE(n_com_pedra), 0)
    comment: "Percentual (0 a 100) de alunos com Pedra que estão em Quartzo."
  - name: pct_agata
    expr: MEASURE(n_agata) * 100.0 / NULLIF(MEASURE(n_com_pedra), 0)
    comment: "Percentual (0 a 100) de alunos com Pedra que estão em Ágata."
  - name: pct_ametista
    expr: MEASURE(n_ametista) * 100.0 / NULLIF(MEASURE(n_com_pedra), 0)
    comment: "Percentual (0 a 100) de alunos com Pedra que estão em Ametista."
  - name: pct_topazio
    expr: MEASURE(n_topazio) * 100.0 / NULLIF(MEASURE(n_com_pedra), 0)
    comment: "Percentual (0 a 100) de alunos com Pedra que estão em Topázio."
$$;

-- COMMAND ----------

-- Célula 9: metric view da trajetória (D20), sobre gold.aluno_trajetoria.
-- Taxa de saída só conta alunos elegíveis (D19). Percentuais de Pedra só contam quem tem Pedra nos dois anos.
-- Consulta: SELECT transicao, MEASURE(taxa_saida_pct), MEASURE(n_elegiveis_saida) FROM workspace.gold.mv_trajetoria_aluno GROUP BY ALL
CREATE OR REPLACE VIEW workspace.gold.mv_trajetoria_aluno
WITH METRICS
LANGUAGE YAML
AS $$
version: 1.1
source: workspace.gold.aluno_trajetoria
comment: "Trajetória do aluno do ano t para o ano t+1 (2022 -> 2023, 2023 -> 2024, 2024 -> 2025). Saída = não aparece no ano seguinte, é uma aproximação (desistência, formatura ou transferência). 2024 -> 2025 depende do vínculo paliativo do id_aluno."
dimensions:
  - name: transicao
    expr: transicao
    comment: "Par de anos, ex.: 2023 -> 2024."
  - name: ano_origem
    expr: ano_origem
    comment: "Ano t."
  - name: grupo_fase_origem
    expr: grupo_fase_origem
    comment: "Fase comparável no ano t."
  - name: grupo_fase_ordem_origem
    expr: grupo_fase_ordem_origem
    comment: "Ordem da fase comparável no ano t."
  - name: segmento_origem
    expr: segmento_origem
    comment: "Segmento no ano t."
  - name: ano_escolar_medio_origem
    expr: ano_escolar_medio_origem
    comment: "Ano escolar médio no ano t (10 a 12 = Ensino Médio)."
  - name: pedra_origem
    expr: pedra_origem
    comment: "Pedra no ano t."
  - name: faixa_defasagem_origem
    expr: faixa_defasagem_origem
    comment: "Faixa de defasagem no ano t."
  - name: genero
    expr: genero
    comment: "Feminino ou Masculino."
  - name: tipo_instituicao_origem
    expr: tipo_instituicao_origem
    comment: "Tipo de instituição no ano t."
  - name: anos_no_programa_origem
    expr: anos_no_programa_origem
    comment: "Anos no programa no ano t."
  - name: mudanca_pedra
    expr: mudanca_pedra
    comment: "Subiu, Manteve ou Desceu de Pedra."
measures:
  - name: n_alunos
    expr: COUNT(1)
    comment: "Alunos presentes no ano t."
  - name: n_permaneceu
    expr: COUNT(1) FILTER (WHERE permaneceu_ano_seguinte)
    comment: "Alunos que aparecem no ano t+1."
  - name: n_elegiveis_saida
    expr: COUNT(1) FILTER (WHERE elegivel_taxa_saida)
    comment: "Denominador da taxa de saída (sem universitários e formados)."
  - name: n_saiu
    expr: COUNT(1) FILTER (WHERE saiu_ano_seguinte)
    comment: "Alunos elegíveis que não aparecem no ano t+1."
  - name: taxa_saida_pct
    expr: MEASURE(n_saiu) * 100.0 / NULLIF(MEASURE(n_elegiveis_saida), 0)
    comment: "Percentual (0 a 100) de elegíveis que não aparecem no ano seguinte. Saída aproximada, não evasão confirmada."
  - name: n_com_pedra_dois_anos
    expr: COUNT(mudanca_pedra)
    comment: "Alunos com Pedra no ano t e no ano t+1 (denominador da mudança de Pedra)."
  - name: n_subiu_pedra
    expr: COUNT(1) FILTER (WHERE mudanca_pedra = 'Subiu')
    comment: "Alunos que subiram de Pedra."
  - name: n_manteve_pedra
    expr: COUNT(1) FILTER (WHERE mudanca_pedra = 'Manteve')
    comment: "Alunos que mantiveram a Pedra."
  - name: n_desceu_pedra
    expr: COUNT(1) FILTER (WHERE mudanca_pedra = 'Desceu')
    comment: "Alunos que desceram de Pedra."
  - name: pct_subiu_pedra
    expr: MEASURE(n_subiu_pedra) * 100.0 / NULLIF(MEASURE(n_com_pedra_dois_anos), 0)
    comment: "Percentual (0 a 100) que subiu de Pedra, entre quem tem Pedra nos dois anos."
  - name: pct_desceu_pedra
    expr: MEASURE(n_desceu_pedra) * 100.0 / NULLIF(MEASURE(n_com_pedra_dois_anos), 0)
    comment: "Percentual (0 a 100) que desceu de Pedra, entre quem tem Pedra nos dois anos."
  - name: n_com_var_inde
    expr: COUNT(var_inde)
    comment: "Alunos com INDE nos dois anos (n da variação média de INDE)."
  - name: var_inde_media
    expr: AVG(var_inde)
    comment: "Variação média do INDE (ano t+1 - ano t)."
  - name: n_com_var_ida
    expr: COUNT(var_ida)
    comment: "Alunos com IDA nos dois anos."
  - name: var_ida_media
    expr: AVG(var_ida)
    comment: "Variação média do IDA."
  - name: n_com_var_ieg
    expr: COUNT(var_ieg)
    comment: "Alunos com IEG nos dois anos."
  - name: var_ieg_media
    expr: AVG(var_ieg)
    comment: "Variação média do IEG."
  - name: n_com_var_ips
    expr: COUNT(var_ips)
    comment: "Alunos com IPS nos dois anos."
  - name: var_ips_media
    expr: AVG(var_ips)
    comment: "Variação média do IPS."
  - name: n_com_var_ipv
    expr: COUNT(var_ipv)
    comment: "Alunos com IPV nos dois anos."
  - name: var_ipv_media
    expr: AVG(var_ipv)
    comment: "Variação média do IPV."
$$;

-- COMMAND ----------

-- Conferência 1 (célula 10): gold.aluno_ano tem as mesmas linhas da silver, ano a ano.
-- Esperado: 860 / 1014 / 1156 / 1062, todas OK, e 0 id_aluno duplicado.
SELECT
  s.ano,
  s.linhas_silver,
  g.linhas_gold,
  g.id_aluno_duplicado,
  IF(s.linhas_silver = g.linhas_gold AND g.id_aluno_duplicado = 0, 'OK', 'DIVERGENTE') AS status
FROM (SELECT ano, COUNT(*) AS linhas_silver FROM workspace.silver.aluno_ano GROUP BY ano) s
JOIN (SELECT ano, COUNT(*) AS linhas_gold, COUNT(*) - COUNT(DISTINCT id_aluno) AS id_aluno_duplicado
      FROM workspace.gold.aluno_ano GROUP BY ano) g
  ON g.ano = s.ano
ORDER BY s.ano;

-- COMMAND ----------

-- Conferência 2 (célula 11): toda linha achou a sua fase na referência e as faixas estão coerentes.
-- Esperado: 0 em todas as colunas, exceto sem_ano_escolar = 38 em 2024 (Formados, sem texto de fase ideal).
SELECT
  ano,
  COUNT_IF(grupo_fase IS NULL)                                   AS sem_grupo_fase,
  COUNT_IF(ano_escolar_medio IS NULL)                            AS sem_ano_escolar,
  COUNT_IF(faixa_defasagem IS NULL)                              AS sem_faixa_defasagem,
  COUNT_IF(pedra IS NOT NULL AND pedra_ordem IS NULL)            AS pedra_sem_ordem,
  COUNT_IF(   (faixa_defasagem = 'Em fase' AND defasagem < 0)
           OR (faixa_defasagem = 'Moderada (1 a 2 fases)' AND defasagem NOT IN (-1, -2))
           OR (faixa_defasagem = 'Severa (3 ou mais fases)' AND defasagem > -3)) AS faixa_incoerente,
  COUNT_IF(anos_no_programa < 0)                                 AS anos_no_programa_negativo
FROM workspace.gold.aluno_ano
GROUP BY ALL
ORDER BY ano;

-- COMMAND ----------

-- Conferência 3 (célula 12): alunos por grupo de fase e ano (com n).
-- Esperado: (grupos 1 a 8, depois Casa Mágica, Universitários, Formados)
--   2022: 190 / 192 / 155 / 148 / 76 / 60 / 18 / 21, depois 0 / 0 / 0 (total 860)
--   2023: 231 / 173 / 200 / 132 / 94 / 65 / 33 / 10, depois 13 / 63 / 0 (total 1014)
--   2024: 196 / 185 / 185 / 211 / 115 / 100 / 25 / 12, depois 25 / 64 / 38 (total 1156)
--   2025: 191 / 146 / 219 / 117 / 107 / 177 / 61 / 14, depois 30 / 0 / 0 (total 1062)
SELECT
  grupo_fase_ordem,
  grupo_fase,
  COUNT_IF(ano = 2022) AS n_2022,
  COUNT_IF(ano = 2023) AS n_2023,
  COUNT_IF(ano = 2024) AS n_2024,
  COUNT_IF(ano = 2025) AS n_2025
FROM workspace.gold.aluno_ano
GROUP BY ALL
ORDER BY grupo_fase_ordem;

-- COMMAND ----------

-- Conferência 4 (célula 13): segmento e tipo de instituição por ano (D17, D18).
-- Esperado: Universitários, Formados e a Casa Mágica de 2023 com n_com_indicadores = 0
--   (a base não traz INDE para eles). Ensino básico e Pública: 752 (2022), 809 (2023, 802 com indicadores),
--   912 (2024), 907 (2025). Só 2022 não tem as categorias Outros e Concluiu EM / universitário.
SELECT
  ano,
  segmento,
  tipo_instituicao,
  COUNT(*)                   AS n_alunos,
  COUNT_IF(tem_indicadores)  AS n_com_indicadores
FROM workspace.gold.aluno_ano
GROUP BY ALL
ORDER BY ano, segmento, tipo_instituicao;

-- COMMAND ----------

-- Conferência 5 (célula 14): trajetória por transição (D19).
-- Esperado: 
--   2022 -> 2023: 860 alunos, 600 permaneceram, 260 saíram de 860 elegíveis (30,2%), Pedra 139 subiu / 292 manteve / 139 desceu.
--   2023 -> 2024: 1014 alunos, 765 permaneceram, 245 saíram de 951 elegíveis (25,8%), Pedra 164 / 339 / 175.
--   2024 -> 2025: 1156 alunos, 758 permaneceram, 296 saíram de 1054 elegíveis (28,1%), Pedra 121 / 388 / 249.
--   Em 2024 -> 2025 a saída pode estar superestimada: até 15 alunos de 2025 que ingressaram antes de 2025
--   ficaram sem vínculo (D14) e podem ser alunos de 2024 contados como saída.
SELECT
  transicao,
  COUNT(*)                                   AS n_alunos,
  COUNT_IF(permaneceu_ano_seguinte)          AS n_permaneceu,
  COUNT_IF(elegivel_taxa_saida)              AS n_elegiveis,
  COUNT_IF(saiu_ano_seguinte)                AS n_saiu,
  ROUND(100.0 * COUNT_IF(saiu_ano_seguinte) / COUNT_IF(elegivel_taxa_saida), 1) AS taxa_saida_pct,
  COUNT_IF(mudanca_pedra = 'Subiu')          AS n_subiu_pedra,
  COUNT_IF(mudanca_pedra = 'Manteve')        AS n_manteve_pedra,
  COUNT_IF(mudanca_pedra = 'Desceu')         AS n_desceu_pedra
FROM workspace.gold.aluno_trajetoria
GROUP BY ALL
ORDER BY transicao;

-- COMMAND ----------

-- Conferência 6 (célula 15): a metric view de indicadores bate com a tabela (mesmo cálculo, dois caminhos).
-- Esperado: status OK nos 4 anos.
WITH mv AS (
  SELECT
    ano,
    MEASURE(n_alunos)            AS n_mv,
    MEASURE(n_com_inde)          AS n_inde_mv,
    MEASURE(inde_medio)          AS inde_mv,
    MEASURE(pct_defasagem_severa) AS severa_mv,
    MEASURE(pct_topazio)         AS topazio_mv
  FROM workspace.gold.mv_indicadores_aluno
  GROUP BY ALL
),
tabela AS (
  SELECT
    ano,
    COUNT(*)                                                         AS n_t,
    COUNT(inde)                                                      AS n_inde_t,
    AVG(inde)                                                        AS inde_t,
    100.0 * COUNT_IF(faixa_defasagem = 'Severa (3 ou mais fases)') / COUNT(faixa_defasagem) AS severa_t,
    100.0 * COUNT_IF(pedra = 'Topázio') / COUNT(pedra)               AS topazio_t
  FROM workspace.gold.aluno_ano
  GROUP BY ALL
)
SELECT
  t.ano, m.n_mv, t.n_t, m.n_inde_mv, t.n_inde_t,
  ROUND(m.inde_mv, 4) AS inde_mv, ROUND(t.inde_t, 4) AS inde_t,
  ROUND(m.severa_mv, 2) AS severa_mv, ROUND(t.severa_t, 2) AS severa_t,
  ROUND(m.topazio_mv, 2) AS topazio_mv, ROUND(t.topazio_t, 2) AS topazio_t,
  IF(m.n_mv = t.n_t AND m.n_inde_mv = t.n_inde_t
     AND ABS(m.inde_mv - t.inde_t) < 1e-9
     AND ABS(m.severa_mv - t.severa_t) < 1e-9
     AND ABS(m.topazio_mv - t.topazio_t) < 1e-9, 'OK', 'DIVERGENTE') AS status
FROM tabela t
JOIN mv m ON m.ano = t.ano
ORDER BY t.ano;

-- COMMAND ----------

-- Conferência 7 (célula 16): a metric view de trajetória bate com a tabela.
-- Esperado: status OK nas 3 transições.
WITH mv AS (
  SELECT
    transicao,
    MEASURE(n_alunos)        AS n_mv,
    MEASURE(n_saiu)          AS saiu_mv,
    MEASURE(taxa_saida_pct)  AS taxa_mv,
    MEASURE(pct_subiu_pedra) AS subiu_mv,
    MEASURE(var_inde_media)  AS var_inde_mv
  FROM workspace.gold.mv_trajetoria_aluno
  GROUP BY ALL
),
tabela AS (
  SELECT
    transicao,
    COUNT(*)                                                                AS n_t,
    COUNT_IF(saiu_ano_seguinte)                                             AS saiu_t,
    100.0 * COUNT_IF(saiu_ano_seguinte) / COUNT_IF(elegivel_taxa_saida)     AS taxa_t,
    100.0 * COUNT_IF(mudanca_pedra = 'Subiu') / COUNT(mudanca_pedra)        AS subiu_t,
    AVG(var_inde)                                                           AS var_inde_t
  FROM workspace.gold.aluno_trajetoria
  GROUP BY ALL
)
SELECT
  t.transicao, m.n_mv, t.n_t, m.saiu_mv, t.saiu_t,
  ROUND(m.taxa_mv, 2) AS taxa_mv, ROUND(t.taxa_t, 2) AS taxa_t,
  ROUND(m.subiu_mv, 2) AS subiu_mv, ROUND(t.subiu_t, 2) AS subiu_t,
  ROUND(m.var_inde_mv, 4) AS var_inde_mv, ROUND(t.var_inde_t, 4) AS var_inde_t,
  IF(m.n_mv = t.n_t AND m.saiu_mv = t.saiu_t
     AND ABS(m.taxa_mv - t.taxa_t) < 1e-9
     AND ABS(m.subiu_mv - t.subiu_t) < 1e-9
     AND ABS(m.var_inde_mv - t.var_inde_t) < 1e-9, 'OK', 'DIVERGENTE') AS status
FROM tabela t
JOIN mv m ON m.transicao = t.transicao
ORDER BY t.transicao;
