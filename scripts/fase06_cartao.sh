#!/bin/bash
# ============================================================
# fase06_cartao.sh - Catolica Market
# Fase 06: Cartao de Cliente & Saldo Centralizado
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expoe:
#   - menu_cartao()
#   - cartao_preparar_venda()
#   - cartao_finalizar_venda()
#
# A sincronizacao real entre filiais fica preparada, mas so
# deve ser activada depois da Fase 10 (rede + SSH sem senha).
# ============================================================

CARTAO_DIR="$BASE/clientes"
CLIENTES_FILE="$CARTAO_DIR/clientes.csv"
MOVIMENTOS_CARTAO_FILE="$CARTAO_DIR/movimentos_cartao.csv"
CARTAO_HEADER="ID_CARTAO;NOME_CLIENTE;SALDO_KZ;DATA_REGISTO;FILIAL_ORIGEM"
CARTAO_MOV_HEADER="ID_MOV;DATA;HORA;ID_CARTAO;TIPO;VALOR;SALDO_ANTERIOR;SALDO_NOVO;ID_VENDA;FILIAL;OPERADOR"
CARTAO_FILIAL_LOCAL="${CM_FILIAL:-Huambo}"

CARTAO_VENDA_ID=""
CARTAO_VENDA_NOME=""
CARTAO_VENDA_SUBTOTAL=""
CARTAO_VENDA_DESCONTO=""
CARTAO_VENDA_TOTAL=""
CARTAO_VENDA_SALDO_ANTERIOR=""
CARTAO_VENDA_SALDO_NOVO=""

_setup_cartao() {
    mkdir -p "$CARTAO_DIR"

    if [ ! -f "$CLIENTES_FILE" ]; then
        echo "$CARTAO_HEADER" > "$CLIENTES_FILE"
    else
        local header
        header=$(head -n 1 "$CLIENTES_FILE" 2>/dev/null)
        [ "$header" != "$CARTAO_HEADER" ] && _migrar_clientes_csv
    fi

    if ! grep -q "^C001;" "$CLIENTES_FILE" 2>/dev/null; then
        echo "C001;Maria da Assuncao;10000;2024-01-10;Luanda" >> "$CLIENTES_FILE"
    fi

    if [ ! -f "$MOVIMENTOS_CARTAO_FILE" ]; then
        echo "$CARTAO_MOV_HEADER" > "$MOVIMENTOS_CARTAO_FILE"
    fi
}

_migrar_clientes_csv() {
    local backup tmp hoje
    hoje=$(date '+%Y-%m-%d')
    backup="${CLIENTES_FILE}.bak.$(date '+%Y%m%d%H%M%S')"
    tmp=$(mktemp)

    cp "$CLIENTES_FILE" "$backup"
    echo "$CARTAO_HEADER" > "$tmp"

    tail -n +2 "$backup" 2>/dev/null | while IFS=';' read -r id nome saldo data filial resto; do
        [ -z "$id" ] && continue
        if [ -n "$resto" ]; then
            echo "$id;$nome;$saldo;$data;$filial"
        else
            echo "$id;$nome;${saldo:-0};$hoje;${data:-Desconhecida}"
        fi
    done >> "$tmp"

    mv "$tmp" "$CLIENTES_FILE"
    log_acao "MIGRAR_CLIENTES" "CSV de clientes migrado para o formato da Fase 6; backup:$backup"
}

_setup_cartao

_cartao_numero_valido() {
    [[ "$1" =~ ^[0-9]+([.][0-9]{1,2})?$ ]]
}

_cartao_formatar_valor() {
    awk -v n="$1" 'BEGIN { printf "%.2f", n + 0 }'
}

_cartao_maior_ou_igual() {
    awk -v a="$1" -v b="$2" 'BEGIN { exit !(a >= b) }'
}

_cartao_subtrair() {
    awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a - b }'
}

_cartao_somar() {
    awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a + b }'
}

_cartao_calcular_total() {
    awk -v subtotal="$1" -v desconto="$2" \
        'BEGIN { printf "%.2f", subtotal * (1 - desconto / 100) }'
}

_cartao_proximo_id() {
    local ultimo num
    ultimo=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^C[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo" ]; then
        echo "C001"
    else
        num="${ultimo#C}"
        num=$((10#$num + 1))
        printf "C%03d" "$num"
    fi
}

_cartao_proximo_movimento() {
    local ultimo num
    ultimo=$(tail -n +2 "$MOVIMENTOS_CARTAO_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^M[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo" ]; then
        echo "M001"
    else
        num="${ultimo#M}"
        num=$((10#$num + 1))
        printf "M%03d" "$num"
    fi
}

cartao_obter_linha() {
    grep -m1 "^${1};" "$CLIENTES_FILE" 2>/dev/null
}

cartao_existe() {
    [ -n "$(cartao_obter_linha "$1")" ]
}

cartao_obter_saldo() {
    cartao_obter_linha "$1" | cut -d';' -f3
}

cartao_obter_nome() {
    cartao_obter_linha "$1" | cut -d';' -f2
}

_cartao_registar_movimento() {
    local id_cartao="$1" tipo="$2" valor="$3" saldo_ant="$4" saldo_novo="$5" id_venda="$6"
    local id_mov data hora
    id_mov=$(_cartao_proximo_movimento)
    data=$(date '+%Y-%m-%d')
    hora=$(date '+%H:%M:%S')
    echo "$id_mov;$data;$hora;$id_cartao;$tipo;$valor;$saldo_ant;$saldo_novo;${id_venda:--};$CARTAO_FILIAL_LOCAL;${OPERADOR_USERNAME:-SISTEMA}" \
        >> "$MOVIMENTOS_CARTAO_FILE"
}

_cartao_actualizar_saldo() {
    local id_cartao="$1" novo_saldo="$2" tmp
    tmp=$(mktemp)
    while IFS=';' read -r id nome saldo data filial; do
        if [ "$id" = "$id_cartao" ]; then
            echo "$id;$nome;$novo_saldo;$data;$filial"
        else
            echo "$id;$nome;$saldo;$data;$filial"
        fi
    done < "$CLIENTES_FILE" > "$tmp"
    mv "$tmp" "$CLIENTES_FILE"
}

cartao_preparar_venda() {
    local id_cartao="$1" subtotal="$2" desconto="$3"

    CARTAO_VENDA_ID=""
    CARTAO_VENDA_NOME=""
    CARTAO_VENDA_SUBTOTAL=""
    CARTAO_VENDA_DESCONTO=""
    CARTAO_VENDA_TOTAL=""
    CARTAO_VENDA_SALDO_ANTERIOR=""
    CARTAO_VENDA_SALDO_NOVO=""

    if [ -z "$id_cartao" ]; then
        echo -e "  ${VERMELHO}ID do cartao obrigatorio.${RESET}"
        return 1
    fi
    if ! cartao_existe "$id_cartao"; then
        echo -e "  ${VERMELHO}Cartao '$id_cartao' nao registado nesta base.${RESET}"
        echo -e "  ${AMARELO}Possivel causa:${RESET} clientes.csv ainda nao sincronizado com esta filial."
        return 1
    fi

    local nome saldo total novo_saldo
    nome=$(cartao_obter_nome "$id_cartao")
    saldo=$(cartao_obter_saldo "$id_cartao")
    total=$(_cartao_calcular_total "$subtotal" "$desconto")

    if ! _cartao_maior_ou_igual "$saldo" "$total"; then
        echo -e "  ${VERMELHO}Saldo insuficiente no cartao.${RESET}"
        echo -e "  Cliente: ${NEGRITO}${nome}${RESET}"
        echo -e "  Saldo:   KZ ${saldo}"
        echo -e "  Total:   KZ ${total}"
        return 1
    fi

    novo_saldo=$(_cartao_subtrair "$saldo" "$total")
    CARTAO_VENDA_ID="$id_cartao"
    CARTAO_VENDA_NOME="$nome"
    CARTAO_VENDA_SUBTOTAL="$subtotal"
    CARTAO_VENDA_DESCONTO="$desconto"
    CARTAO_VENDA_TOTAL="$total"
    CARTAO_VENDA_SALDO_ANTERIOR="$saldo"
    CARTAO_VENDA_SALDO_NOVO="$novo_saldo"
    return 0
}

cartao_finalizar_venda() {
    local id_venda="$1"
    [ -z "$CARTAO_VENDA_ID" ] && return 0

    _cartao_actualizar_saldo "$CARTAO_VENDA_ID" "$CARTAO_VENDA_SALDO_NOVO"
    _cartao_registar_movimento "$CARTAO_VENDA_ID" "COMPRA" "$CARTAO_VENDA_TOTAL" \
        "$CARTAO_VENDA_SALDO_ANTERIOR" "$CARTAO_VENDA_SALDO_NOVO" "$id_venda"
    log_acao "USO_CARTAO" "Cartao:$CARTAO_VENDA_ID Cliente:$CARTAO_VENDA_NOME Venda:$id_venda Total:$CARTAO_VENDA_TOTAL"
    _cartao_sincronizar_silencioso
}

_cartao_cadastrar_cliente() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | ADERIR CLIENTE${RESET}"
    separador

    read -rp "  Nome do cliente: " nome < /dev/tty
    [ -z "$nome" ] && { echo -e "  ${VERMELHO}Nome obrigatorio.${RESET}"; sleep 2; return; }

    local saldo_inicial
    while true; do
        read -rp "  Saldo inicial (KZ): " saldo_inicial < /dev/tty
        _cartao_numero_valido "$saldo_inicial" && break
        echo -e "  ${VERMELHO}Valor invalido. Exemplo: 10000 ou 10000.00${RESET}"
    done
    saldo_inicial=$(_cartao_formatar_valor "$saldo_inicial")

    local filial
    read -rp "  Filial de origem (Enter para $CARTAO_FILIAL_LOCAL): " filial < /dev/tty
    [ -z "$filial" ] && filial="$CARTAO_FILIAL_LOCAL"

    local id_cartao data
    id_cartao=$(_cartao_proximo_id)
    data=$(date '+%Y-%m-%d')

    echo "$id_cartao;$nome;$saldo_inicial;$data;$filial" >> "$CLIENTES_FILE"
    _cartao_registar_movimento "$id_cartao" "CARGA_INICIAL" "$saldo_inicial" "0.00" "$saldo_inicial" "-"
    log_acao "CRIAR_CARTAO" "Cartao:$id_cartao Cliente:$nome SaldoInicial:$saldo_inicial Filial:$filial"
    _cartao_sincronizar_silencioso

    separador
    echo -e "  ${VERDE}[OK]${RESET} Cartao criado com sucesso."
    echo -e "  ID:      ${CIANO}${id_cartao}${RESET}"
    echo -e "  Cliente: ${NEGRITO}${nome}${RESET}"
    echo -e "  Saldo:   KZ ${saldo_inicial}"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_cartao_listar_clientes() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | CLIENTES REGISTADOS${RESET}"
    separador

    local total
    total=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null | grep -c '.' || echo 0)
    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum cliente registado.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    printf "  %-8s %-28s %-12s %-12s %-15s\n" "CARTAO" "CLIENTE" "SALDO" "REGISTO" "FILIAL"
    separador
    while IFS=';' read -r id nome saldo data filial; do
        printf "  %-8s %-28s %-12s %-12s %-15s\n" \
            "$id" "${nome:0:28}" "KZ $saldo" "$data" "${filial:0:15}"
    done < <(tail -n +2 "$CLIENTES_FILE")

    separador
    echo -e "  Total: ${CIANO}${total}${RESET} cliente(s)"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_cartao_consultar() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | CONSULTAR${RESET}"
    separador

    read -rp "  ID do cartao: " id_cartao < /dev/tty
    if ! cartao_existe "$id_cartao"; then
        echo -e "  ${VERMELHO}Cartao nao encontrado.${RESET}"
        echo -e "  ${AMARELO}Se o cliente for de outra filial, a base pode nao estar sincronizada.${RESET}"
        sleep 3; return
    fi

    local linha nome saldo data filial
    linha=$(cartao_obter_linha "$id_cartao")
    nome=$(echo "$linha" | cut -d';' -f2)
    saldo=$(echo "$linha" | cut -d';' -f3)
    data=$(echo "$linha" | cut -d';' -f4)
    filial=$(echo "$linha" | cut -d';' -f5)

    echo -e "  Cartao:        ${CIANO}${id_cartao}${RESET}"
    echo -e "  Cliente:       ${NEGRITO}${nome}${RESET}"
    echo -e "  Saldo:         ${VERDE}KZ ${saldo}${RESET}"
    echo -e "  Data registo:  ${data}"
    echo -e "  Filial origem: ${filial}"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_cartao_carregar_saldo() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | CARREGAR SALDO${RESET}"
    separador

    read -rp "  ID do cartao: " id_cartao < /dev/tty
    if ! cartao_existe "$id_cartao"; then
        echo -e "  ${VERMELHO}Cartao nao encontrado.${RESET}"; sleep 2; return
    fi

    local valor
    while true; do
        read -rp "  Valor a carregar (KZ): " valor < /dev/tty
        _cartao_numero_valido "$valor" && _cartao_maior_ou_igual "$valor" "0.01" && break
        echo -e "  ${VERMELHO}Valor invalido.${RESET}"
    done
    valor=$(_cartao_formatar_valor "$valor")

    local nome saldo_ant saldo_novo
    nome=$(cartao_obter_nome "$id_cartao")
    saldo_ant=$(cartao_obter_saldo "$id_cartao")
    saldo_novo=$(_cartao_somar "$saldo_ant" "$valor")

    _cartao_actualizar_saldo "$id_cartao" "$saldo_novo"
    _cartao_registar_movimento "$id_cartao" "CARREGAMENTO" "$valor" "$saldo_ant" "$saldo_novo" "-"
    log_acao "CARREGAR_CARTAO" "Cartao:$id_cartao Cliente:$nome Valor:$valor NovoSaldo:$saldo_novo"
    _cartao_sincronizar_silencioso

    echo -e "\n  ${VERDE}[OK]${RESET} Saldo actualizado."
    echo -e "  Cliente: ${NEGRITO}${nome}${RESET}"
    echo -e "  Saldo:   KZ ${saldo_ant} -> ${CIANO}KZ ${saldo_novo}${RESET}"
    sleep 3
}

_cartao_simular_compra() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | SIMULAR COMPRA${RESET}"
    separador
    echo -e "  Use esta opcao para demonstrar a Fase 6 sem depender da Fase 5.\n"

    read -rp "  ID do cartao: " id_cartao < /dev/tty

    local subtotal desconto
    while true; do
        read -rp "  Total da compra antes do desconto (KZ): " subtotal < /dev/tty
        _cartao_numero_valido "$subtotal" && break
        echo -e "  ${VERMELHO}Valor invalido.${RESET}"
    done
    while true; do
        read -rp "  Desconto do produto (%): " desconto < /dev/tty
        [[ "$desconto" =~ ^[0-9]+$ ]] && [ "$desconto" -ge 0 ] && [ "$desconto" -le 100 ] && break
        echo -e "  ${VERMELHO}Desconto invalido (0-100).${RESET}"
    done

    if ! cartao_preparar_venda "$id_cartao" "$subtotal" "$desconto"; then
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    separador
    echo -e "  Cliente:         ${NEGRITO}${CARTAO_VENDA_NOME}${RESET}"
    echo -e "  Saldo actual:    KZ ${CARTAO_VENDA_SALDO_ANTERIOR}"
    echo -e "  Subtotal:        KZ ${CARTAO_VENDA_SUBTOTAL}"
    echo -e "  Desconto:        ${CARTAO_VENDA_DESCONTO}%"
    echo -e "  Total a debitar: ${VERDE}KZ ${CARTAO_VENDA_TOTAL}${RESET}"
    echo -e "  Novo saldo:      ${CIANO}KZ ${CARTAO_VENDA_SALDO_NOVO}${RESET}"
    separador
    read -rp "  Confirmar simulacao como compra? (s/N): " conf < /dev/tty
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    cartao_finalizar_venda "SIM-$(date '+%H%M%S')"
    echo -e "\n  ${VERDE}[OK]${RESET} Operacao registada no historico do cartao."
    sleep 3
}

_cartao_historico() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | HISTORICO${RESET}"
    separador

    read -rp "  ID do cartao (Enter para todos): " id_cartao < /dev/tty
    printf "  %-6s %-10s %-8s %-8s %-14s %-10s %-10s %-10s %-8s\n" \
        "MOV" "DATA" "HORA" "CARTAO" "TIPO" "VALOR" "ANTES" "DEPOIS" "VENDA"
    separador

    local count=0
    while IFS=';' read -r id data hora cartao tipo valor antes depois venda filial operador; do
        [ -n "$id_cartao" ] && [ "$cartao" != "$id_cartao" ] && continue
        printf "  %-6s %-10s %-8s %-8s %-14s %-10s %-10s %-10s %-8s\n" \
            "$id" "$data" "$hora" "$cartao" "${tipo:0:14}" "$valor" "$antes" "$depois" "$venda"
        count=$(( count + 1 ))
    done < <(tail -n +2 "$MOVIMENTOS_CARTAO_FILE" 2>/dev/null)

    [ "$count" -eq 0 ] && echo -e "  ${AMARELO}Nenhum movimento encontrado.${RESET}"
    separador
    echo -e "  Movimento(s): ${CIANO}${count}${RESET}"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_cartao_estado_sincronizacao() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | SINCRONIZACAO ENTRE FILIAIS${RESET}"
    separador
    echo -e "  Estado: ${AMARELO}preparada, mas desactivada por enquanto.${RESET}"
    echo ""
    echo "  Para activar na Fase 10:"
    echo "  1) configurar rede entre filiais;"
    echo "  2) configurar SSH sem senha;"
    echo "  3) criar $BASE/rede/filiais_cartao.conf;"
    echo "  4) exportar CARTAO_SYNC_ATIVA=1 no ambiente do sistema."
    echo ""
    echo "  Formato do ficheiro de filiais:"
    echo "  Huambo;filial_huambo;/opt/catolica_market/clientes/"
    echo "  Luanda;filial_luanda;/opt/catolica_market/clientes/"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_cartao_sincronizar_silencioso() {
    [ "${CARTAO_SYNC_ATIVA:-0}" = "1" ] || return 0
    _cartao_sincronizar_clientes >/dev/null 2>&1 || true
}

_cartao_sincronizar_clientes() {
    local conf="$BASE/rede/filiais_cartao.conf"
    [ "${CARTAO_SYNC_ATIVA:-0}" = "1" ] || return 0
    [ -f "$conf" ] || return 0
    command -v rsync >/dev/null 2>&1 || return 0

    while IFS=';' read -r nome host caminho; do
        [[ "$nome" =~ ^#.*$ ]] && continue
        [ -z "$host" ] && continue
        rsync -az "$CARTAO_DIR/" "${host}:${caminho:-/opt/catolica_market/clientes/}"
    done < "$conf"
}

menu_cartao() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}CARTAO DE CLIENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        echo -e "  Filial local: ${CIANO}${CARTAO_FILIAL_LOCAL}${RESET}"
        separador
        echo "  1) Aderir cliente e criar cartao"
        echo "  2) Listar clientes"
        echo "  3) Consultar cartao"
        echo "  4) Carregar saldo"
        echo "  5) Simular compra com cartao"
        echo "  6) Historico de movimentos"
        echo "  7) Estado da sincronizacao"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opcao: " op < /dev/tty
        case "$op" in
            1) _cartao_cadastrar_cliente ;;
            2) _cartao_listar_clientes ;;
            3) _cartao_consultar ;;
            4) _cartao_carregar_saldo ;;
            5) _cartao_simular_compra ;;
            6) _cartao_historico ;;
            7) _cartao_estado_sincronizacao ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opcao invalida.${RESET}"; sleep 1 ;;
        esac
    done
}
