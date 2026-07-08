#!/bin/bash
# ============================================================
# fase01_setup.sh — Católica Market
# Fase 01: Estrutura de Diretórios & Ficheiros CSV
#
# Responsável: Etiene
#
# executar como root ou com sudo
#
# IMPORTANTE: os cabeçalhos aqui têm de bater certo com o que
# cada módulo (fase04, fase05, fase06...) realmente lê/escreve.
# Foi corrigido porque clientes.csv e vendas.csv estavam com
# estruturas diferentes das usadas pelo fase05_caixas.sh.
# ============================================================

BASE="/opt/catolica_market"

# Criar todas as pastas do sistema (incluindo qrcodes/ para a Fase 03)
mkdir -p "$BASE"/{produtos/qrcodes,stock,clientes,vendas,caixas,logs,backups,rede,usuarios,faturas}

# ── produtos.csv ──────────────────────────────────────────────
echo "CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO" \
  > "$BASE/produtos/produtos.csv"

# ── clientes.csv ──────────────────────────────────────────────
# CORRIGIDO: alinhado com o formato real usado por
# fase05_caixas.sh / fase06_cartao.sh (6 campos, não 4)
echo "ID_CARTAO;NUM_CARTAO;NOME_CLIENTE;SALDO_KZ;DATA_REGISTO;FILIAL_ORIGEM" \
  > "$BASE/clientes/clientes.csv"

# ── movimentos_cartao.csv ─────────────────────────────────────
# Antes só nascia na 1ª execução do fase06_cartao.sh; agora já
# vem pronto junto com o resto da estrutura.
echo "ID_MOV;DATA;HORA;ID_CARTAO;TIPO;VALOR;SALDO_ANTERIOR;SALDO_NOVO;ID_VENDA;FILIAL;OPERADOR" \
  > "$BASE/clientes/movimentos_cartao.csv"

# ── vendas.csv ────────────────────────────────────────────────
# CORRIGIDO: alinhado com o formato realmente gravado por
# _registar_venda (fase05) — 13 campos, 1 linha por produto
echo "ID_VENDA;ID_CAIXA;OPERADOR;DATA;HORA;COD_PRODUTO;NOME_PRODUTO;QUANTIDADE;PRECO_UNIT;DESCONTO;TOTAL;ID_CLIENTE;NOME_CLIENTE" \
  > "$BASE/vendas/vendas.csv"

# ── caixas.csv ────────────────────────────────────────────────
# Antes só era criado pelo fase05_caixas.sh na 1ª execução;
# agora já nasce pronto junto com o resto da estrutura.
echo "ID_CAIXA;OPERADOR;DATA_ABERTURA;HORA_ABERTURA;DATA_FECHO;HORA_FECHO;TOTAL_VENDAS;ESTADO" \
  > "$BASE/caixas/caixas.csv"

# ── stock.csv ─────────────────────────────────────────────────
# CORRIGIDO: nome da coluna alinhado com fase04_stock.sh (CODIGO,
# não CODIGO_PRODUTO — o resto do sistema todo usa "CODIGO")
echo "CODIGO;QUANTIDADE;LOCALIZACAO" \
  > "$BASE/stock/stock.csv"

  # ── Dependências do projecto ────────────────────────────────────────────────
  sudo apt install zbar-tools qrencode
  sudo apt install wkhtmltopdf -y

    # ──────────────────────────────────────────────────────────────────────────


echo "Estrutura criada com sucesso!"
ls "$BASE"/
