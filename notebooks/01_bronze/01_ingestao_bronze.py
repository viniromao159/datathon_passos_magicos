# Databricks notebook source
# /// script
# [tool.databricks.environment]
# environment_version = "6"
<<<<<<< Updated upstream
=======
# dependencies = [
#   "openpyxl",
# ]
>>>>>>> Stashed changes
# ///
# MAGIC %md
# MAGIC # 01 — Ingestão bronze
# MAGIC
# MAGIC **Objetivo:** copiar as 4 abas do Excel do PEDE para 4 tabelas Delta na camada bronze,
# MAGIC sem nenhuma regra de negócio. A bronze é a cópia fiel da fonte: tudo o que for limpeza,
# MAGIC tipagem ou padronização entre anos fica para a silver (`02_silver`).
# MAGIC
# MAGIC **Entradas:**
# MAGIC - Arquivo `BASE DE DADOS PEDE - DATATHON.xlsx`, abas `PEDE2022`, `PEDE2023`, `PEDE2024`, `PEDE2025`,
# MAGIC   enviado para o volume `/Volumes/workspace/bronze/arquivos/`.
# MAGIC
# MAGIC **Saídas:**
# MAGIC - `workspace.bronze.pede_2022`
# MAGIC - `workspace.bronze.pede_2023`
# MAGIC - `workspace.bronze.pede_2024`
# MAGIC - `workspace.bronze.pede_2025`
# MAGIC
# MAGIC **Como rodar:**
# MAGIC 1. Rode a célula 1 (cria o schema `bronze` e o volume `arquivos`, se ainda não existirem).
# MAGIC 2. No menu **Catalog**, abra `workspace > bronze > arquivos` e faça upload do arquivo Excel
# MAGIC    (o mesmo de `data/raw/` no repositório), sem mudar o nome.
# MAGIC 3. Rode o notebook inteiro (**Run all**). Pode rodar de novo quantas vezes quiser:
# MAGIC    cada execução recarrega as tabelas do zero, sem duplicar linhas.
# MAGIC 4. Confira: a célula 7 não pode dar erro (linhas lidas = linhas gravadas em cada tabela)
# MAGIC    e a última célula (SQL) deve mostrar `OK` em todas as linhas.
# MAGIC
# MAGIC ---
# MAGIC
# MAGIC ### Por que este notebook usa Python (pandas + PySpark) e não SQL
# MAGIC
# MAGIC - O Spark SQL lê arquivos de texto e formatos de dados (CSV, JSON, Parquet, Delta), mas **não
# MAGIC   tem leitor padrão para `.xlsx`**. Um `.xlsx` é um pacote compactado de arquivos XML, com
# MAGIC   várias abas dentro; o SQL não sabe abrir isso nem escolher uma aba.
# MAGIC - O **pandas** (`pd.read_excel`, que usa a biblioteca `openpyxl` por baixo) sabe abrir o
# MAGIC   Excel e ler cada aba pelo nome.
# MAGIC - O **PySpark** entra só para converter a tabela do pandas em DataFrame do Spark e gravar
# MAGIC   como tabela Delta no catálogo, onde o SQL, o Dashboard e o Genie conseguem consultar.
# MAGIC - A partir da silver, todo o trabalho volta a ser em SQL.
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
# MAGIC    decisão da silver.
# MAGIC 3. **Tudo gravado como texto (`STRING`).** As colunas misturam tipos (ex.: `Fase` de 2023 tem
# MAGIC    `ALFA` e `FASE 1`) e várias colunas estão totalmente vazias em algumas abas, o que impede o
# MAGIC    Spark de descobrir o tipo sozinho. Gravar como texto mantém o valor como foi lido; a
# MAGIC    conversão para número e data é feita na silver.
# MAGIC 4. **Colunas de metadados da ingestão (prefixo `_`).** Cada tabela ganha 4 colunas extras no
# MAGIC    final, com prefixo `_` para sinalizar que não vêm do Excel: `_arquivo_fonte` (caminho do
# MAGIC    arquivo), `_aba_fonte` (nome da aba), `_data_ingestao` (data/hora UTC da carga) e
# MAGIC    `_linha_excel` (número da linha na aba; o cabeçalho é a linha 1). São linhagem e
# MAGIC    auditoria, não dado da fonte: a silver as ignora, e elas preservam a ordem original
# MAGIC    das linhas, que o Delta não garante na leitura.

# COMMAND ----------

# MAGIC %sql
# MAGIC -- Célula 1: cria o schema da bronze e o volume onde fica o arquivo Excel.
# MAGIC -- "IF NOT EXISTS" faz a célula não dar erro se já tiver sido rodada antes.
# MAGIC CREATE SCHEMA IF NOT EXISTS workspace.bronze;
# MAGIC CREATE VOLUME IF NOT EXISTS workspace.bronze.arquivos;

# COMMAND ----------

<<<<<<< Updated upstream
# Célula 2: instala a biblioteca openpyxl, que o pandas usa por baixo para ler
# arquivos .xlsx (o Spark não tem leitor nativo para Excel). Rode esta célula antes
# das demais; o dbutils.library.restartPython() reinicia o interpretador para que a
# biblioteca fique disponível de imediato (as células seguintes reimportam tudo,
# então nenhuma variável é perdida).
%pip install openpyxl

dbutils.library.restartPython()

# COMMAND ----------

# Célula 3: importa as bibliotecas usadas.
=======
# MAGIC %pip install openpyxl

# COMMAND ----------

# Célula 2: importa as bibliotecas usadas.
>>>>>>> Stashed changes
# pandas e openpyxl leem o Excel; re e unicodedata ajudam a gerar nomes de coluna válidos;
# datetime registra o momento da ingestão (coluna _data_ingestao);
# os tipos do PySpark definem o esquema (todas as colunas como texto).
# Se aparecer "No module named 'openpyxl'", crie uma célula acima desta com
#   %pip install openpyxl
# rode-a e depois rode esta de novo (openpyxl já está no requirements.txt do repositório).
import re
import unicodedata
from datetime import datetime, timezone

import openpyxl  # só para confirmar que está instalado; o pandas usa por baixo
import pandas as pd
from pyspark.sql.types import StructType, StructField, StringType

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
# - Todas as colunas são STRING, e o nome original vai como comentário da coluna.
# - No final de cada tabela entram 4 colunas de metadados da ingestão, com prefixo "_"
#   (ver ajuste técnico 4): arquivo de origem, aba, data/hora da carga e linha original
#   na aba. Servem para linhagem e auditoria; a silver as ignora.
# - mode("overwrite") recarrega a tabela inteira a cada execução, para que rodar de novo
#   não duplique linhas. É a mesma cópia fiel do Excel, não uma limpeza.
DATA_INGESTAO = datetime.now(timezone.utc)  # mesmo carimbo para as 4 tabelas desta execução

for aba, tabela in ABAS.items():
    df = dados[aba]
    df = df.astype(object).where(df.notna(), None)
    df.columns = [novo for _, novo in nomes[aba]]

    # Metadados da ingestão: iguais em todas as linhas da carga, exceto a linha do Excel.
    # A linha 1 da aba é o cabeçalho, por isso os dados começam na linha 2.
    df["_arquivo_fonte"] = CAMINHO_EXCEL
    df["_aba_fonte"] = aba
    df["_data_ingestao"] = DATA_INGESTAO.isoformat()
    df["_linha_excel"] = [str(i + 2) for i in range(len(df))]

    esquema = StructType([
        StructField(novo, StringType(), True, {"comment": f"Nome lido do Excel: {original}"})
        for original, novo in nomes[aba]
    ] + [
        StructField("_arquivo_fonte", StringType(), False, {"comment": "Metadado da ingestão: caminho do arquivo Excel de origem"}),
        StructField("_aba_fonte", StringType(), False, {"comment": "Metadado da ingestão: nome da aba do Excel de origem"}),
        StructField("_data_ingestao", StringType(), False, {"comment": "Metadado da ingestão: data e hora (UTC) da execução da carga"}),
        StructField("_linha_excel", StringType(), False, {"comment": "Metadado da ingestão: linha da aba no Excel (o cabeçalho é a linha 1)"}),
    ])

    (spark.createDataFrame(df, schema=esquema)
        .write
        .mode("overwrite")
        .saveAsTable(tabela))

    print(f"{aba} gravada em {tabela}")

# COMMAND ----------

# DBTITLE 1,Validação leitura → gravação
# Célula 8: fecha o ciclo leitura -> gravação.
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
# MAGIC -- Célula 9: confere a contagem de linhas de cada tabela com o esperado
# MAGIC -- (1 linha por RA em cada aba: 860 / 1014 / 1156 / 1062).
# MAGIC SELECT 'pede_2022' AS tabela, COUNT(*) AS linhas, 860  AS esperado,
# MAGIC        IF(COUNT(*) = 860,  'OK', 'DIVERGENTE') AS status
# MAGIC FROM workspace.bronze.pede_2022
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2023', COUNT(*), 1014, IF(COUNT(*) = 1014, 'OK', 'DIVERGENTE')
# MAGIC FROM workspace.bronze.pede_2023
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2024', COUNT(*), 1156, IF(COUNT(*) = 1156, 'OK', 'DIVERGENTE')
# MAGIC FROM workspace.bronze.pede_2024
# MAGIC UNION ALL
# MAGIC SELECT 'pede_2025', COUNT(*), 1062, IF(COUNT(*) = 1062, 'OK', 'DIVERGENTE')
# MAGIC FROM workspace.bronze.pede_2025;