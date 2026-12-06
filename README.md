# Datathon Passos Mágicos — Fase 5 (PósTech FIAP)

## Estrutura do repositório

```
datathon_passos_magicos/
├── data/
│   ├── raw/                  fonte original (BASE DE DADOS PEDE - DATATHON.xlsx)
│   └── exports/              snapshots CSV da gold usados como evidência
├── notebooks/
│   ├── 00_setup/             catálogo, schemas e parâmetros
│   ├── 01_bronze/            ingestão xlsx -> Delta (uma tabela por aba)
│   ├── 02_silver/            limpeza e padronização entre anos
│   ├── 03_gold/              modelo analítico e métricas
│   └── 04_analises/          análises das perguntas do desafio
├── sql/                      consultas SQL (DDL, qualidade, referência do Genie)
├── genie/                    configuração e validação do Genie
├── dashboards/               AI/BI Dashboard exportado
├── docs/                     documentação do projeto
├── entregaveis/
│   └── apresentacao/         apresentação final
├── .gitignore
├── requirements.txt
└── README.md
```
