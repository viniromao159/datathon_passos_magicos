# Databricks notebook source
# /// script
# [tool.databricks.environment]
# environment_version = "6"
# dependencies = [
#   "openpyxl==3.1.5",
# ]
# ///
# MAGIC %md
# MAGIC # 01 — Ingestão bronze
# MAGIC
# MAGIC **Objetivo:** copiar as 4 abas do Excel do PEDE para 4 tabelas Delta na camada bronze,
# MAGIC sem nenhuma regra de negócio. A bronze é a cópia fiel da fonte: tudo o que for limpeza,
# MAGIC tipagem ou padronização entre anos fica para a silver (`02_silver`). Formato da bronze: decisão D13.
# MAGIC
# MAGIC **Entradas:**
# MAGIC - Arquivo `BASE DE DADOS PEDE - DATATHON.xlsx`, abas `PEDE2022`, `PEDE2023`, `PEDE2024`, `PEDE2025`,
# MAGIC   enviado para o volume `/Volumes/workspace/bronze/arquivos/`.
# MAGIC - Biblioteca `openpyxl==3.1.5`, instalada pela célula 2 (`%pip`). Versão fixa para que todos
# MAGIC   do grupo rodem com a mesma versão.
# MAGIC
# MAGIC **Saídas:**
# MAGIC - `workspace.bronze.pede_2022`, `pede_2023`, `pede_2024`, `pede_2025`, cada uma com comentário de
# MAGIC   tabela (origem e decisão) e comentário em cada coluna (nome original no Excel).
# MAGIC
# MAGIC **Como rodar:**
# MAGIC 1. Rode a célula 1 (cria o schema `bronze` e o volume `arquivos`, se ainda não existirem).
# MAGIC 2. No menu **Catalog**, abra `workspace > bronze > arquivos` e faça upload do arquivo Excel
# MAGIC    (o mesmo de `data/raw/` no repositório), sem mudar o nome.
# MAGIC 3. Rode o notebook inteiro (**Run all**). Pode rodar de novo quantas vezes quiser:
# MAGIC    cada execução recarrega as tabelas do zero, sem duplicar linhas.
# MAGIC 4. Confira: a célula 9 não pode dar erro (linhas lidas = linhas gravadas em cada tabela)
# MAGIC    e a célula 10 (SQL) deve mostrar `OK` em todas as linhas.
# MAGIC
# MAGIC ---
# MAGIC
# MAGIC ### Por que este notebook usa Python (pandas + PySpark) e não SQL
# MAGIC
# MAGIC - O Spark SQL lê arquivos com `read_files`, mas só nos formatos CSV, JSON, Parquet, Avro, ORC,
# MAGIC   texto, binário e XML. **Não existe leitor de `.xlsx`**: um `.xlsx` é um pacote compactado de
# MAGIC   arquivos XML, com várias abas dentro, e o SQL não sabe abrir isso nem escolher uma aba.
# MAGIC - O **pandas** (`pd.read_excel`, que usa o `openpyxl` por baixo) sabe abrir o Excel e ler cada
# MAGIC   aba pelo nome.
# MAGIC - O **PySpark** entra só para converter a tabela do pandas em DataFrame do Spark e gravar
# MAGIC   como tabela Delta no catálogo, onde o SQL, o Dashboard e o Genie conseguem consultar.
# MAGIC - Tudo o que dá para fazer em SQL neste notebook está em SQL (células 1, 8 e 10).
# MAGIC   A partir da silver, todo o trabalho é em SQL.
# MAGIC
# MAGIC ### Quatro ajustes técnicos (não são regra de negócio)
# MAGIC
# MAGIC 1. **Nomes de coluna válidos.** O Delta não aceita espaço e alguns símbolos nos nomes
# MAGIC    (ex.: `INDE 22`, `Ativo/ Inativo`), e não aceita duas colunas com o mesmo nome. Por isso
# MAGIC    cada nome vira `snake_case` sem acento (`Nº Av` → `no_av`, `Inglês` → `ingles`).
# MAGIC    O nome original fica guardado como **comentário da coluna** (veja com `DESCRIBE TABLE`).
# MAGIC 2. **Colunas duplicadas mantidas.** O pandas, ao ler duas colunas com o mesmo nome, acrescenta
# MAGIC    `.1` na segunda. Assim `Destaque IPV` (2023) vira `destaque_ipv` e `destaque_ipv_1`, e
# MAGIC    `Ativo/ Inativo` (2024) vira `ativo_inativo` e `ativo_inativo_1`. Qual delas usar é
# MAGIC    decisão da silver (D04).
# MAGIC 3. **Dados do Excel gravados como texto (`STRING`).** As colunas misturam tipos (ex.: `Fase` de
# MAGIC    2023 tem `ALFA` e `FASE 1`) e várias colunas estão totalmente vazias em algumas abas, o que
# MAGIC    impede o Spark de descobrir o tipo sozinho. Gravar como texto mantém o valor como foi lido;
# MAGIC    a conversão para número e data é feita na silver.
# MAGIC 4. **Colunas de metadados da ingestão (prefixo `_`, decisão D13).** Cada tabela ganha 4 colunas
# MAGIC    extras no final, com prefixo `_` para sinalizar que não vêm do Excel:
# MAGIC    - `_arquivo_fonte` (`STRING`): caminho do arquivo;
# MAGIC    - `_aba_fonte` (`STRING`): nome da aba;
# MAGIC    - `_data_ingestao` (`TIMESTAMP`, UTC): data e hora da carga, igual nas 4 tabelas da execução;
# MAGIC    - `_linha_excel` (`INT`): número da linha na aba (o cabeçalho é a linha 1).
# MAGIC
# MAGIC    Os metadados têm tipo próprio porque não vêm do Excel: a regra "tudo `STRING`" vale só
# MAGIC    para o dado da fonte. São linhagem e auditoria: a silver as ignora, e `_linha_excel`
# MAGIC    preserva a ordem original das linhas, que o Delta não garante na leitura. Como a carga é
# MAGIC    `overwrite`, `_data_ingestao` mostra a última carga; o histórico de todas as cargas fica
# MAGIC    em `DESCRIBE HISTORY workspace.bronze.pede_2022` (e demais tabelas).

# COMMAND ----------

# MAGIC %sql
# MAGIC -- Célula 1: cria o schema da bronze e o volume onde fica o arquivo Excel.
# MAGIC -- "IF NOT EXISTS" faz a célula não dar erro se já tiver sido rodada antes.
# MAGIC CREATE SCHEMA IF NOT EXISTS workspace.bronze;
# MAGIC CREATE VOLUME IF NOT EXISTS workspace.bronze.arquivos;

# COMMAND ----------

# MAGIC %pip install openpyxl==3.1.5

# COMMAND ----------

# Célula 3: importa as bibliotecas usadas.
# A célula 2 (%pip, logo acima) instala o openpyxl, que o pandas usa por baixo para ler .xlsx.
# Ela precisa ficar sozinha na célula, por isso não tem comentário: o %pip tem que ser a
# primeira linha. O import do openpyxl aqui serve para falhar cedo, com mensagem clara,
# se a instalação não tiver funcionado.
# pandas lê o Excel; re e unicodedata geram nomes de coluna válidos;
# datetime registra o momento da ingestão (coluna _data_ingestao);
# os tipos do PySpark definem o esquema (colunas do Excel como texto, metadados com tipo próprio).
import re
import unicodedata
from datetime import datetime, timezone

import openpyxl  # noqa: F401 (confirma a instalação; o pandas usa por baixo)
import pandas as pd
from pyspark.sql.types import StructType, StructField, StringType, TimestampType, IntegerType

# COMMAND ----------

# Célula 4: caminho do arquivo e de-para "aba do Excel -> tabela da bronze".
CAMINHO_EXCEL = "/Volumes/workspace/bronze/arquivos/BASE DE DADOS PEDE - DATATHON.xlsx"

ABAS = {
    "PEDE2022": "workspace.bronze.pede_2022",
    "PEDE2023": "workspace.bronze.pede_2023",
    "PEDE2024": "workspace.bronze.pede_2024",
    "PEDE2025": "workspace.bronze.pede_2025",
}

# Confere se as 4 abas esperadas existem no arquivo antes de seguir.
abas_no_arquivo = pd.ExcelFile(CAMINHO_EXCEL).sheet_names
print("Abas encontradas no arquivo:", abas_no_arquivo)

faltando = [aba for aba in ABAS if aba not in abas_no_arquivo]
assert not faltando, f"Abas não encontradas no Excel: {faltando}"

# COMMAND ----------

# Célula 5: lê cada aba com o pandas, sem transformar nenhum valor.
# dtype=str: lê cada célula como texto, do jeito que está no Excel (ver ajuste técnico 3).
dados = {}
for aba in ABAS:
    dados[aba] = pd.read_excel(CAMINHO_EXCEL, sheet_name=aba, dtype=str)
    print(f"{aba}: {dados[aba].shape[0]} linhas, {dados[aba].shape[1]} colunas")

# COMMAND ----------

# Célula 6: gera o nome válido de cada coluna (ver ajuste técnico 1).
# Regra: tira acentos, troca tudo que não for letra ou número por "_", e põe em minúsculas.
# Exemplos: "INDE 22" -> "inde_22" | "Nº Av" -> "no_av" | "Destaque IPV.1" -> "destaque_ipv_1"
def nome_valido(nome_original):
    sem_acento = unicodedata.normalize("NFKD", nome_original).encode("ascii", "ignore").decode("ascii")
    return re.sub(r"[^0-9a-zA-Z]+", "_", sem_acento).strip("_").lower()

nomes = {}  # guarda, por aba, a lista de pares (nome original, nome novo)
for aba, df in dados.items():
    pares = [(original, nome_valido(original)) for original in df.columns]
    novos = [novo for _, novo in pares]

    # Garante que a renomeação não juntou duas colunas diferentes no mesmo nome.
    assert len(novos) == len(set(novos)), f"{aba}: dois nomes viraram o mesmo nome novo"

    nomes[aba] = pares
    print(f"\n{aba}:")
    for original, novo in pares:
        print(f"  {original!r:28} -> {novo}")

# COMMAND ----------

# Célula 7: grava cada aba como tabela Delta na bronze.
# - Células vazias do Excel viram NULL (o pandas as lê como NaN, que trocamos por None).
# - As colunas do Excel são STRING, e o nome original vai como comentário da coluna.
# - No final de cada tabela entram 4 colunas de metadados da ingestão, com prefixo "_"
#   (ver ajuste técnico 4): arquivo de origem, aba, data/hora da carga e linha original
#   na aba. Servem para linhagem e auditoria; a silver as ignora.
#   _data_ingestao é TIMESTAMP (UTC) e _linha_excel é INT, para poder filtrar e ordenar.
# - mode("overwrite") recarrega a tabela inteira a cada execução, para que rodar de novo
#   não duplique linhas. É a mesma cópia fiel do Excel, não uma limpeza.
# - overwriteSchema="true" deixa o Delta aceitar mudança de colunas ou de tipos entre uma
#   carga e outra (ex.: _data_ingestao passou de texto para TIMESTAMP). Sem essa opção,
#   o overwrite falha com erro de "schema mismatch" se a tabela já existir com outro esquema.
DATA_INGESTAO = datetime.now(timezone.utc)  # mesmo carimbo para as 4 tabelas desta execução

for aba, tabela in ABAS.items():
    df = dados[aba]
    df = df.astype(object).where(df.notna(), None)
    df.columns = [novo for _, novo in nomes[aba]]

    # Metadados da ingestão: iguais em todas as linhas da carga, exceto a linha do Excel.
    # A linha 1 da aba é o cabeçalho, por isso os dados começam na linha 2.
    df["_arquivo_fonte"] = CAMINHO_EXCEL
    df["_aba_fonte"] = aba
    df["_data_ingestao"] = DATA_INGESTAO
    df["_linha_excel"] = [i + 2 for i in range(len(df))]

    esquema = StructType([
        StructField(novo, StringType(), True, {"comment": f"Nome lido do Excel: {original}"})
        for original, novo in nomes[aba]
    ] + [
        StructField("_arquivo_fonte", StringType(), False, {"comment": "Metadado da ingestão: caminho do arquivo Excel de origem"}),
        StructField("_aba_fonte", StringType(), False, {"comment": "Metadado da ingestão: nome da aba do Excel de origem"}),
        StructField("_data_ingestao", TimestampType(), False, {"comment": "Metadado da ingestão: data e hora (UTC) da execução da carga"}),
        StructField("_linha_excel", IntegerType(), False, {"comment": "Metadado da ingestão: linha da aba no Excel (o cabeçalho é a linha 1)"}),
    ])

    (spark.createDataFrame(df, schema=esquema)
        .write
        .mode("overwrite")
        .option("overwriteSchema", "true")
        .saveAsTable(tabela))

    print(f"{aba} gravada em {tabela}")

# COMMAND ----------

# MAGIC %sql
# MAGIC -- Célula 8: comentário de cada tabela (rastreabilidade no catálogo).
# MAGIC -- O Genie e quem abre o Catalog leem este texto: diz de onde a tabela veio e qual decisão a define.
# MAGIC COMMENT ON TABLE workspace.bronze.pede_2022 IS 'Bronze: cópia fiel da aba PEDE2022 do arquivo BASE DE DADOS PEDE - DATATHON.xlsx. Colunas do Excel como STRING (nome original no comentário da coluna) + 4 colunas _ de metadados. Decisão D13. Gerada por notebooks/01_bronze/01_ingestao_bronze.py.';
# MAGIC COMMENT ON TABLE workspace.bronze.pede_2023 IS 'Bronze: cópia fiel da aba PEDE2023 do arquivo BASE DE DADOS PEDE - DATATHON.xlsx. Colunas do Excel como STRING (nome original no comentário da coluna) + 4 colunas _ de metadados. Decisão D13. Gerada por notebooks/01_bronze/01_ingestao_bronze.py.';
# MAGIC COMMENT ON TABLE workspace.bronze.pede_2024 IS 'Bronze: cópia fiel da aba PEDE2024 do arquivo BASE DE DADOS PEDE - DATATHON.xlsx. Colunas do Excel como STRING (nome original no comentário da coluna) + 4 colunas _ de metadados. Decisão D13. Gerada por notebooks/01_bronze/01_ingestao_bronze.py.';
# MAGIC COMMENT ON TABLE workspace.bronze.pede_2025 IS 'Bronze: cópia fiel da aba PEDE2025 do arquivo BASE DE DADOS PEDE - DATATHON.xlsx. Colunas do Excel como STRING (nome original no comentário da coluna) + 4 colunas _ de metadados. Decisão D13. Gerada por notebooks/01_bronze/01_ingestao_bronze.py.';

# COMMAND ----------

# DBTITLE 1,Validação leitura → gravação
# Célula 9: fecha o ciclo leitura -> gravação.
# Confere que cada tabela da bronze tem exatamente as linhas que o pandas leu da aba
# (pega truncamento ou perda silenciosa na gravação). A célula SQL seguinte valida
# contra os totais conhecidos da fonte (860/1014/1156/1062).
for aba, tabela in ABAS.items():
    lidas = len(dados[aba])
    gravadas = spark.table(tabela).count()
    status = "OK" if lidas == gravadas else "DIVERGENTE"
    print(f"{aba}: lidas {lidas} / gravadas {gravadas} -> {status}")
    assert lidas == gravadas, f"{aba}: o pandas leu {lidas} linhas, mas {tabela} tem {gravadas}"

# COMMAND ----------

# MAGIC %sql
# MAGIC -- Célula 10: confere linhas e carimbo de ingestão de cada tabela.
# MAGIC -- Esperado: 860 / 1014 / 1156 / 1062 linhas (1 por RA em cada aba), status OK,
# MAGIC -- 1 único _data_ingestao por tabela e o mesmo valor nas 4 tabelas.
# MAGIC SELECT 'pede_2022' AS tabela, COUNT(*) AS linhas, 860 AS esperado,
# MAGIC        IF(COUNT(*) = 860, 'OK', 'DIVERGENTE') AS status, MAX(_data_ingestao) AS data_ingestao
# MAGIC FROM workspace.bronze.pede_2022
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2023', COUNT(*), 1014, IF(COUNT(*) = 1014, 'OK', 'DIVERGENTE'), MAX(_data_ingestao)
# MAGIC FROM workspace.bronze.pede_2023
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2024', COUNT(*), 1156, IF(COUNT(*) = 1156, 'OK', 'DIVERGENTE'), MAX(_data_ingestao)
# MAGIC FROM workspace.bronze.pede_2024
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2025', COUNT(*), 1062, IF(COUNT(*) = 1062, 'OK', 'DIVERGENTE'), MAX(_data_ingestao)
# MAGIC FROM workspace.bronze.pede_2025;