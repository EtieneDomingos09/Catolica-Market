#!/bin/bash
# ============================================================
# fase03_produtos.sh — Católica Market
# Fase 03: Catálogo de Produtos
#
# Responsável: Amarildo
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expõe: menu_produtos()
# ============================================================

# ── Caminhos (herdam BASE do main) ───────────────────────────
PRODUTOS_FILE="$BASE/produtos/produtos.csv"

# ── Categorias ───────────────────────────────────────────────
CATEGORIAS_PRODUTOS=("Alimentação" "Vestuário" "Bebidas" "Limpeza" "Hortifruti")

# ── Setup do módulo ──────────────────────────────────────────
_setup_produtos() {
    if [ ! -f "$PRODUTOS_FILE" ]; then
        echo "CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO" > "$PRODUTOS_FILE"
    fi
}
_setup_produtos

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

_gerar_codigo_produto() {
    local ultimo
    ultimo=$(tail -n +2 "$PRODUTOS_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^P[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo" ]; then
        echo "P001"
    else
        local num="${ultimo#P}"
        num=$((10#$num + 1))
        printf "P%03d" "$num"
    fi
}

produto_existe() {
    grep -q "^${1};" "$PRODUTOS_FILE" 2>/dev/null
}

_obter_nome_produto() {
    grep "^${1};" "$PRODUTOS_FILE" 2>/dev/null | cut -d';' -f2
}

# ============================================================
# QR CODE — geração ligada ao código do produto
# ============================================================
_gerar_qrcode_produto() {
    local codigo="$1"
    local qr_dir="$BASE/produtos/qrcodes"

    if ! command -v qrencode &>/dev/null; then
        echo -e "  ${AMARELO}[AVISO] 'qrencode' não instalado — QR code não gerado.${RESET}"
        echo -e "  ${AMARELO}Instale com: sudo apt install qrencode${RESET}"
        return 1
    fi

    if ! mkdir -p "$qr_dir" 2>/dev/null; then
        echo -e "  ${VERMELHO}[ERRO] Sem permissão para criar '${qr_dir}'.${RESET}"
        return 1
    fi

    if ! qrencode -o "$qr_dir/${codigo}.png" "$codigo" 2>/tmp/qrencode_erro.log; then
        echo -e "  ${VERMELHO}[ERRO] Falha ao gerar QR code para '${codigo}'.${RESET}"
        echo -e "  ${AMARELO}Detalhe: $(cat /tmp/qrencode_erro.log 2>/dev/null)${RESET}"
        return 1
    fi

    return 0
}

# ============================================================
# FUNÇÕES PRINCIPAIS
# ============================================================

_cadastrar_produto() {
    cabecalho
    echo -e "  ${NEGRITO}PRODUTOS | CRIAR PRODUTO${RESET}"
    separador

    read -rp "  Nome do produto: " nome_produto
    if [ -z "$nome_produto" ]; then
        echo -e "  ${VERMELHO}Nome obrigatório.${RESET}"; sleep 2; return
    fi

    echo -e "  Categorias: ${CIANO}$(IFS='|'; echo "${CATEGORIAS_PRODUTOS[*]}")${RESET}"
    read -rp "  Categoria: " categoria
    if ! printf '%s\n' "${CATEGORIAS_PRODUTOS[@]}" | grep -qx "$categoria"; then
        echo -e "  ${VERMELHO}Categoria inválida.${RESET}"; sleep 2; return
    fi

    while true; do
        read -rp "  Preço (AOA): " preco
        [[ "$preco" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]] && break
        echo -e "  ${VERMELHO}Preço inválido (ex: 10.50).${RESET}"
    done

    while true; do
        read -rp "  Desconto cartão (%): " desconto_cartao
        [[ "$desconto_cartao" =~ ^[0-9]+$ ]] \
            && [ "$desconto_cartao" -ge 0 ] \
            && [ "$desconto_cartao" -le 100 ] && break
        echo -e "  ${VERMELHO}Desconto inválido (0-100).${RESET}"
    done

    local codigo
    codigo=$(_gerar_codigo_produto)
    echo "$codigo;$nome_produto;$categoria;$preco;$desconto_cartao" >> "$PRODUTOS_FILE"

    # Registar também no stock com quantidade 0 (a Fase 04 gere as quantidades)
    local stock_file="$BASE/stock/stock.csv"
    [ -f "$stock_file" ] && echo "$codigo;0;N/A" >> "$stock_file"

    log_acao "CRIAR_PRODUTO" "Código:$codigo Nome:$nome_produto Cat:$categoria Preço:$preco"

    local qr_gerado=1
    _gerar_qrcode_produto "$codigo" || qr_gerado=0

    separador
    echo -e "  ${VERDE}[OK]${RESET} Produto criado!"
    echo -e "  Código: ${CIANO}${codigo}${RESET} | Categoria: ${CIANO}${categoria}${RESET}"
    if [ "$qr_gerado" -eq 1 ]; then
        echo -e "  QR Code: ${CIANO}${BASE}/produtos/qrcodes/${codigo}.png${RESET}"
    fi
    echo -e "\n  Prima Enter..."; read -r
}

_listar_produtos() {
    cabecalho
    echo -e "  ${NEGRITO}PRODUTOS | LISTA${RESET}"
    separador

    local total
    total=$(tail -n +2 "$PRODUTOS_FILE" 2>/dev/null | grep -c '.' || echo 0)

    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum produto cadastrado.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  ┌──────┬────────────────────────────────┬───────────────┬────────────┬──────────┐\n"
    printf "  │ %-4s │ %-30s │ %-13s │ %-10s │ %-8s │\n" \
        "CÓD" "NOME" "CATEGORIA" "PREÇO (AOA)" "DESC.%"
    printf "  ├──────┼────────────────────────────────┼───────────────┼────────────┼──────────┤\n"

    while IFS=';' read -r codigo nome categoria preco desconto; do
        printf "  │ %-4s │ %-30s │ %-13s │ %10s │ %8s │\n" \
            "${codigo:0:4}" "${nome:0:30}" "${categoria:0:13}" \
            "${preco}" "${desconto}%"
    done < <(tail -n +2 "$PRODUTOS_FILE")

    printf "  └──────┴────────────────────────────────┴───────────────┴────────────┴──────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} produto(s)"
    echo -e "\n  Prima Enter..."; read -r
}

_consultar_produto() {
    cabecalho
    echo -e "  ${NEGRITO}PRODUTOS | CONSULTAR${RESET}"
    separador

    read -rp "  Código ou nome: " busca
    if [ -z "$busca" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 2; return
    fi

    local resultados
    resultados=$(grep -i "${busca}" "$PRODUTOS_FILE" 2>/dev/null | grep -v "^CODIGO")

    if [ -z "$resultados" ]; then
        echo -e "  ${AMARELO}Nenhum produto encontrado para '${busca}'.${RESET}"
        sleep 2; return
    fi

    echo ""
    while IFS=';' read -r codigo nome categoria preco desconto; do
        local stock
        stock=$(grep "^${codigo};" "$BASE/stock/stock.csv" 2>/dev/null | cut -d';' -f2)
        local localizacao
        localizacao=$(grep "^${codigo};" "$BASE/stock/stock.csv" 2>/dev/null | cut -d';' -f3)
        separador
        echo -e "  Código:          ${CIANO}${codigo}${RESET}"
        echo -e "  Nome:            ${NEGRITO}${nome}${RESET}"
        echo -e "  Categoria:       ${categoria}"
        echo -e "  Preço:           KZ ${preco}"
        echo -e "  Desconto cartão: ${desconto}%"
        echo -e "  Stock actual:    ${stock:-0} unidades"
        echo -e "  Localização:     ${localizacao:-N/A}"
    done <<< "$resultados"

    separador
    echo -e "\n  Prima Enter..."; read -r
}

_remover_produto() {
    cabecalho
    echo -e "  ${NEGRITO}PRODUTOS | REMOVER${RESET}"
    separador
    echo -e "  ${AMARELO}Atenção: acção irreversível.${RESET}\n"

    read -rp "  Código do produto: " codigo
    if [ -z "$codigo" ]; then
        echo -e "  ${VERMELHO}Código obrigatório.${RESET}"; sleep 2; return
    fi
    if ! produto_existe "$codigo"; then
        echo -e "  ${VERMELHO}Produto '$codigo' não encontrado.${RESET}"; sleep 2; return
    fi

    local nome categoria preco
    nome=$(grep "^${codigo};" "$PRODUTOS_FILE" | cut -d';' -f2)
    categoria=$(grep "^${codigo};" "$PRODUTOS_FILE" | cut -d';' -f3)
    preco=$(grep "^${codigo};" "$PRODUTOS_FILE" | cut -d';' -f4)

    separador
    echo -e "  Nome:      ${NEGRITO}${nome}${RESET}"
    echo -e "  Categoria: ${categoria}"
    echo -e "  Preço:     KZ ${preco}"
    separador

    read -rp "  Confirmar remoção? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    # Remover do catálogo
    local tmp
    tmp=$(mktemp)
    grep -v "^${codigo};" "$PRODUTOS_FILE" > "$tmp" && mv "$tmp" "$PRODUTOS_FILE"

    # Remover do stock
    local stock_file="$BASE/stock/stock.csv"
    if [ -f "$stock_file" ]; then
        tmp=$(mktemp)
        grep -v "^${codigo};" "$stock_file" > "$tmp" && mv "$tmp" "$stock_file"
    fi

    # Remover o QR code associado, se existir
    rm -f "$BASE/produtos/qrcodes/${codigo}.png"

    log_acao "REMOVER_PRODUTO" "Código:$codigo Nome:$nome"
    echo -e "\n  ${VERDE}[OK]${RESET} Produto '${nome}' removido."
    sleep 2
}

_reimprimir_qrcode() {
    cabecalho
    echo -e "  ${NEGRITO}PRODUTOS | (RE)GERAR QR CODE${RESET}"
    separador

    read -rp "  Código do produto: " codigo
    if ! produto_existe "$codigo"; then
        echo -e "  ${VERMELHO}Produto '$codigo' não encontrado.${RESET}"; sleep 2; return
    fi

    local nome
    nome=$(_obter_nome_produto "$codigo")

    if _gerar_qrcode_produto "$codigo"; then
        log_acao "REGERAR_QRCODE" "Código:$codigo Nome:$nome"
        echo -e "\n  ${VERDE}[OK]${RESET} QR Code gerado para '${nome}'."
        echo -e "  Ficheiro: ${CIANO}${BASE}/produtos/qrcodes/${codigo}.png${RESET}"
    fi
    sleep 2
}

# ============================================================
# MENU — chamado pelo catolica_market.sh
# ============================================================
menu_produtos() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}CATÁLOGO DE PRODUTOS${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Criar produto"
        echo "  2) Listar produtos"
        echo "  3) Consultar produto"
        echo "  4) Remover produto"
        echo "  5) (Re)gerar QR code"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _cadastrar_produto ;;
            2) _listar_produtos ;;
            3) _consultar_produto ;;
            4) _remover_produto ;;
            5) _reimprimir_qrcode ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
