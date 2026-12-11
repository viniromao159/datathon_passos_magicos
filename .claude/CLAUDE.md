# Instruções para o Claude — Datathon Passos Mágicos (Pós Tech, Fase 5)

Leia este arquivo inteiro antes de qualquer tarefa neste repositório.

---

## 1. Regra de ouro: simples e reprodutível

O grupo precisa **entender, explicar e refazer** tudo o que está aqui, sem depender da IA.
Uma solução que funciona, mas que ninguém do grupo consegue explicar, **é considerada errada**.

Antes de entregar qualquer código, pergunte a si mesmo:

> "Um colega que não participou desta conversa consegue ler, entender e rodar isto sozinho,
> seguindo só o README e os comentários?"

Se a resposta for "não", simplifique antes de entregar.

### Regras práticas

1. **SQL primeiro.** Use SQL (Databricks SQL / Spark SQL) sempre que der. Use Python/PySpark só
   quando o SQL não resolver (ex.: ler o Excel). Diga o motivo quando usar Python.
2. **Nada de bibliotecas extras.** Só o que já vem no Databricks Free Edition. Se algo precisar de
   `pip install`, pergunte antes e justifique.
3. **Sem abstrações desnecessárias.** Nada de classes, frameworks, arquivos de configuração YAML,
   funções genéricas "para reaproveitar depois" ou orquestração. Código linear, de cima para baixo.
4. **Um passo por célula.** Cada célula faz uma coisa só e começa com um comentário dizendo o quê.
5. **Nomes em português, `snake_case`, sem acento:** `tb_aluno_ano`, `defasagem`, `fase_num`.
6. **Opção mais simples primeiro.** Ao propor uma solução, mostre a mais simples. Cite alternativas
   mais sofisticadas em uma linha, só se fizerem diferença real no resultado.
7. **Não faça mais do que foi pedido.** Nada de criar arquivos, tabelas ou análises extras sem
   perguntar.
8. **Modelo preditivo (pergunta 9) é opcional e deve ser simples:** primeiro uma regra de
   priorização em SQL. Modelo, só se pedido, e no máximo regressão logística ou árvore de decisão
   rasa, com a justificativa e as limitações escritas.
9. **Explique antes de codar** quando a tarefa envolver uma decisão (como tratar nulos, como
   unificar colunas, qual fase usar). Registre a decisão (ver seção 6).

---

## 2. Contexto do projeto

- **Desafio:** responder às 11 perguntas de negócio da Passos Mágicos (IAN, IDA, IEG, IAA, IPS,
  IPP, IPV, visão multidimensional, risco, efetividade, insights) usando o Databricks.
- **Diferencial obrigatório:** Genie configurado como analista conversacional, com contexto
  semântico, perguntas sugeridas e **validação de no mínimo 5 perguntas contra SQL de referência**.
- **Entregáveis:** repositório GitHub, camada analítica no Databricks, AI/BI Dashboard, Genie
  configurado, validação do Genie, apresentação gerencial (PPT/PDF), vídeo de até 5 min.
- **Avaliação:** análise de negócio 25%, dashboard e storytelling 20%, Databricks e SQL 20%,
  Genie e validação 20%, **qualidade e reprodutibilidade 15%**.
- **Ambiente:** Databricks Free Edition.

Fontes oficiais (na pasta `referencias/` ou no Projeto do Claude):
`DTAT - Datathon - Fase 5.pdf`, `Dicionário Dados Datathon.pdf`,
`PEDE_ Pontos importantes - 2025.pdf`, `BASE DE DADOS PEDE - DATATHON.xlsx`.

---

## 3. Arquitetura (manter exatamente assim)

```
Excel (4 abas) ──> BRONZE ──> SILVER ──> GOLD ──> Dashboard AI/BI + Genie
                  cópia fiel   padronizado  tabelas prontas
                  de cada aba  e unificado  para análise
```

| Camada | O que tem | Regra |
|---|---|---|
| bronze | pede_2022 … pede_2025 | Cópia fiel da aba, tudo como STRING. Só renomeia colunas para nomes válidos e acrescenta 4 colunas de metadados de ingestão com prefixo _ (D13). Nenhuma regra de negócio. |
| `silver` | `aluno_ano` (1 linha por aluno por ano) | Colunas com o mesmo nome em todos os anos, tipos corretos, fase padronizada. |
| `gold` | Tabelas/visões para o dashboard e o Genie | Só o que for usado. Cada coluna documentada. |

Notebooks, numerados na ordem de execução:

```
notebooks/
  01_ingestao_bronze.py
  02_tratamento_silver.sql
  03_camada_gold.sql
  04_validacoes_qualidade.sql
  analises/q01_ian.sql ... q11_insights.sql
genie/
  instrucoes_genie.md        (texto colado no Genie — versionado aqui)
  perguntas_sugeridas.md
  sql_referencia/p01_*.sql   (uma consulta de referência por pergunta testada)
docs/                        (ver seção 6)
```

Toda célula inicial de notebook deve ter: **Objetivo, Entradas, Saídas, Como rodar**.

A configuração do Genie fica na interface do Databricks. Por isso **todo texto de instrução,
pergunta sugerida e SQL de referência também precisa estar salvo em `genie/`**, senão não é
reprodutível.

---

## 4. Regras de negócio (fonte: notas do PEDE e dicionário)

- **Defasagem:** `D = Fase efetiva − Fase ideal`. Negativo = aluno atrasado
  (ex.: fase 2, ideal 3 → D = −1).
- **IAN:** adequação de nível (fase atual × fase ideal pela idade).
- **IDA:** `(Matemática + Português + Inglês) / 3`. Na Fase 11 (Casa Mágica, 2025):
  média de todas as disciplinas do boletim.
- **IEG:** soma das pontuações das tarefas / número de tarefas.
- **IAA:** soma das respostas de autoavaliação (0 a 10) / número de perguntas.
- **IPS:** soma das notas dos psicólogos / número de avaliadores.
- **IPP:** soma das avaliações pedagógicas / número de avaliações.
- **IPV:** análise longitudinal de progresso acadêmico, engajamento e emocional.
- **INDE:** ponderação de IAN, IDA, IEG, IAA, IPS, IPP e IPV.
  Casa Mágica 2025: `IDA×0,5 + IEG×0,1 + IAA×0,1 + IPS×0,1 + ITP×0,1 + OE×0,1` (sem IAN;
  ITP substitui IPP e OE substitui IPV).
- **Pedra (faixas de INDE):** Quartzo 2,405–5,506; Ágata 5,506–6,868; Ametista 6,868–8,230;
  Topázio 8,230–9,294. As faixas se tocam nos limites: a convenção adotada deve estar em
  `docs/decisoes.md`.
- **Reestruturação de fases em 2025:** a fase de 2024 não equivale à mesma fase de 2025
  (ex.: Fase 1/2024 → Fase 2/2025; Fase 5/2024 → Fases 6 e 7/2025). Qualquer comparação entre
  anos por fase precisa usar uma tabela de equivalência documentada.

### Armadilhas conhecidas da base (conferir sempre)

| Ponto | Detalhe |
|---|---|
| Linhas por aba | 2022: 860 · 2023: 1014 · 2024: 1156 · 2025: 1062 (1 linha por RA em cada aba) |
| Formato da coluna `Fase` | 2022: número (0 a 7) · 2023: texto (`ALFA`, `FASE 1`…) · 2024/2025: fase + turma (`1A`, `10M`…) |
| Nomes diferentes | `Matem`/`Mat`, `Portug`/`Por`, `Inglês`/`Ing`, `Defas`/`Defasagem`, `Idade 22`/`Idade`, `Nome`/`Nome Anonimizado` |
| Colunas duplicadas | `Destaque IPV` (2023) e `Ativo/ Inativo` (2024) aparecem duas vezes |
| IPP | Não existe na aba de 2022 |
| ITP e OE | Citados na metodologia 2025, mas não aparecem como colunas: tratar como limitação |
| Chave do aluno | Use id_aluno (silver) para seguir o aluno entre anos. O RA de 2025 foi renumerado. Vínculo paliativo por impressão digital (D14) |

Se aparecer algo que contradiga esta tabela, **pare e avise** antes de seguir.

---

## 5. Postura analítica

- **Nunca afirme um número sem ter rodado a consulta.** Todo número citado em análise,
  apresentação ou documentação vem acompanhado da consulta (ou do arquivo `.sql`) que o gerou.
- **Associação não é causa.** Use "está associado a", "sugere". A pergunta 10 pede
  explicitamente as limitações para atribuir mudanças ao programa.
- **Na dúvida sobre uma regra, pergunte.** Não invente regra de negócio. O que não puder ser
  resolvido vira uma linha em "Limitações".
- Diferencie **tendência** (consistente em vários anos/grupos) de **oscilação** (um ano isolado).

---

## 6. Documentação (obrigatória a cada etapa)

A documentação acadêmica é construída **durante** o trabalho, não no fim.

```
docs/
  diario/AAAA-MM-DD_autor_tema.md   uma entrada por etapa concluída
  decisoes.md                       registro de decisões (tabela numerada D01, D02…)
  dicionario_gold.md                cada tabela e coluna da camada gold
  qualidade.md                      checagens de qualidade e resultados
  genie_validacao.md                tabela das perguntas testadas no Genie
  relatorio_academico.md            documento final, montado a partir dos acima
```

Ao terminar qualquer tarefa que gere código, resultado ou decisão, **ofereça rodar
`/registrar-etapa`** para criar a entrada do diário.

Estilo de escrita da documentação:
- Frases curtas, voz ativa, terceira pessoa ("O grupo optou por…").
- Explique o **porquê** de cada decisão, não só o quê.
- Sem jargão sem explicação. Se usar um termo técnico, explique na primeira vez.
- Português do Brasil.

---

## 7. Fluxo de trabalho do grupo

- Uma branch por tarefa: `nome/tema` (ex.: `ana/silver-fases`).
- Pull Request pequeno, com checklist:
  - [ ] roda do zero na ordem dos notebooks
  - [ ] célula de cabeçalho preenchida
  - [ ] entrada no `docs/diario/`
  - [ ] decisões novas em `docs/decisoes.md`
- Ninguém faz merge do próprio PR sem outro integrante ler.

---

## 8. Skills do projeto (`.claude/skills/`)

O Claude carrega estas skills automaticamente quando a tarefa combina com a descrição delas.
**Este CLAUDE.md e o `docs/decisoes.md` prevalecem sobre qualquer skill.** Se uma skill sugerir
Python, biblioteca extra, YAML, classe ou arquivo a mais, siga as regras da seção 1.

| Etapa | Skill |
|---|---|
| Qualquer notebook, SQL ou tabela no Databricks (ponto de entrada) | `passos-magicos-databricks` |
| SQL no Databricks, schemas, volumes, `COMMENT` | `databricks-dbsql`, `databricks-unity-catalog` |
| Genie: instruções, perguntas sugeridas, benchmarks | `databricks-genie-agents` |
| Validar Genie × SQL de referência (junto com `/validar-genie`) | `metric-reconciliation` |
| AI/BI Dashboard | `databricks-aibi-dashboards` |
| Métricas governadas (só se o grupo optar) | `databricks-metric-views` |
| Unificar colunas entre anos | `schema-mapper` |
| Explorar a base e checar qualidade (`docs/qualidade.md`) | `explore-data`, `data-quality-audit` |
| Definir indicadores para o Genie (Requisito 1) | `semantic-model-builder` |
| Evolução por ano/fase (perguntas 1, 2, 10) | `cohort-analysis` |
| Perfis e regra de priorização de risco (perguntas 8, 9) | `segmentation-analysis` |
| Associação entre indicadores (perguntas 3 a 8) | `statistical-analysis` |
| Premissas e limitações | `analysis-assumptions-log` |
| Revisão antes de entregar | `validate-data` |
| Insights e apresentação | `insight-synthesis`, `executive-summary-generator` |

Origem e licenças das skills de terceiros: `.claude/licencas/`.
