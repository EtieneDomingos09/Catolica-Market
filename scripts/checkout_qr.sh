#!/bin/bash
#
# checkout_qr.sh - Catolica Market
# Checkout de vendas via leitura de QR Code (webcam + zbarcam)
#
# Protótipo standalone. Assume que produtos.csv já existe no formato:
#   CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO
#
# Para finalizar a compra: escanear um QR especial com o texto "FINALIZAR"
# (basta gerar um QR com: qrencode -o finalizar.png "FINALIZAR")
#
# Uso: ./checkout_qr.sh

set -e

# ---------------------------------------------------------------
# CONFIGURAÇÃO
# ---------------------------------------------------------------
DADOS_DIR="/opt/catolica_market"
PRODUTOS_CSV="$DADOS_DIR/produtos/produtos.csv"
CODIGO_FINALIZAR="FINALIZAR"
DEBOUNCE_SEGUNDOS=3   # tempo mínimo antes de aceitar o MESMO código de novo

CARRINHO_TMP=$(mktemp)
QR_PIPE=$(mktemp -u /tmp/qr_pipe.XXXXXX)
ZBAR_PID=""

ULTIMO_CODIGO=""
ULTIMO_TIMESTAMP=0

# ---------------------------------------------------------------
# LIMPEZA (garante que nada fica pendurado, mesmo com Ctrl+C)
# ---------------------------------------------------------------
limpar() {
    [ -n "$ZBAR_PID" ] && kill "$ZBAR_PID" 2>/dev/null
    rm -f "$CARRINHO_TMP" "$QR_PIPE"
}
trap limpar EXIT INT TERM

# ---------------------------------------------------------------
# VERIFICAÇÃO DE DEPENDÊNCIAS
# ---------------------------------------------------------------
if ! command -v zbarcam &> /dev/null; then
    echo "ERRO: zbarcam não encontrado. Instale com: sudo apt install zbar-tools" >&2
    exit 1
fi

if [ ! -f "$PRODUTOS_CSV" ]; then
    echo "ERRO: $PRODUTOS_CSV não encontrado." >&2
    exit 1
fi

# ---------------------------------------------------------------
# FUNÇÕES
# ---------------------------------------------------------------
mostrar_carrinho() {
    clear
    echo "=== CATÓLICA MARKET - CHECKOUT QR CODE ==="
    echo ""
    if [ ! -s "$CARRINHO_TMP" ]; then
        echo "Carrinho vazio. Aponte um QR Code para a câmara..."
    else
        printf "%-10s %-25s %10s\n" "CODIGO" "PRODUTO" "PRECO"
        echo "-------------------------------------------------"
        awk -F';' '{printf "%-10s %-25s %8.2f Kz\n", $1, $2, $3}' "$CARRINHO_TMP"
        echo "-------------------------------------------------"
        TOTAL=$(awk -F';' '{soma+=$3} END{printf "%.2f", soma}' "$CARRINHO_TMP")
        echo "TOTAL: $TOTAL Kz"
    fi
    echo ""
    echo "Escaneie o próximo produto, ou o QR 'FINALIZAR' para fechar a compra."
    echo "(Ctrl+C para cancelar a operação)"
}

processar_codigo() {
    local CODIGO="$1"
    local AGORA
    AGORA=$(date +%s)

    # Debounce: ignora se for o MESMO código lido há menos de
    # DEBOUNCE_SEGUNDOS (evita duplicar o produto por a câmara
    # continuar a "ver" o QR em frames seguidos).
    if [ "$CODIGO" == "$ULTIMO_CODIGO" ] && [ $(( AGORA - ULTIMO_TIMESTAMP )) -lt "$DEBOUNCE_SEGUNDOS" ]; then
        return 0
    fi
    ULTIMO_CODIGO="$CODIGO"
    ULTIMO_TIMESTAMP="$AGORA"

    if [ "${CODIGO^^}" == "$CODIGO_FINALIZAR" ]; then
        finalizar_compra
        return 1
    fi

    local LINHA
    LINHA=$(grep "^$CODIGO;" "$PRODUTOS_CSV" || true)

    if [ -z "$LINHA" ]; then
        echo ""
        echo "AVISO: código '$CODIGO' não encontrado em produtos.csv"
        sleep 1
        return 0
    fi

    local NOME PRECO
    NOME=$(echo "$LINHA" | cut -d';' -f2)
    PRECO=$(echo "$LINHA" | cut -d';' -f4)

    # TODO (Fase 04 - Stock): antes de adicionar ao carrinho, verificar
    # quantidade disponível em stock.csv e recusar/avisar se insuficiente.

    echo "$CODIGO;$NOME;$PRECO" >> "$CARRINHO_TMP"
    return 0
}

finalizar_compra() {
    clear
    if [ ! -s "$CARRINHO_TMP" ]; then
        echo "Carrinho vazio, nada a finalizar."
        sleep 2
        return
    fi

    echo "=== RESUMO DA COMPRA ==="
    awk -F';' '{printf "%-10s %-25s %8.2f Kz\n", $1, $2, $3}' "$CARRINHO_TMP"
    TOTAL=$(awk -F';' '{soma+=$3} END{printf "%.2f", soma}' "$CARRINHO_TMP")
    echo "-------------------------------------------------"
    echo "TOTAL A PAGAR: $TOTAL Kz"
    echo ""
    read -p "Confirmar pagamento? (s/n): " CONFIRMA

    if [ "$CONFIRMA" == "s" ]; then
        # TODO (Fase 05 - Caixas): usar $CAIXA e $OPERADOR da sessão ativa
        # ao gravar em vendas.csv (formato: DATA;HORA;CAIXA;OPERADOR;ID_CARTAO;TOTAL;DESCONTO)

        # TODO (Fase 04 - Stock): para cada linha do carrinho, decrementar
        # a quantidade correspondente em stock.csv

        # TODO (Fase 06 - Cartão Cliente): perguntar/ler ID_CARTAO e aplicar
        # desconto antes de calcular o TOTAL final, se aplicável

        # TODO (Fase 11 - Auditoria): log_acao "VENDA_QR" "Total: $TOTAL Kz"

        echo "Venda registada com sucesso!"
    else
        echo "Venda cancelada."
    fi
    sleep 2
}

# ---------------------------------------------------------------
# EXECUÇÃO PRINCIPAL
# ---------------------------------------------------------------
mkfifo "$QR_PIPE"

# zbarcam escreve os códigos lidos no pipe, em segundo plano.
# --prescale melhora performance; -Sdisable + -Sqrcode.enable garante
# que só QR Codes são processados (ignora outros formatos de barcode).
zbarcam --raw --prescale=640x480 -Sdisable -Sqrcode.enable > "$QR_PIPE" 2>/dev/null &
ZBAR_PID=$!

mostrar_carrinho

while read -r CODIGO_LIDO < "$QR_PIPE"; do
    processar_codigo "$CODIGO_LIDO" || break
    mostrar_carrinho
done

exit 0
