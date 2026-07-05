#!/bin/bash
# ============================================================
# fase05_caixas.sh — Católica Market
# Fase 05: Registo de Caixas & Operadores
#
# Responsável: Joyce
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expõe: menu_caixas()
#
# Resolve: "dificuldades na verificação de qual funcionário
# operou determinado caixa" — enunciado SO I
# ============================================================

# ── Caminhos (herdam BASE do main) ───────────────────────────
CAIXAS_FILE="$BASE/caixas/caixas.csv"
VENDAS_FILE="$BASE/vendas/vendas.csv"
CLIENTES_FILE="$BASE/clientes/clientes.csv"

# ── Setup do módulo ──────────────────────────────────────────
_setup_caixas() {
    if [ ! -f "$CAIXAS_FILE" ]; then
        echo "ID_CAIXA;OPERADOR;DATA_ABERTURA;HORA_ABERTURA;DATA_FECHO;HORA_FECHO;TOTAL_VENDAS;ESTADO" \
            > "$CAIXAS_FILE"
    fi
    if [ ! -f "$VENDAS_FILE" ]; then
        echo "ID_VENDA;ID_CAIXA;OPERADOR;DATA;HORA;COD_PRODUTO;NOME_PRODUTO;QTD;PRECO_UNIT;DESCONTO;TOTAL" \
            > "$VENDAS_FILE"
    fi
    if [ ! -f "$CLIENTES_FILE" ]; then
        mkdir -p "$(dirname "$CLIENTES_FILE")"
        echo "ID_CARTAO;NUM_CARTAO;NOME_CLIENTE;SALDO_KZ;DATA_REGISTO;FILIAL_ORIGEM" > "$CLIENTES_FILE"
    fi
}
_setup_caixas

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

_proximo_id_caixa() {
    local ultimo
    ultimo=$(tail -n +2 "$CAIXAS_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^CX[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo" ]; then echo "CX001"; return; fi
    local num="${ultimo#CX}"
    num=$((10#$num + 1))
    printf "CX%03d" "$num"
}

_proximo_id_venda() {
    local ultimo
    ultimo=$(tail -n +2 "$VENDAS_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^V[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo" ]; then echo "V001"; return; fi
    local num="${ultimo#V}"
    num=$((10#$num + 1))
    printf "V%03d" "$num"
}

_proximo_id_cliente() {
    local ultimo

    ultimo=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null \
        | cut -d';' -f1 \
        | grep -E '^CT[0-9]+$' \
        | sort \
        | tail -1)

    if [ -z "$ultimo" ]; then
        echo "CT001"
        return
    fi

    local num="${ultimo#CT}"
    num=$((10#$num + 1))

    printf "CT%03d" "$num"
}



# Verifica se o operador já tem uma caixa aberta
_caixa_aberta_por_operador() {
    grep ";${OPERADOR_USERNAME};" "$CAIXAS_FILE" 2>/dev/null \
        | grep ";aberta$" | head -1
}

# Obtém o ID da caixa aberta do operador actual
_id_caixa_aberta() {
    _caixa_aberta_por_operador | cut -d';' -f1
}

# Soma total de vendas de uma caixa
_total_vendas_caixa() {
    local id_caixa="$1"
    local total=0
    while IFS=';' read -r id_v id_c op data hora cod nome qtd preco desc tot; do
        if [ "$id_c" = "$id_caixa" ]; then
            total=$(echo "$total + $tot" | bc 2>/dev/null || echo "$total")
        fi
    done < <(tail -n +2 "$VENDAS_FILE" 2>/dev/null)
    echo "$total"
}

# ============================================================
# FUNÇÕES PRINCIPAIS
# ============================================================

_abrir_caixa() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | ABRIR CAIXA${RESET}"
    separador

    # Verificar se já tem caixa aberta
    local caixa_existente
    caixa_existente=$(_caixa_aberta_por_operador)
    if [ -n "$caixa_existente" ]; then
        local id_ex
        id_ex=$(echo "$caixa_existente" | cut -d';' -f1)
        echo -e "  ${AMARELO}Já tem a caixa ${NEGRITO}${id_ex}${RESET}${AMARELO} aberta.${RESET}"
        echo -e "  Feche-a primeiro antes de abrir uma nova."
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    local novo_id data hora
    novo_id=$(_proximo_id_caixa)
    data=$(date '+%Y-%m-%d')
    hora=$(date '+%H:%M:%S')

    echo ""
    echo -e "  Operador:  ${NEGRITO}${OPERADOR_NOME}${RESET}"
    echo -e "  Caixa ID:  ${CIANO}${novo_id}${RESET}"
    echo -e "  Data/Hora: ${data} ${hora}"
    echo ""
    read -rp "  Confirmar abertura? (s/N): " conf < /dev/tty
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    echo "$novo_id;$OPERADOR_USERNAME;$data;$hora;;;0;aberta" >> "$CAIXAS_FILE"
    log_acao "ABRIR_CAIXA" "Caixa:$novo_id Operador:$OPERADOR_USERNAME"

    echo -e "\n  ${VERDE}[OK]${RESET} Caixa ${NEGRITO}${novo_id}${RESET} aberta às ${hora}."
    sleep 2
}

_fechar_caixa() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | FECHAR CAIXA${RESET}"
    separador

    local caixa_linha
    caixa_linha=$(_caixa_aberta_por_operador)
    if [ -z "$caixa_linha" ]; then
        echo -e "  ${VERMELHO}Não tem nenhuma caixa aberta.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    local id_caixa data_ab hora_ab total
    id_caixa=$(echo "$caixa_linha" | cut -d';' -f1)
    data_ab=$(echo "$caixa_linha"  | cut -d';' -f3)
    hora_ab=$(echo "$caixa_linha"  | cut -d';' -f4)
    total=$(_total_vendas_caixa "$id_caixa")

    local data_fecho hora_fecho
    data_fecho=$(date '+%Y-%m-%d')
    hora_fecho=$(date '+%H:%M:%S')

    separador
    echo -e "  Caixa:       ${CIANO}${id_caixa}${RESET}"
    echo -e "  Operador:    ${NEGRITO}${OPERADOR_NOME}${RESET}"
    echo -e "  Abertura:    ${data_ab} ${hora_ab}"
    echo -e "  Fecho:       ${data_fecho} ${hora_fecho}"
    echo -e "  Total vendas: ${VERDE}KZ ${total}${RESET}"
    separador

    read -rp "  Confirmar fecho? (s/N): " conf < /dev/tty
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    # Actualizar linha da caixa com data/hora de fecho, total e estado
    local tmp
    tmp=$(mktemp)
    while IFS=';' read -r id op dab hab dfe hfe tot est; do
        if [ "$id" = "$id_caixa" ]; then
            echo "$id;$op;$dab;$hab;$data_fecho;$hora_fecho;$total;fechada"
        else
            echo "$id;$op;$dab;$hab;$dfe;$hfe;$tot;$est"
        fi
    done < "$CAIXAS_FILE" > "$tmp"
    mv "$tmp" "$CAIXAS_FILE"

    log_acao "FECHAR_CAIXA" "Caixa:$id_caixa Operador:$OPERADOR_USERNAME Total:$total"

    echo -e "\n  ${VERDE}[OK]${RESET} Caixa ${id_caixa} fechada. Total: ${VERDE}KZ ${total}${RESET}"
    sleep 2
}

_registar_venda() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | REGISTAR VENDA${RESET}"
    separador

  # Verificar caixa aberta
    local id_caixa
    id_caixa=$(_id_caixa_aberta)
    if [ -z "$id_caixa" ]; then
        echo -e "  ${VERMELHO}Não tem caixa aberta. Abra uma caixa primeiro.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    echo -e "  Caixa activa: ${CIANO}${id_caixa}${RESET}\n"

  # Verificar se fase03 está disponível
    if [ ! -f "$BASE/produtos/produtos.csv" ]; then
        echo -e "  ${VERMELHO}Catálogo de produtos não disponível.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    read -rp "  Código do produto: " cod_produto < /dev/tty
    if [ -z "$cod_produto" ]; then
        echo -e "  ${VERMELHO}Código obrigatório.${RESET}"; sleep 2; return
    fi

  # Procurar produto no catálogo
    local linha_produto
    linha_produto=$(grep "^${cod_produto};" "$BASE/produtos/produtos.csv" 2>/dev/null)
    if [ -z "$linha_produto" ]; then
        echo -e "  ${VERMELHO}Produto '$cod_produto' não encontrado.${RESET}"; sleep 2; return
    fi

    local nome_produto preco desconto_cartao
    nome_produto=$(echo "$linha_produto"    | cut -d';' -f2)
    preco=$(echo "$linha_produto"           | cut -d';' -f4)
    desconto_cartao=$(echo "$linha_produto" | cut -d';' -f5)

  # Verificar stock
    local stock_atual
    stock_atual=$(grep "^${cod_produto};" "$BASE/stock/stock.csv" 2>/dev/null | cut -d';' -f2)
    stock_atual="${stock_atual:-0}"

    if [ "$stock_atual" -le 0 ] 2>/dev/null; then
        echo -e "  ${VERMELHO}Produto sem stock disponível.${RESET}"; sleep 2; return
    fi

    echo -e "  Produto:  ${NEGRITO}${nome_produto}${RESET}"
    echo -e "  Preço:    KZ ${preco}"
    echo -e "  Stock:    ${stock_atual} unidades"
    echo ""

    while true; do
        read -rp "  Quantidade: " quantidade < /dev/tty
        [[ "$quantidade" =~ ^[0-9]+$ ]] && [ "$quantidade" -gt 0 ] \
            && [ "$quantidade" -le "$stock_atual" ] && break
        echo -e "  ${VERMELHO}Quantidade inválida (máx: ${stock_atual}).${RESET}"
    done


# Aplicar desconto / pagamento com cartão
local desconto=0
local id_cartao_cliente=""
local usar_cartao=0
local subtotal=$(( preco * quantidade ))

read -rp "  Cliente usa cartão? (s/N): " usa_cartao < /dev/tty

if [[ "$usa_cartao" =~ ^[sS]$ ]]; then
    usar_cartao=1

    read -rp "  Quem está fazendo a compra (ID do cartão)? " id_cartao_cliente < /dev/tty

    if [ -z "$id_cartao_cliente" ]; then
        echo -e "  ${VERMELHO}ID do cartão obrigatório.${RESET}"
        sleep 2
        return
    fi

  # Delega ao fase06: confirma existência do cartão, calcula o total
  # com desconto (awk, não bc) e valida o saldo. Mensagens de erro
  # próprias já são impressas por cartao_preparar_venda.
    if ! cartao_preparar_venda "$id_cartao_cliente" "$subtotal" "$desconto_cartao"; then
        sleep 2
        return
    fi

    desconto="$desconto_cartao"
fi


  # Calcular total
    local total
    if [ "$usar_cartao" -eq 1 ]; then
        total="$CARTAO_VENDA_TOTAL"
    else
        total=$(( preco * quantidade ))
    fi

    separador
    echo -e "  ${NEGRITO}Resumo da venda:${RESET}"
    echo -e "  Produto:   ${nome_produto}"
    echo -e "  Quantidade: ${quantidade}"
    echo -e "  Preço unit: KZ ${preco}"
    echo -e "  Desconto:   ${desconto}%"
    echo -e "  ${NEGRITO}Total:     KZ ${total}${RESET}"
    separador

    read -rp "  Confirmar venda? (s/N): " conf < /dev/tty
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    local id_venda data hora
    id_venda=$(_proximo_id_venda)
    data=$(date '+%Y-%m-%d')
    hora=$(date '+%H:%M:%S')


# Preparar dados do cliente
local id_cliente_final=""
local nome_cliente_final=""

if [ "$usar_cartao" -eq 1 ]; then
    id_cliente_final="$CARTAO_VENDA_ID"
    nome_cliente_final="$CARTAO_VENDA_NOME"
fi


# Registar venda (nova estrutura)
echo "$data;$hora;$id_caixa;$OPERADOR_USERNAME;$nome_produto;$total;$desconto;$id_cliente_final;$nome_cliente_final" \
    >> /opt/catolica_market/vendas/vendas.csv


# Debitar saldo do cliente se pagamento por cartão
# (delega ao fase06: actualiza clientes.csv e regista o movimento
#  em movimentos_cartao.csv, ligado a este id_venda)
if [ "$usar_cartao" -eq 1 ]; then
    cartao_finalizar_venda "$id_venda"
fi


    # Actualizar stock
    local novo_stock=$(( stock_atual - quantidade ))
    local tmp
    tmp=$(mktemp)
    while IFS=';' read -r cod qtd loc; do
        if [ "$cod" = "$cod_produto" ]; then
            echo "$cod;$novo_stock;$loc"
        else
            echo "$cod;$qtd;$loc"
        fi
    done < "$BASE/stock/stock.csv" > "$tmp"
    mv "$tmp" "$BASE/stock/stock.csv"

    log_acao "VENDA" "ID:$id_venda Caixa:$id_caixa Produto:$nome_produto Qtd:$quantidade Total:$total"

    echo -e "\n  ${VERDE}[OK]${RESET} Venda ${NEGRITO}${id_venda}${RESET} registada!"
    echo -e "  Stock actualizado: ${stock_atual} → ${CIANO}${novo_stock}${RESET} unidades"
    sleep 2
}


## DEPRECADO: substituído por _cartao_cadastrar_cliente (fase06).
## Gerava IDs CT### incompatíveis com os C### do fase06, na mesma
## clientes.csv. Mantido apenas por referência; já não é chamado
## pelo menu_caixas.
_registar_cliente() {
    cabecalho
    echo -e "  ${NEGRITO}CLIENTES | REGISTAR CLIENTE${RESET}"
    separador

    local id_cartao
    id_cartao=$(_proximo_id_cliente)

    local nome saldo filial num_cartao

    read -rp "  Nome do cliente: " nome < /dev/tty

    if [ -z "$nome" ]; then
        echo -e "  ${VERMELHO}Nome obrigatório.${RESET}"
        sleep 2
        return
    fi

    read -rp "  Número do cartão físico: " num_cartao < /dev/tty

    if [ -z "$num_cartao" ]; then
        echo -e "  ${VERMELHO}Número do cartão obrigatório.${RESET}"
        sleep 2
        return
    fi

    while true; do
        read -rp "  Saldo inicial: " saldo < /dev/tty

        if [[ "$saldo" =~ ^[0-9]+([.][0-9]+)?$ ]]; then
            break
        fi

        echo -e "  ${VERMELHO}Saldo inválido.${RESET}"
    done

    read -rp "  Filial de origem: " filial < /dev/tty

    if [ -z "$filial" ]; then
        echo -e "  ${VERMELHO}Filial obrigatória.${RESET}"
        sleep 2
        return
    fi

    separador
    echo -e "  ID Cartão: ${CIANO}${id_cartao}${RESET}"
    echo -e "  Nome:      ${nome}"
    echo -e "  Saldo:     KZ ${saldo}"
    echo -e "  Filial:    ${filial}"
    separador

    read -rp "  Confirmar registo? (s/N): " conf < /dev/tty

    [[ ! "$conf" =~ ^[sS]$ ]] && {
        echo -e "  ${AMARELO}Cancelado.${RESET}"
        sleep 1
        return
    }

    echo "${id_cartao};${num_cartao};${nome};${saldo};$(date '+%Y-%m-%d');${filial}" >> "$CLIENTES_FILE"

	# Sincronizar automaticamente com a outra filial
	sincronizar_cliente "$id_cartao"


    log_acao "REGISTAR_CLIENTE" \
        "Cartao:$id_cartao Nome:$nome Saldo:$saldo Filial:$filial"

    echo -e "\n  ${VERDE}[OK]${RESET} Cliente registado com sucesso!"
    echo -e "  Cartão atribuído: ${CIANO}${id_cartao}${RESET}"

    sleep 2
}


## DEPRECADO: substituído por _cartao_listar_clientes (fase06).
## Mantido apenas por referência; já não é chamado pelo menu_caixas.
_listar_clientes() {
    cabecalho
    echo -e "  ${NEGRITO}CLIENTES | LISTAGEM${RESET}"
    separador

    if [ ! -f "$CLIENTES_FILE" ]; then
        echo -e "  ${AMARELO}Nenhum cliente registado.${RESET}"
        echo -e "\n  Prima Enter..."
        read -r < /dev/tty
        return
    fi

    echo "  Quer listar clientes registados:"
    echo "  1) Na central"
    echo "  2) Nas filiais"
    echo "  3) Todos"
    separador

    read -rp "  Opção: " opcao < /dev/tty

    printf "\n"
    printf "  %-10s %-30s %-12s %-20s\n" \
        "CARTÃO" "NOME" "SALDO" "FILIAL"

    separador

    local total=0

    while IFS=';' read -r id num_cartao nome saldo data_reg filial; do

        [ "$id" = "ID_CARTAO" ] && continue

        case "$opcao" in

            1)
                [ "$filial" != "Luanda" ] && continue
                ;;

            2)
                [ "$filial" = "Luanda" ] && continue
                ;;

            3)
                ;;
                
            *)
                echo -e "  ${VERMELHO}Opção inválida.${RESET}"
                sleep 2
                return
                ;;
        esac

        printf "  %-10s %-30s %-12s %-20s\n" \
            "$id" "${nome:0:30}" "KZ $saldo" "${filial:0:20}"

        total=$((total + 1))

    done < "$CLIENTES_FILE"

    separador
    echo -e "  Total de clientes: ${CIANO}${total}${RESET}"

    echo -e "\n  Prima Enter..."
    read -r < /dev/tty
}


_historico_caixa() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | HISTÓRICO${RESET}"
    separador

    read -rp "  ID da caixa (Enter para ver a sua): " id_pesquisa < /dev/tty
    if [ -z "$id_pesquisa" ]; then
        id_pesquisa=$(_id_caixa_aberta)
        if [ -z "$id_pesquisa" ]; then
            echo -e "  ${VERMELHO}Não tem caixa aberta. Introduza um ID.${RESET}"; sleep 2; return
        fi
    fi

    local linha_caixa
    linha_caixa=$(grep "^${id_pesquisa};" "$CAIXAS_FILE" 2>/dev/null)
    if [ -z "$linha_caixa" ]; then
        echo -e "  ${VERMELHO}Caixa '$id_pesquisa' não encontrada.${RESET}"; sleep 2; return
    fi

    local operador data_ab hora_ab data_fe hora_fe total estado
    operador=$(echo "$linha_caixa" | cut -d';' -f2)
    data_ab=$(echo "$linha_caixa"  | cut -d';' -f3)
    hora_ab=$(echo "$linha_caixa"  | cut -d';' -f4)
    data_fe=$(echo "$linha_caixa"  | cut -d';' -f5)
    hora_fe=$(echo "$linha_caixa"  | cut -d';' -f6)
    total=$(echo "$linha_caixa"    | cut -d';' -f7)
    estado=$(echo "$linha_caixa"   | cut -d';' -f8)

    echo ""
    echo -e "  Caixa:     ${CIANO}${id_pesquisa}${RESET}  |  Estado: ${NEGRITO}${estado}${RESET}"
    echo -e "  Operador:  ${operador}"
    echo -e "  Abertura:  ${data_ab} ${hora_ab}"
    [ -n "$data_fe" ] && echo -e "  Fecho:     ${data_fe} ${hora_fe}"
    echo -e "  Total:     ${VERDE}KZ ${total}${RESET}"
    separador
    echo -e "  ${NEGRITO}Vendas registadas:${RESET}\n"

    local count=0
	printf "  %-6s %-10s %-20s %-20s %-15s %-10s %-8s %-10s\n" \
	"CAIXA" "HORA" "PRODUTO" "CLIENTE" "ID_CLIENTE" "OPERADOR" "DESC" "TOTAL"
    separador

while IFS=';' read -r data hora id_c op produto total desc id_cliente nome_cliente; do
    if [ "$id_c" = "$id_pesquisa" ]; then
        printf "  %-6s %-10s %-20s %-20s %-15s %-10s %-8s %-10s\n" \
        "$id_c" \
        "$hora" \
        "${produto:0:20}" \
        "${nome_cliente:0:20}" \
        "${id_cliente:--}" \
        "$op" \
        "${desc}%" \
        "KZ $total"

        count=$(( count + 1 ))
    fi
done < <(tail -n +2 "$VENDAS_FILE" 2>/dev/null)

    [ "$count" -eq 0 ] && echo -e "  ${AMARELO}Nenhuma venda registada nesta caixa.${RESET}"
    separador
    echo -e "  Total de transacções: ${CIANO}${count}${RESET}"
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

_relatorio_dia() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | RELATÓRIO DO DIA${RESET}"
    separador

    local hoje
    hoje=$(date '+%Y-%m-%d')
    echo -e "  Data: ${CIANO}${hoje}${RESET}\n"

    printf "  ┌──────┬──────────────────────┬────────────┬────────────┬──────────┬────────────┐\n"
    printf "  │ %-4s │ %-20s │ %-10s │ %-10s │ %-8s │ %-10s │\n" \
        "CX" "OPERADOR" "ABERTURA" "FECHO" "VENDAS" "TOTAL"
    printf "  ├──────┼──────────────────────┼────────────┼────────────┼──────────┼────────────┤\n"

    local total_geral=0 caixas_hoje=0

    while IFS=';' read -r id op dab hab dfe hfe tot est; do
        if [ "$dab" = "$hoje" ]; then
            local num_vendas
            num_vendas=$(grep -c ";${id};" "$VENDAS_FILE" 2>/dev/null || echo 0)
            printf "  │ %-4s │ %-20s │ %-10s │ %-10s │ %8s │ %10s │\n" \
                "$id" "${op:0:20}" "$hab" "${hfe:--}" "$num_vendas" "KZ $tot"
            total_geral=$(echo "$total_geral + $tot" | bc 2>/dev/null || echo "$total_geral")
            caixas_hoje=$(( caixas_hoje + 1 ))
        fi
    done < <(tail -n +2 "$CAIXAS_FILE" 2>/dev/null)

    printf "  └──────┴──────────────────────┴────────────┴────────────┴──────────┴────────────┘\n"

    if [ "$caixas_hoje" -eq 0 ]; then
        echo -e "\n  ${AMARELO}Nenhuma caixa aberta hoje.${RESET}"
    else
        echo -e "\n  Caixas abertas hoje: ${CIANO}${caixas_hoje}${RESET}"
        echo -e "  ${NEGRITO}Total geral do dia: ${VERDE}KZ ${total_geral}${RESET}"
    fi

    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

# ============================================================
# MENU — chamado pelo catolica_market.sh
# ============================================================
menu_caixas() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}CAIXAS & OPERADORES${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"

        # Mostrar estado da caixa do operador
        local id_aberta
        id_aberta=$(_id_caixa_aberta)
        if [ -n "$id_aberta" ]; then
            echo -e "  Caixa activa: ${VERDE}${id_aberta}${RESET}"
        else
            echo -e "  Caixa activa: ${VERMELHO}Nenhuma${RESET}"
        fi

        separador
        echo "  1) Abrir caixa"
        echo "  2) Fechar caixa"
        echo "  3) Registar venda"
        echo "  4) Histórico de caixa"
        echo "  5) Relatório do dia"
        echo "  6) Registar cliente (cartão)"
        echo "  7) Listar clientes (cartão)"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _abrir_caixa ;;
            2) _fechar_caixa ;;
            3) _registar_venda ;;
            4) _historico_caixa ;;
            5) _relatorio_dia ;;
            6) _cartao_cadastrar_cliente ;;
            7) _cartao_listar_clientes ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
