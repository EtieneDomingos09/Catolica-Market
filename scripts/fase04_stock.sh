#!/bin/bash
# ============================================================
# fase04_stock.sh — Católica Market
# Fase 04: Controlo de Stock (físico ↔ sistema)
#
# Responsável: Amarildo + Joyce
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expõe: menu_stock()
# Depende da fase03 (produto_existe, _obter_nome_produto)
# ============================================================

# ── Caminho (herda BASE do main) ─────────────────────────────
STOCK_FILE="$BASE/stock/stock.csv"
STOCK_MINIMO=10   # alerta abaixo deste valor

# ── Setup do módulo ──────────────────────────────────────────
_setup_stock() {
    if [ ! -f "$STOCK_FILE" ]; then
        echo "CODIGO;QUANTIDADE;LOCALIZACAO" > "$STOCK_FILE"
    fi
}
_setup_stock

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

obter_stock_atual() {
    local stock
    stock=$(grep "^${1};" "$STOCK_FILE" 2>/dev/null | cut -d';' -f2)
    echo "${stock:-0}"
}

_stock_existe() {
    grep -q "^${1};" "$STOCK_FILE" 2>/dev/null
}

# ============================================================
# debitar_stock — decrementa quantidade em stock.csv
# Usada por outros módulos (ex: fase05, checkout QR/manual)
# para não duplicar a lógica de reescrita do ficheiro.
#
# Uso: debitar_stock "$codigo" "$quantidade"
# Retorna: 0 = sucesso | 1 = produto inexistente ou stock insuficiente
# ============================================================
debitar_stock() {
    local codigo="$1"
    local quantidade="$2"

    if ! _stock_existe "$codigo"; then
        return 1
    fi

    local stock_atual novo_stock
    stock_atual=$(obter_stock_atual "$codigo")

    if ! [[ "$quantidade" =~ ^[0-9]+$ ]] || [ "$stock_atual" -lt "$quantidade" ] 2>/dev/null; then
        return 1
    fi

    novo_stock=$(( stock_atual - quantidade ))

    local tmp
    tmp=$(mktemp)
    while IFS=';' read -r cod qtd loc; do
        if [ "$cod" = "$codigo" ]; then
            echo "$cod;$novo_stock;$loc"
        else
            echo "$cod;$qtd;$loc"
        fi
    done < "$STOCK_FILE" > "$tmp"
    mv "$tmp" "$STOCK_FILE"

    return 0
}

# ============================================================
# FUNÇÕES PRINCIPAIS
# ============================================================

_ver_stock() {
    cabecalho
    echo -e "  ${NEGRITO}STOCK | LISTAGEM COMPLETA${RESET}"
    separador

    local total
    total=$(tail -n +2 "$STOCK_FILE" 2>/dev/null | grep -c '.' || echo 0)

    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum produto em stock.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  ┌──────────┬────────────────────────────────┬────────────┬───────────────┬─────────┐\n"
    printf "  │ %-8s  │ %-30s │ %-10s │ %-10s   │ %-8s│\n" \
        "CÓD" "NOME" "QUANTIDADE" "LOCALIZAÇÃO" "ALERTA"
    printf "  ├──────────┼────────────────────────────────┼────────────┼───────────────┼─────────┤\n"

    while IFS=';' read -r codigo quantidade localizacao; do
        local nome alerta
        nome=$(_obter_nome_produto "$codigo" 2>/dev/null || echo "—")
        if [ "$quantidade" -le "$STOCK_MINIMO" ] 2>/dev/null; then
            alerta="${VERMELHO}BAIXO${RESET}"
        else
            alerta="${VERDE}OK${RESET}"
        fi
        printf "  │ %-8s │ %-30s  │ %-10s │ %13s │ %5s" \
            "${codigo:0:4}" "${nome:0:30}" "${quantidade}" "${localizacao:0:13}"
        echo -e "${alerta} │"
    done < <(tail -n +2 "$STOCK_FILE")

    printf "  └──────────┴────────────────────────────────┴────────────┴───────────────┴─────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} produto(s) em stock"
    echo -e "  Alerta de stock mínimo: ${VERMELHO}≤ ${STOCK_MINIMO} unidades${RESET}"
    echo -e "\n  Prima Enter..."; read -r
}

#
# _entrada_mercadoria — registo de entrada de stock (goods received)
#
# Consolida o que antes eram duas funções quase idênticas
# (_atualizar_stock + _entrada_mercadoria, ambas reescreviam
# stock.csv da mesma forma — bug identificado pela equipa).
# A correcção de quantidade "à vontade" foi propositadamente
# retirada: para corrigir divergências usa-se a Reconciliação
# (opção 4), que exige contagem física em vez de aceitar
# qualquer número às cegas — mais seguro.
#
_entrada_mercadoria() {
    cabecalho
    echo -e "  ${NEGRITO}STOCK | ENTRADA DE MERCADORIA${RESET}"
    separador

    read -rp "  Código do produto: " codigo
    if ! _stock_existe "$codigo"; then
        echo -e "  ${VERMELHO}Produto '$codigo' não encontrado.${RESET}"; sleep 2; return
    fi

    local nome stock_atual localizacao_atual
    nome=$(_obter_nome_produto "$codigo" 2>/dev/null || echo "$codigo")
    stock_atual=$(obter_stock_atual "$codigo")
    localizacao_atual=$(grep "^${codigo};" "$STOCK_FILE" | cut -d';' -f3)

    echo -e "\n  Produto:     ${NEGRITO}${nome}${RESET}"
    echo -e "  Stock actual: ${CIANO}${stock_atual}${RESET} unidades"
    echo -e "  Localização: ${localizacao_atual}\n"

    while true; do
        read -rp "  Quantidade a adicionar: " quantidade_entrada
        [[ "$quantidade_entrada" =~ ^[0-9]+$ ]] && [ "$quantidade_entrada" -gt 0 ] && break
        echo -e "  ${VERMELHO}Quantidade inválida.${RESET}"
    done

    read -rp "  Nova localização (Enter para manter '${localizacao_atual}'): " nova_localizacao
    [ -z "$nova_localizacao" ] && nova_localizacao="$localizacao_atual"

    local novo_stock=$(( stock_atual + quantidade_entrada ))

    local tmp
    tmp=$(mktemp)
    while IFS=';' read -r cod qtd loc; do
        if [ "$cod" = "$codigo" ]; then
            echo "$cod;$novo_stock;$nova_localizacao"
        else
            echo "$cod;$qtd;$loc"
        fi
    done < "$STOCK_FILE" > "$tmp"
    mv "$tmp" "$STOCK_FILE"

    log_acao "MERCADORIA_ENTRADA" "Código:$codigo Nome:$nome Entrada:$quantidade_entrada Total:$novo_stock Localização:$nova_localizacao"

    echo -e "\n  ${VERDE}[OK]${RESET} Entrada registada!"
    echo -e "  ${stock_atual} + ${quantidade_entrada} = ${CIANO}${novo_stock}${RESET} unidades"
    [ "$nova_localizacao" != "$localizacao_atual" ] && echo -e "  Localização actualizada: ${localizacao_atual} → ${CIANO}${nova_localizacao}${RESET}"
    sleep 2
}

_alertas_stock() {
    cabecalho
    echo -e "  ${NEGRITO}STOCK | ALERTAS DE STOCK MÍNIMO${RESET}"
    separador
    echo -e "  Produtos com stock ≤ ${AMARELO}${STOCK_MINIMO}${RESET} unidades:\n"

    local encontrou=0
    while IFS=';' read -r codigo quantidade localizacao; do
        if [ "$quantidade" -le "$STOCK_MINIMO" ] 2>/dev/null; then
            local nome
            nome=$(_obter_nome_produto "$codigo" 2>/dev/null || echo "$codigo")
            echo -e "  ${VERMELHO}⚠${RESET}  ${NEGRITO}${nome}${RESET} (${codigo}) — ${VERMELHO}${quantidade} unidades${RESET} — ${localizacao}"
            encontrou=1
        fi
    done < <(tail -n +2 "$STOCK_FILE")

    if [ "$encontrou" -eq 0 ]; then
        echo -e "  ${VERDE}Todos os produtos têm stock suficiente.${RESET}"
    fi

    echo -e "\n  Prima Enter..."; read -r
}

_reconciliacao_stock() {
    cabecalho
    echo -e "  ${NEGRITO}STOCK | RECONCILIAÇÃO (físico ↔ sistema)${RESET}"
    separador
    echo -e "  Introduz a contagem física para cada produto.\n"

    local divergencias=0

    while IFS=';' read -r codigo quantidade localizacao; do
        local nome
        nome=$(_obter_nome_produto "$codigo" 2>/dev/null || echo "$codigo")
        echo -e "  Produto: ${NEGRITO}${nome}${RESET} | Sistema: ${CIANO}${quantidade}${RESET} unidades"

        # CORRIGIDO: leitura explícita do terminal para não conflituar com o
        # while que lê o ficheiro stock.csv pelo stdin
        read -rp "  Contagem física: " contagem < /dev/tty

        if [[ ! "$contagem" =~ ^[0-9]+$ ]]; then
            echo -e "  ${AMARELO}Ignorado.${RESET}\n"; continue
        fi

        if [ "$contagem" -ne "$quantidade" ]; then
            local diff=$(( contagem - quantidade ))
            echo -e "  ${VERMELHO}Divergência detectada: ${diff} unidades${RESET}"
            read -rp "  Actualizar sistema para $contagem? (s/N): " conf < /dev/tty
            if [[ "$conf" =~ ^[sS]$ ]]; then
                local tmp
                tmp=$(mktemp)
                while IFS=';' read -r cod qtd loc; do
                    if [ "$cod" = "$codigo" ]; then
                        echo "$cod;$contagem;$loc"
                    else
                        echo "$cod;$qtd;$loc"
                    fi
                done < "$STOCK_FILE" > "$tmp"
                mv "$tmp" "$STOCK_FILE"
                log_acao "RECONCILIACAO" "Código:$codigo Sistema:$quantidade Físico:$contagem Diff:$diff"
                divergencias=$(( divergencias + 1 ))
            fi
        else
            echo -e "  ${VERDE}OK — sem divergência.${RESET}"
        fi
        echo ""
    done < <(tail -n +2 "$STOCK_FILE")

    echo -e "  ${VERDE}[OK]${RESET} Reconciliação concluída. Divergências corrigidas: ${CIANO}${divergencias}${RESET}"
    echo -e "\n  Prima Enter..."; read -r
}

# ============================================================
# MENU — chamado pelo catolica_market.sh
# ============================================================
menu_stock() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}CONTROLO DE STOCK${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Ver stock actual"
        echo "  2) Registar entrada de mercadoria"
        echo "  3) Alertas de stock mínimo"
        echo "  4) Reconciliação físico ↔ sistema"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _ver_stock ;;
            2) _entrada_mercadoria ;;
            3) _alertas_stock ;;
            4) _reconciliacao_stock ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
