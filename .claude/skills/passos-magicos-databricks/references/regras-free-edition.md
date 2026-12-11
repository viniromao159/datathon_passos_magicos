# O que roda (e o que não roda) no Databricks Free Edition

Resumo da documentação de limites da Free Edition e do checklist de compatibilidade serverless da
skill oficial `databricks-serverless-migration`.

## Limites do ambiente
- Só **serverless** (notebooks, jobs, SQL). Não dá para criar ou configurar cluster.
- **1 SQL warehouse**, tamanho 2X-Small: dashboard e Genie usam esse warehouse. Mantenha a gold enxuta.
- Jobs: até 5 tarefas simultâneas. Pipelines declarativos: 1 ativo por tipo.
- **Sem R e sem Scala.** Apenas SQL e Python.
- Internet de saída restrita a domínios confiáveis.
- Sem SLA: mantenha todo o código no GitHub.

## Padrões que não funcionam em serverless → substituto
| Não use | Use |
|---|---|
| RDD (`sc.parallelize`, `rdd.map`…) | SQL ou DataFrame |
| `spark.sparkContext`, `sqlContext` | `spark` direto |
| `df.cache()`, `persist()`, `CACHE TABLE` | gravar a etapa como tabela Delta |
| `dbfs:/`, `/dbfs/`, `dbutils.fs.mount` | Volumes: `/Volumes/workspace/<schema>/<volume>/arquivo` |
| `CREATE GLOBAL TEMPORARY VIEW`, `global_temp.` | `CREATE OR REPLACE TEMPORARY VIEW` |
| Variável Hive `${var}` | `DECLARE VARIABLE` ou valor direto |
| `%scala`, `%r` | SQL |
| AutoML | regressão logística ou árvore rasa em notebook (só se pedido — CLAUDE.md, regra 8) |
| `CREATE SCHEMA x` sem catálogo | nome de 3 partes: `workspace.gold.tabela` |

## Funções SQL úteis
`TRY_CAST`, `try_to_timestamp`, `COUNT_IF`, `GROUP BY ALL`, `CORR`, `PERCENTILE_APPROX`,
`COMMENT ON TABLE`, `ALTER TABLE ... ALTER COLUMN ... COMMENT`, `DESCRIBE HISTORY`.
