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
        echo "ID_VENDA;ID_CAIXA;OPERADOR;DATA;HORA;COD_PRODUTO;NOME_PRODUTO;QUANTIDADE;PRECO_UNIT;DESCONTO;TOTAL;ID_CLIENTE;NOME_CLIENTE" \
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
    while IFS=';' read -r id_v id_c op data hora cod nome qtd preco desc tot id_cliente nome_cliente; do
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

#
# _registar_venda — Checkout unificado
#
# Leitura por QR Code (webcam + zbarcam) como método principal;
# digitação manual do código como fallback (câmara indisponível,
# QR ilegível, ou produto sem etiqueta). Ambos alimentam o MESMO
# carrinho. Cartão de cliente aplicado por produto ao finalizar.
#
_registar_venda() {
    cabecalho
    echo -e "  ${NEGRITO}CAIXAS | REGISTAR VENDA${RESET}"
    separador

    local id_caixa
    id_caixa=$(_id_caixa_aberta)
    if [ -z "$id_caixa" ]; then
        echo -e "  ${VERMELHO}Não tem caixa aberta. Abra uma caixa primeiro.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    if [ ! -f "$BASE/produtos/produtos.csv" ]; then
        echo -e "  ${VERMELHO}Catálogo de produtos não disponível.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    local -a C_COD=() C_QTD=() C_NOME=() C_PRECO=() C_DESCONTO=()

    local qr_disponivel=0 qr_pipe="" zbar_pid=""
    if command -v zbarcam &>/dev/null; then
        qr_pipe=$(mktemp -u /tmp/qr_pipe.XXXXXX)
        if mkfifo "$qr_pipe" 2>/dev/null; then
            zbarcam --raw --prescale=640x480 -Sdisable -Sqrcode.enable \
                > "$qr_pipe" 2>/dev/null &
            zbar_pid=$!
            exec 3< "$qr_pipe"
            qr_disponivel=1
        fi
    fi

    trap '
        [ -n "$zbar_pid" ] && kill "$zbar_pid" 2>/dev/null
        [ "$qr_disponivel" -eq 1 ] && exec 3<&- 2>/dev/null
        [ -n "$qr_pipe" ] && rm -f "$qr_pipe"
    ' RETURN

    local ultimo_codigo_cam="" ultimo_ts_cam=0
    local -r DEBOUNCE_SEGUNDOS=3

    _mostrar_carrinho_venda() {
        cabecalho
        echo -e "  ${NEGRITO}CAIXAS | REGISTAR VENDA${RESET}  |  Caixa: ${CIANO}${id_caixa}${RESET}"
        separador
        if [ ${#C_COD[@]} -eq 0 ]; then
            echo -e "  ${AMARELO}Carrinho vazio.${RESET}"
        else
            printf "  %-6s %-25s %6s %10s %10s\n" "COD" "PRODUTO" "QTD" "PRECO" "SUBTOTAL"
            local i total_geral=0
            for i in "${!C_COD[@]}"; do
                local sub
                sub=$(LC_ALL=C awk -v p="${C_PRECO[i]}" -v q="${C_QTD[i]}" 'BEGIN { printf "%.2f", p * q }')
                printf "  %-6s %-25s %6s %10s %10s\n" \
                    "${C_COD[i]}" "${C_NOME[i]:0:25}" "${C_QTD[i]}" "KZ ${C_PRECO[i]}" "KZ ${sub}"
                total_geral=$(LC_ALL=C awk -v a="$total_geral" -v b="$sub" 'BEGIN { printf "%.2f", a + b }')
            done
            separador
            echo -e "  ${NEGRITO}TOTAL: KZ ${total_geral}${RESET}"
        fi
        separador
        if [ "$qr_disponivel" -eq 1 ]; then
            echo -e "  Aponte o QR do produto para a câmara, ${NEGRITO}ou${RESET} digite o código e prima Enter."
        else
            echo -e "  ${AMARELO}[zbarcam indisponível — modo manual]${RESET}\n  Digite o código do produto (${NEGRITO}FIM${RESET} para fechar a compra. (Ctrl+C cancela)):"
        fi
    }

    _mostrar_carrinho_venda

    while true; do
        local codigo="" origem=""

        if [ "$qr_disponivel" -eq 1 ]; then
            if read -t 1 -r codigo <&3; then
                origem="camera"
            fi
        fi

        if [ -z "$codigo" ]; then
            if read -t 0.5 -r codigo < /dev/tty; then
                [ -n "$codigo" ] && origem="manual"
            fi
        fi

        [ -z "$codigo" ] && continue

        if [ "${codigo^^}" == "FIM" ]; then
            break
        fi

        if [ "$origem" == "camera" ]; then
            local agora=$(date +%s)
            if [ "$codigo" == "$ultimo_codigo_cam" ] \
                && [ $(( agora - ultimo_ts_cam )) -lt "$DEBOUNCE_SEGUNDOS" ]; then
                continue
            fi
            ultimo_codigo_cam="$codigo"
            ultimo_ts_cam="$agora"
        fi

        local linha_produto
        linha_produto=$(grep "^${codigo};" "$BASE/produtos/produtos.csv" 2>/dev/null)
        if [ -z "$linha_produto" ]; then
            _mostrar_carrinho_venda
            echo -e "  ${VERMELHO}AVISO: código '$codigo' não encontrado.${RESET}"
            sleep 1
            continue
        fi

        local nome preco desconto_cartao
        nome=$(echo "$linha_produto"            | cut -d';' -f2)
        preco=$(echo "$linha_produto"           | cut -d';' -f4)
        desconto_cartao=$(echo "$linha_produto" | cut -d';' -f5)

        local ja_no_carrinho=0 i
        for i in "${!C_COD[@]}"; do
            [ "${C_COD[i]}" == "$codigo" ] && ja_no_carrinho=$(( ja_no_carrinho + C_QTD[i] ))
        done

        local stock_atual
        stock_atual=$(obter_stock_atual "$codigo")

        local quantidade=1
        if [ "$origem" == "manual" ]; then
            while true; do
                read -rp "  Quantidade de '${nome}': " quantidade < /dev/tty
                [[ "$quantidade" =~ ^[0-9]+$ ]] && [ "$quantidade" -gt 0 ] \
                    && [ $(( ja_no_carrinho + quantidade )) -le "$stock_atual" ] && break
                echo -e "  ${VERMELHO}Quantidade inválida (disponível: $(( stock_atual - ja_no_carrinho ))).${RESET}"
            done
        else
            if [ $(( ja_no_carrinho + quantidade )) -gt "$stock_atual" ]; then
                _mostrar_carrinho_venda
                echo -e "  ${VERMELHO}AVISO: stock insuficiente para '${nome}'.${RESET}"
                sleep 1
                continue
            fi
        fi

        C_COD+=("$codigo"); C_QTD+=("$quantidade"); C_NOME+=("$nome")
        C_PRECO+=("$preco"); C_DESCONTO+=("$desconto_cartao")

        _mostrar_carrinho_venda
    done

    if [ "$qr_disponivel" -eq 1 ]; then
        kill "$zbar_pid" 2>/dev/null
        exec 3<&-
        qr_disponivel=0
    fi

    if [ ${#C_COD[@]} -eq 0 ]; then
        cabecalho
        echo -e "  ${AMARELO}Carrinho vazio. Nenhuma venda registada.${RESET}"
        sleep 2
        return
    fi

    while true; do
        _mostrar_carrinho_venda
        echo -e "  ${NEGRITO}Deseja modificar o carrinho?${RESET}"
        echo    "  1) Adicionar produto"
        echo    "  2) Remover produto"
        echo    "  3) Alterar quantidade"
        echo    "  4) Confirmar e finalizar"
        echo -n "  Opção: "
        read -r opcao < /dev/tty

        case $opcao in
            1)
                echo -n "  Código do produto: "
                read -r cod_add < /dev/tty
                if [ -z "$cod_add" ]; then
                    echo -e "  ${VERMELHO}Código inválido.${RESET}"
                    sleep 1
                    continue
                fi
                
                linha_produto=$(grep "^${cod_add};" "$BASE/produtos/produtos.csv" 2>/dev/null)
                if [ -z "$linha_produto" ]; then
                    echo -e "  ${VERMELHO}Produto não encontrado.${RESET}"
                    sleep 1
                    continue
                fi
                
                nome=$(echo "$linha_produto" | cut -d';' -f2)
                preco=$(echo "$linha_produto" | cut -d';' -f4)
                desconto_cartao=$(echo "$linha_produto" | cut -d';' -f5)
                
                ja_no_carrinho=0
                for i in "${!C_COD[@]}"; do
                    [ "${C_COD[i]}" == "$cod_add" ] && ja_no_carrinho=$(( ja_no_carrinho + C_QTD[i] ))
                done
                
                stock_atual=$(obter_stock_atual "$cod_add")
                while true; do
                    echo -n "  Quantidade: "
                    read -r qtd_add < /dev/tty
                    [[ "$qtd_add" =~ ^[0-9]+$ ]] && [ "$qtd_add" -gt 0 ] \
                        && [ $(( ja_no_carrinho + qtd_add )) -le "$stock_atual" ] && break
                    echo -e "  ${VERMELHO}Quantidade inválida (disponível: $(( stock_atual - ja_no_carrinho ))).${RESET}"
                done
                
                C_COD+=("$cod_add"); C_QTD+=("$qtd_add"); C_NOME+=("$nome")
                C_PRECO+=("$preco"); C_DESCONTO+=("$desconto_cartao")
                ;;
                
            2)
                if [ ${#C_COD[@]} -eq 0 ]; then
                    echo -e "  ${AMARELO}Carrinho vazio.${RESET}"
                    sleep 1
                    continue
                fi
                echo -n "  Código do produto a remover: "
                read -r cod_rem < /dev/tty
                local encontrado=-1
                for i in "${!C_COD[@]}"; do
                    if [ "${C_COD[i]}" == "$cod_rem" ]; then
                        encontrado=$i
                        break
                    fi
                done
                if [ $encontrado -eq -1 ]; then
                    echo -e "  ${VERMELHO}Produto não encontrado no carrinho.${RESET}"
                    sleep 1
                    continue
                fi
                unset 'C_COD[$encontrado]' 'C_QTD[$encontrado]' 'C_NOME[$encontrado]' \
                    'C_PRECO[$encontrado]' 'C_DESCONTO[$encontrado]'
                C_COD=(${C_COD[@]}); C_QTD=(${C_QTD[@]}); C_NOME=(${C_NOME[@]})
                C_PRECO=(${C_PRECO[@]}); C_DESCONTO=(${C_DESCONTO[@]})
                echo -e "  ${VERDE}Produto removido.${RESET}"
                sleep 1
                ;;
                
            3)
                if [ ${#C_COD[@]} -eq 0 ]; then
                    echo -e "  ${AMARELO}Carrinho vazio.${RESET}"
                    sleep 1
                    continue
                fi
                echo -n "  Código do produto: "
                read -r cod_alt < /dev/tty
                local encontrado=-1
                for i in "${!C_COD[@]}"; do
                    if [ "${C_COD[i]}" == "$cod_alt" ]; then
                        encontrado=$i
                        break
                    fi
                done
                if [ $encontrado -eq -1 ]; then
                    echo -e "  ${VERMELHO}Produto não encontrado no carrinho.${RESET}"
                    sleep 1
                    continue
                fi
                
                ja_no_carrinho=0
                for i in "${!C_COD[@]}"; do
                    if [ "${C_COD[i]}" == "$cod_alt" ] && [ $i -ne $encontrado ]; then
                        ja_no_carrinho=$(( ja_no_carrinho + C_QTD[i] ))
                    fi
                done
                
                stock_atual=$(obter_stock_atual "$cod_alt")
                while true; do
                    echo -n "  Nova quantidade: "
                    read -r qtd_alt < /dev/tty
                    [[ "$qtd_alt" =~ ^[0-9]+$ ]] && [ "$qtd_alt" -gt 0 ] \
                        && [ $(( ja_no_carrinho + qtd_alt )) -le "$stock_atual" ] && break
                    echo -e "  ${VERMELHO}Quantidade inválida (disponível: $(( stock_atual - ja_no_carrinho ))).${RESET}"
                done
                C_QTD[$encontrado]=$qtd_alt
                echo -e "  ${VERDE}Quantidade atualizada.${RESET}"
                sleep 1
                ;;
                
            4)
                break
                ;;
                
            *)
                echo -e "  ${VERMELHO}Opção inválida.${RESET}"
                sleep 1
                ;;
        esac
    done

    cabecalho
    echo -e "  ${NEGRITO}RESUMO DA COMPRA${RESET}"
    separador
    local i total_bruto=0
    for i in "${!C_COD[@]}"; do
        local sub
        sub=$(LC_ALL=C awk -v p="${C_PRECO[i]}" -v q="${C_QTD[i]}" 'BEGIN { printf "%.2f", p * q }')
        printf "  %-6s %-25s %6s %10s %10s\n" \
            "${C_COD[i]}" "${C_NOME[i]:0:25}" "${C_QTD[i]}" "KZ ${C_PRECO[i]}" "KZ ${sub}"
        total_bruto=$(LC_ALL=C awk -v a="$total_bruto" -v b="$sub" 'BEGIN { printf "%.2f", a + b }')
    done
    separador
    echo -e "  Total (sem desconto): KZ ${total_bruto}"
    separador

    local usar_cartao=0 id_cartao_cliente=""
    local nome_cliente="" filial_origem=""
    
    while true; do
        read -rp "  Cliente tem cartão? (s/N): " usa_cartao < /dev/tty
        if [[ ! "$usa_cartao" =~ ^[sS]$ ]]; then
            usar_cartao=0
            break
        fi
        
        read -rp "  ID do cartão: " id_cartao_cliente < /dev/tty
        if [ -z "$id_cartao_cliente" ]; then
            echo -e "  ${VERMELHO}ID do cartão obrigatório.${RESET}"
            continue
        fi
        
        local linha_cliente
        linha_cliente=$(grep "^${id_cartao_cliente};" "$BASE/clientes/clientes.csv" 2>/dev/null)
        if [ -z "$linha_cliente" ]; then
            echo -e "  ${VERMELHO}Cartão inválido!${RESET}"
            echo -e "  ${AMARELO}Por favor, verifique o ID do cartão.${RESET}"
            sleep 1
            continue
        fi
        
        nome_cliente=$(echo "$linha_cliente" | cut -d';' -f3)
        filial_origem=$(echo "$linha_cliente" | cut -d';' -f6)
        usar_cartao=1
        
        echo -e "  ${VERDE}Cliente: ${NEGRITO}$nome_cliente${RESET}"
        echo -e "  ${VERDE}Filial de origem: ${NEGRITO}$filial_origem${RESET}"
        sleep 1
        break
    done

    read -rp "  Confirmar venda? (s/N): " conf < /dev/tty
    if [[ ! "$conf" =~ ^[sS]$ ]]; then
        echo -e "  ${AMARELO}Cancelado. Nada foi registado.${RESET}"
        sleep 1
        return
    fi

    local total_geral=0 falhou=0
    local -a IDS_VENDA=()
    local NUMERO_FATURA=""
    
    for i in "${!C_COD[@]}"; do
        local codigo="${C_COD[i]}" qtd="${C_QTD[i]}" nome="${C_NOME[i]}"
        local preco="${C_PRECO[i]}" desconto_cartao="${C_DESCONTO[i]}"
        local subtotal
        subtotal=$(LC_ALL=C awk -v p="$preco" -v q="$qtd" 'BEGIN { printf "%.2f", p * q }')

        local total_item="$subtotal" desconto_aplicado=0
        local id_cliente_final="" nome_cliente_final=""

        if [ "$usar_cartao" -eq 1 ]; then
            if ! cartao_preparar_venda "$id_cartao_cliente" "$subtotal" "$desconto_cartao"; then
                echo -e "  ${VERMELHO}Pagamento falhou em '${nome}'. Restantes itens não processados.${RESET}"
                falhou=1
                break
            fi
            total_item="$CARTAO_VENDA_TOTAL"
            id_cliente_final="$CARTAO_VENDA_ID"
            nome_cliente_final="$nome_cliente"
            desconto_aplicado="$desconto_cartao"
        fi

        local id_venda data hora
        id_venda=$(_proximo_id_venda)
        [ -z "$NUMERO_FATURA" ] && NUMERO_FATURA="FAT-$(date '+%Y%m%d')-${id_venda}"
        data=$(date '+%Y-%m-%d')
        hora=$(date '+%H:%M:%S')

        echo "$id_venda;$id_caixa;$OPERADOR_USERNAME;$data;$hora;$codigo;$nome;$qtd;$preco;$desconto_aplicado;$total_item;$id_cliente_final;$nome_cliente_final" \
            >> "$VENDAS_FILE"

        [ "$usar_cartao" -eq 1 ] && cartao_finalizar_venda "$id_venda"

        if ! debitar_stock "$codigo" "$qtd"; then
            echo -e "  ${AMARELO}AVISO: falha ao debitar stock de '${nome}' (verificar manualmente).${RESET}"
        fi

        _atualizar_total_caixa "$id_caixa" "$total_item"

        log_acao "VENDA" "ID:$id_venda Caixa:$id_caixa Cod:$codigo Produto:$nome Qtd:$qtd Total:$total_item"

        total_geral=$(LC_ALL=C awk -v a="$total_geral" -v b="$total_item" 'BEGIN { printf "%.2f", a + b }')
        IDS_VENDA+=("$id_venda")
    done

    separador
    if [ "$falhou" -eq 1 ]; then
        echo -e "  ${AMARELO}Venda interrompida a meio. Itens já gravados: acima.${RESET}"
    else
        echo -e "  ${VERDE}[OK]${RESET} Venda finalizada! Total: ${NEGRITO}KZ ${total_geral}${RESET}"
        
        local codigos_str=$(IFS='|'; echo "${C_COD[*]}")
        local qtds_str=$(IFS='|'; echo "${C_QTD[*]}")
        local nomes_str=$(IFS='|'; echo "${C_NOME[*]}")
        local precos_str=$(IFS='|'; echo "${C_PRECO[*]}")
        local descontos_str=$(IFS='|'; echo "${C_DESCONTO[*]}")
        
        _gerar_fatura_pdf "$NUMERO_FATURA" "$total_geral" "$usar_cartao" "$nome_cliente" "$id_cartao_cliente" "$filial_origem" "$codigos_str" "$qtds_str" "$nomes_str" "$precos_str" "$descontos_str"
    fi
    sleep 3
}

_gerar_fatura_pdf() {
    local num_fatura="$1"
    local total_geral="$2"
    local usar_cartao="$3"
    local nome_cliente="$4"
    local id_cartao_cliente="$5"
    local filial_origem="$6"
    
    local codigos_str="$7"
    local qtds_str="$8"
    local nomes_str="$9"
    local precos_str="${10}"
    local descontos_str="${11}"
    
    IFS='|' read -ra C_COD <<< "$codigos_str"
    IFS='|' read -ra C_QTD <<< "$qtds_str"
    IFS='|' read -ra C_NOME <<< "$nomes_str"
    IFS='|' read -ra C_PRECO <<< "$precos_str"
    IFS='|' read -ra C_DESCONTO <<< "$descontos_str"
    
    local data_atual=$(date '+%Y-%m-%d %H:%M:%S')
    
    mkdir -p "$BASE/faturas"
    local nome_arquivo="$BASE/faturas/${num_fatura}.pdf"
    
    # Gerar HTML diretamente sem variáveis intermediárias complexas
    {
        echo "<!DOCTYPE html>"
        echo "<html>"
        echo "<head>"
        echo "<meta charset='UTF-8'>"
        echo "<style>"
        echo "body{font-family:Arial,sans-serif;margin:20px;font-size:12px}"
        echo ".header{text-align:center;border-bottom:2px solid #000;padding-bottom:10px}"
        echo ".titulo{font-size:20px;font-weight:bold;color:#2c3e50}"
        echo ".subtitulo{font-size:11px;color:#7f8c8d}"
        echo ".info{margin:10px 0}"
        echo ".info-item{display:inline-block;margin-right:15px;font-size:12px}"
        echo ".tabela{width:100%;border-collapse:collapse;margin:10px 0;font-size:12px}"
        echo ".tabela th{background-color:#34495e;color:#fff;padding:5px;text-align:left}"
        echo ".tabela td{padding:4px;border-bottom:1px solid #ddd}"
        echo ".total{font-size:14px;font-weight:bold;text-align:right;margin-top:10px}"
        echo ".rodape{margin-top:15px;text-align:center;font-size:10px;color:#7f8c8d;border-top:1px solid #ddd;padding-top:5px}"
        echo ".cartao-info{background-color:#ecf0f1;padding:6px;border-radius:3px;margin:5px 0;font-size:12px}"
        echo "</style>"
        echo "</head>"
        echo "<body>"
        echo "<div class='header'>"
        echo "<div class='titulo'>CATÓLICA MARKET</div>"
        echo "<div class='subtitulo'>Av. Principal, nº 123 - Luanda, Angola</div>"
        echo "<div class='subtitulo'>Tel: +244 938 708 815 | NIF: 123456789</div>"
        echo "</div>"
        echo "<div class='info'>"
        echo "<span class='info-item'><strong>Fatura:</strong> $num_fatura</span>"
        echo "<span class='info-item'><strong>Data:</strong> $data_atual</span>"
        echo "<span class='info-item'><strong>Caixa:</strong> $id_caixa</span>"
        echo "<span class='info-item'><strong>Operador:</strong> $OPERADOR_USERNAME</span>"
        
        if [ "$usar_cartao" -eq 1 ] && [ -n "$nome_cliente" ]; then
            echo "<span class='info-item'><strong>Cliente:</strong> $nome_cliente</span>"
            echo "<span class='info-item'><strong>Filial:</strong> $filial_origem</span>"
        fi
        
        echo "</div>"
        echo "<table class='tabela'>"
        echo "<thead><tr><th>#</th><th>Código</th><th>Produto</th><th>Qtd</th><th>Preço Unit.</th><th>Subtotal</th></tr></thead>"
        echo "<tbody>"
        
        local contador=1 total=0
        local num_items=${#C_COD[@]}
        for ((i=0; i<num_items; i++)); do
            local sub
            sub=$(LC_ALL=C awk -v p="${C_PRECO[i]}" -v q="${C_QTD[i]}" 'BEGIN { printf "%.2f", p * q }')
            total=$(LC_ALL=C awk -v a="$total" -v b="$sub" 'BEGIN { printf "%.2f", a + b }')
            
            echo "<tr><td>$contador</td><td>${C_COD[i]}</td><td>${C_NOME[i]}</td><td>${C_QTD[i]}</td><td>KZ ${C_PRECO[i]}</td><td>KZ $sub</td></tr>"
            contador=$((contador + 1))
        done
        
        if [ "$usar_cartao" -eq 1 ] && [ ${#C_DESCONTO[@]} -gt 0 ]; then
            local desconto_total
            desconto_total=$(LC_ALL=C awk -v t="$total" -v d="${C_DESCONTO[0]}" 'BEGIN { printf "%.2f", t * d / 100 }')
            total=$(LC_ALL=C awk -v t="$total" -v d="${C_DESCONTO[0]}" 'BEGIN { printf "%.2f", t - (t * d / 100) }')
            echo "<tr style='background-color:#ecf0f1;'><td colspan='5' style='text-align:right;'><strong>Desconto Cartão (${C_DESCONTO[0]}%):</strong></td><td><strong>KZ $desconto_total</strong></td></tr>"
        fi
        
        echo "</tbody></table>"
        echo "<div class='total'>TOTAL: KZ $total</div>"
        
        if [ "$usar_cartao" -eq 1 ]; then
            echo "<div class='cartao-info'>"
            echo "<strong>Pagamento com Cartão</strong><br>"
            echo "Cliente: $nome_cliente<br>"
            echo "Cartão: $id_cartao_cliente<br>"
            echo "Filial de Origem: $filial_origem"
            echo "</div>"
        fi
        
        echo "<div class='rodape'>"
        echo "<p>Obrigado pela sua compra! Volte sempre à Católica Market.</p>"
        echo "<p>📍 Av. Principal, nº 123 - Luanda, Angola | 📞 +244 938 708 815</p>"
        echo "</div>"
        echo "</body></html>"
    } > "/tmp/fatura_${num_fatura}.html"
    
    local html_arquivo="/tmp/fatura_${num_fatura}.html"
    
    # Tentar gerar PDF com wkhtmltopdf (mais rápido com opções otimizadas)
    if command -v wkhtmltopdf &>/dev/null; then
        wkhtmltopdf --disable-smart-shrinking --dpi 96 -q "$html_arquivo" "$nome_arquivo" 2>/dev/null &
        local pid=$!
        
        # Aguardar no máximo 3 segundos
        local timeout=3
        while [ $timeout -gt 0 ] && kill -0 $pid 2>/dev/null; do
            sleep 0.5
            timeout=$((timeout - 1))
        done
        
        # Se ainda estiver rodando, matar o processo
        if kill -0 $pid 2>/dev/null; then
            kill $pid 2>/dev/null
            wait $pid 2>/dev/null
            echo -e "  ${AMARELO}AVISO: Tempo excedido gerando PDF.${RESET}"
        fi
        
        if [ -f "$nome_arquivo" ] && [ -s "$nome_arquivo" ]; then
            rm -f "$html_arquivo"
            echo -e "  ${VERDE}Fatura gerada: ${num_fatura}.pdf${RESET}"
            return 0
        fi
    fi
    
    # Fallback: usar html2pdf se disponível
    if command -v html2pdf &>/dev/null; then
        html2pdf -q "$html_arquivo" "$nome_arquivo" 2>/dev/null &
        local pid=$!
        local timeout=3
        while [ $timeout -gt 0 ] && kill -0 $pid 2>/dev/null; do
            sleep 0.5
            timeout=$((timeout - 1))
        done
        if kill -0 $pid 2>/dev/null; then
            kill $pid 2>/dev/null
            wait $pid 2>/dev/null
        fi
        
        if [ -f "$nome_arquivo" ] && [ -s "$nome_arquivo" ]; then
            rm -f "$html_arquivo"
            echo -e "  ${VERDE}Fatura gerada: ${num_fatura}.pdf${RESET}"
            return 0
        fi
    fi
    
    # Fallback final: manter como HTML
    mv "$html_arquivo" "${nome_arquivo%.pdf}.html"
    echo -e "  ${AMARELO}AVISO: Não foi possível gerar PDF. Fatura salva como HTML.${RESET}"
    return 1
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

_atualizar_total_caixa() {
    local id_caixa="$1"
    local valor_venda="$2"
    
    # Calcular o novo total
    local linha_caixa
    linha_caixa=$(grep "^${id_caixa};" "$CAIXAS_FILE" 2>/dev/null)
    if [ -z "$linha_caixa" ]; then
        return 1
    fi
    
    local total_atual
    total_atual=$(echo "$linha_caixa" | cut -d';' -f7)
    local novo_total
    novo_total=$(LC_ALL=C awk -v a="$total_atual" -v b="$valor_venda" 'BEGIN { printf "%.2f", a + b }')
    
    # Atualizar o arquivo
    local temp_file=$(mktemp)
    while IFS=';' read -r id operador data_ab hora_ab data_fe hora_fe total estado; do
        if [ "$id" = "$id_caixa" ]; then
            echo "$id;$operador;$data_ab;$hora_ab;$data_fe;$hora_fe;$novo_total;$estado" >> "$temp_file"
        else
            echo "$id;$operador;$data_ab;$hora_ab;$data_fe;$hora_fe;$total;$estado" >> "$temp_file"
        fi
    done < "$CAIXAS_FILE"
    
    mv "$temp_file" "$CAIXAS_FILE"
    return 0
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

    local operador data_ab hora_ab data_fe hora_fe total_guardado estado
    operador=$(echo "$linha_caixa" | cut -d';' -f2)
    data_ab=$(echo "$linha_caixa"  | cut -d';' -f3)
    hora_ab=$(echo "$linha_caixa"  | cut -d';' -f4)
    data_fe=$(echo "$linha_caixa"  | cut -d';' -f5)
    hora_fe=$(echo "$linha_caixa"  | cut -d';' -f6)
    total_guardado=$(echo "$linha_caixa"    | cut -d';' -f7)
    estado=$(echo "$linha_caixa"   | cut -d';' -f8)

    # Calcular o total real das vendas
    local total_real=0
    while IFS=';' read -r id_venda id_c operador_venda data_venda hora_venda cod produto qtd preco desc total_venda id_cliente nome_cliente; do
        if [ "$id_c" = "$id_pesquisa" ]; then
            total_real=$(LC_ALL=C awk -v a="$total_real" -v b="$total_venda" 'BEGIN { printf "%.2f", a + b }')
        fi
    done < <(tail -n +2 "$VENDAS_FILE" 2>/dev/null)

    # Se não houver vendas, usar o valor guardado
    [ -z "$total_real" ] && total_real="$total_guardado"

    echo ""
    echo -e "  Caixa:     ${CIANO}${id_pesquisa}${RESET}  |  Estado: ${NEGRITO}${estado}${RESET}"
    echo -e "  Operador:  ${operador}"
    echo -e "  Abertura:  ${data_ab} ${hora_ab}"
    [ -n "$data_fe" ] && echo -e "  Fecho:     ${data_fe} ${hora_fe}"
    echo -e "  Total:     ${VERDE}KZ ${total_real}${RESET}"
    separador
    echo -e "  ${NEGRITO}Vendas registadas:${RESET}\n"

    local count=0
    printf "  %-6s %-8s %-6s %-20s %-6s %-10s %-15s %-8s %-10s\n" \
        "CAIXA" "HORA" "COD" "PRODUTO" "QTD" "OPERADOR" "CLIENTE" "DESC" "TOTAL"
    separador

    while IFS=';' read -r id_venda id_c operador_venda data_venda hora_venda cod produto qtd preco desc total_venda id_cliente nome_cliente; do
        if [ "$id_c" = "$id_pesquisa" ]; then
            local nome_exibicao="${nome_cliente:--}"
            [ "$nome_exibicao" = "-" ] && nome_exibicao="-"
            
            printf "  %-6s %-8s %-6s %-20s %-6s %-10s %-15s %-8s %-10s\n" \
                "$id_c" \
                "$hora_venda" \
                "$cod" \
                "${produto:0:20}" \
                "$qtd" \
                "$operador_venda" \
                "$nome_exibicao" \
                "${desc}%" \
                "KZ $total_venda"

            count=$(( count + 1 ))
        fi
    done < <(tail -n +2 "$VENDAS_FILE" 2>/dev/null)

    [ "$count" -eq 0 ] && echo -e "  ${AMARELO}Nenhuma venda registada nesta caixa.${RESET}"
    separador
    echo -e "  Total de transacções: ${CIANO}${count}${RESET}"
    echo -e "  Total em vendas:      ${VERDE}KZ ${total_real}${RESET}"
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
