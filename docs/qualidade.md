# Checagens de qualidade

| Checagem | Esperado | Obtido | Consulta | Status |
|---|---|---|---|---|
| Linhas bronze 2022 | 860 | | notebooks/04_validacoes_qualidade.sql | |
| Linhas bronze 2023 | 1014 | | | |
| Linhas bronze 2024 | 1156 | | | |
| Linhas bronze 2025 | 1062 | | | |
| RA duplicado no mesmo ano (silver) | 0 | | | |
| Indicadores fora de 0–10 | 0 | 148 linhas (detalhe abaixo) | notebooks/02_silver/02_tratamento_silver.sql (conferência 5) | Divergente, mantido por D06. Obtido em teste local, confirmar no Databricks |
| Nulos por indicador e ano | documentar | | | |

## Detalhe: indicadores fora de 0–10 (conferência 5 da silver)

Consulta: `notebooks/02_silver/02_tratamento_silver.sql`, conferência 5 (célula 13).
Execução: teste local (Spark) com o Excel de `data/raw/`, em 2026-12-11. Confirmar ao rodar no Databricks.

| Ano | Indicador | n com valor | n fora de 0–10 | Mínimo | Máximo |
|---|---|---|---|---|---|
| 2024 | IAA | 1054 | 122 | 0,0 | 10,002 |
| 2023 | IPV | 938 | 26 | 3,32 | 10,01 |

Nenhum outro indicador (INDE, IAN, IDA, IEG, IPS, IPP) ficou fora de 0–10 em nenhum ano.

Tratamento: os valores foram mantidos como vieram da base, sem arredondar nem limitar a 10 (decisão D06),
porque o projeto usa os indicadores oficiais. O excesso é pequeno (até 0,01) e sugere arredondamento na
origem.
