#!/bin/bash
# ============================================================
# fase06_cartao.sh - Catolica Market
# Fase 06: Cartao de Cliente & Saldo Centralizado
# ============================================================

CARTAO_DIR="$BASE/clientes"
CLIENTES_FILE="$CARTAO_DIR/clientes.csv"
MOVIMENTOS_CARTAO_FILE="$CARTAO_DIR/movimentos_cartao.csv"
CARTAO_HEADER="ID_CARTAO;NUM_CARTAO;NOME_CLIENTE;SALDO_KZ;DATA_REGISTO;FILIAL_ORIGEM"
CARTAO_MOV_HEADER="ID_MOV;DATA;HORA;ID_CARTAO;TIPO;VALOR;SALDO_ANTERIOR;SALDO_NOVO;ID_VENDA;FILIAL;OPERADOR"
CARTAO_FILIAL_LOCAL="${CM_FILIAL:-Huambo}"

CARTAO_VENDA_ID=""
CARTAO_VENDA_NOME=""
CARTAO_VENDA_SUBTOTAL=""
CARTAO_VENDA_DESCONTO=""
CARTAO_VENDA_TOTAL=""
CARTAO_VENDA_SALDO_ANTERIOR=""
CARTAO_VENDA_SALDO_NOVO=""

# ============================================================
# FORMATAR VALOR: 210350.10 → 210.350,10 KZ
# LC_ALL=C garante que awk usa ponto como separador decimal
# independentemente do locale do sistema (pt_PT, pt_AO, etc.)
# ============================================================
_cartao_formatar_moeda() {
    LC_ALL=C awk -v n="$1" 'BEGIN {
        # Limpar o valor antes de processar
        gsub(/ KZ/, "", n); gsub(/ /, "", n)
        if (index(n, ",") > 0) {
            gsub(/\./, "", n)
            gsub(/,/, ".", n)
        }
        val = sprintf("%.2f", n + 0)
        split(val, p, ".")
        inteiro = p[1]
        decimal = p[2]
        resultado = ""
        while (length(inteiro) > 3) {
            resultado = "." substr(inteiro, length(inteiro)-2, 3) resultado
            inteiro = substr(inteiro, 1, length(inteiro)-3)
        }
        resultado = inteiro resultado
        printf "%s,%s KZ", resultado, decimal
    }'
}

# ============================================================
# GERAR NÚMERO EAN-13 COM PREFIXO ANGOLA (604)
# ============================================================
_cartao_gerar_ean13() {
    local ultimo seq base12 soma i digito peso resto check
    ultimo=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^C[0-9]+$' | sort -t'C' -k2 -n | tail -1)
    if [ -z "$ultimo" ]; then seq=1
    else seq=$(( 10#${ultimo#C} + 1 )); fi
    base12=$(printf "604%09d" "$seq")
    soma=0
    for (( i=0; i<12; i++ )); do
        digito="${base12:$i:1}"
        # BUG3 FIX: EAN-13 multiplica por 3 as posições ímpares (i=1,3,5…)
        if (( i % 2 == 1 )); then soma=$(( soma + digito * 3 ))
        else soma=$(( soma + digito )); fi
    done
    resto=$(( soma % 10 ))
    [ "$resto" -eq 0 ] && check=0 || check=$(( 10 - resto ))
    echo "${base12}${check}"
}

# ============================================================
# SETUP INICIAL
# ============================================================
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
        echo "C001;6040000000018;Maria da Assuncao;10000.00;2024-01-10;Luanda" >> "$CLIENTES_FILE"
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
    # BUG2 FIX: process substitution evita subshell do pipe; "local num" declarado fora
    local num
    while IFS=';' read -r f1 f2 f3 f4 f5 f6; do
        [ -z "$f1" ] && continue
        if [ -n "$f6" ]; then
            echo "$f1;$f2;$f3;$f4;$f5;$f6"
        else
            num=$(printf "604%09d" "$(echo "${f1#C}" | sed 's/^0*//')")
            echo "$f1;${num}0;$f2;${f3:-0.00};$hoje;${f4:-Desconhecida}"
        fi
    done < <(tail -n +2 "$backup" 2>/dev/null) >> "$tmp"
    mv "$tmp" "$CLIENTES_FILE"
    log_acao "MIGRAR_CLIENTES" "CSV migrado para formato com NUM_CARTAO; backup:$backup"
}

_setup_cartao

# ============================================================
# UTILITÁRIOS ARITMÉTICOS
# ============================================================
_cartao_numero_valido() {
    [[ "$1" =~ ^[0-9]+([.][0-9]{1,2})?$ ]]
}

_cartao_formatar_valor() {
    LC_ALL=C awk -v n="$1" 'BEGIN { printf "%.2f", n + 0 }'
}

_cartao_maior_ou_igual() {
    LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { exit !(a+0 >= b+0) }'
}

_cartao_subtrair() {
    LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a+0 - b+0 }'
}

_cartao_somar() {
    LC_ALL=C awk -v a="$1" -v b="$2" 'BEGIN { printf "%.2f", a+0 + b+0 }'
}

_cartao_calcular_total() {
    # BUG6 FIX: LC_ALL=C garante ponto decimal em qualquer locale (pt_AO, pt_PT…)
    LC_ALL=C awk -v s="$1" -v d="$2" 'BEGIN { printf "%.2f", (s+0) * (1 - (d+0)/100) }'
}

# ============================================================
# GESTÃO DE IDs
# ============================================================
_cartao_proximo_id() {
    local ultimo num
    ultimo=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^C[0-9]+$' | sort -t'C' -k2 -n | tail -1)
    if [ -z "$ultimo" ]; then echo "C001"
    else
        num="${ultimo#C}"; num=$(( 10#$num + 1 ))
        printf "C%03d" "$num"
    fi
}

_cartao_proximo_movimento() {
    local ultimo num
    ultimo=$(tail -n +2 "$MOVIMENTOS_CARTAO_FILE" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^M[0-9]+$' | sort -t'M' -k2 -n | tail -1)
    if [ -z "$ultimo" ]; then echo "M001"
    else
        num="${ultimo#M}"; num=$(( 10#$num + 1 ))
        printf "M%03d" "$num"
    fi
}

# ============================================================
# ACESSO AO CSV (1=ID 2=NUM 3=NOME 4=SALDO 5=DATA 6=FILIAL)
# ============================================================
cartao_obter_linha() {
    grep -m1 "^${1};" "$CLIENTES_FILE" 2>/dev/null
}

cartao_existe() {
    [ -n "$(cartao_obter_linha "$1")" ]
}

cartao_obter_saldo() { cartao_obter_linha "$1" | cut -d';' -f4; }
cartao_obter_nome()  { cartao_obter_linha "$1" | cut -d';' -f3; }
cartao_obter_num()   { cartao_obter_linha "$1" | cut -d';' -f2; }

# ============================================================
# PEDIR ID DO CARTÃO COM RETRY (limpa ecrã a cada tentativa)
# ============================================================
_cartao_pedir_id() {
    # Uso: _cartao_pedir_id "titulo_da_funcao"
    # Devolve o ID válido em CARTAO_ID_LIDO ou sai se o user cancelar
    local titulo="$1"
    CARTAO_ID_LIDO=""
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}${titulo}${RESET}"
        separador
        read -rp "  ID do cartao: " CARTAO_ID_LIDO < /dev/tty
        [ -z "$CARTAO_ID_LIDO" ] && {
            echo -e "  ${VERMELHO}ID obrigatorio.${RESET}"; sleep 1; continue
        }
        cartao_existe "$CARTAO_ID_LIDO" && return 0
        echo -e "  ${VERMELHO}Cartao '$CARTAO_ID_LIDO' nao encontrado.${RESET}"
        echo -e "  ${AMARELO}Se for de outra filial, a base pode nao estar sincronizada.${RESET}"
        echo ""
        read -rp "  Tentar novamente? (s/n): " resp < /dev/tty
        [[ "$resp" =~ ^[nN]$ ]] && return 1
    done
}

# ============================================================
# OPERAÇÕES INTERNAS
# ============================================================
_cartao_registar_movimento() {
    local id_cartao="$1" tipo="$2" valor="$3" saldo_ant="$4" saldo_novo="$5" id_venda="$6"
    local id_mov data hora
    id_mov=$(_cartao_proximo_movimento)
    data=$(date '+%Y-%m-%d'); hora=$(date '+%H:%M:%S')
    echo "$id_mov;$data;$hora;$id_cartao;$tipo;$valor;$saldo_ant;$saldo_novo;${id_venda:--};$CARTAO_FILIAL_LOCAL;${OPERADOR_USERNAME:-SISTEMA}" \
        >> "$MOVIMENTOS_CARTAO_FILE"
}

_cartao_actualizar_saldo() {
    local id_cartao="$1" novo_saldo="$2" tmp
    tmp=$(mktemp)
    # BUG1 FIX: escrever o cabeçalho primeiro, depois processar só os dados
    echo "$CARTAO_HEADER" > "$tmp"
    while IFS=';' read -r id num nome saldo data filial; do
        if [ "$id" = "$id_cartao" ]; then echo "$id;$num;$nome;$novo_saldo;$data;$filial"
        else echo "$id;$num;$nome;$saldo;$data;$filial"; fi
    done < <(tail -n +2 "$CLIENTES_FILE") >> "$tmp"
    mv "$tmp" "$CLIENTES_FILE"
}

# ============================================================
# API PÚBLICA — usada pela fase05
# ============================================================
cartao_preparar_venda() {
    local id_cartao="$1" subtotal="$2" desconto="$3"
    CARTAO_VENDA_ID=""; CARTAO_VENDA_NOME=""; CARTAO_VENDA_SUBTOTAL=""
    CARTAO_VENDA_DESCONTO=""; CARTAO_VENDA_TOTAL=""
    CARTAO_VENDA_SALDO_ANTERIOR=""; CARTAO_VENDA_SALDO_NOVO=""

    [ -z "$id_cartao" ] && { echo -e "  ${VERMELHO}ID do cartao obrigatorio.${RESET}"; return 1; }
    if ! cartao_existe "$id_cartao"; then
        echo -e "  ${VERMELHO}Cartao '$id_cartao' nao registado nesta base.${RESET}"
        echo -e "  ${AMARELO}Possivel causa: base nao sincronizada com esta filial.${RESET}"
        return 1
    fi

    local nome saldo total novo_saldo
    nome=$(cartao_obter_nome "$id_cartao")
    saldo=$(_cartao_formatar_valor "$(cartao_obter_saldo "$id_cartao")")
    total=$(_cartao_calcular_total "$subtotal" "$desconto")

    if ! _cartao_maior_ou_igual "$saldo" "$total"; then
        echo -e "  ${VERMELHO}Saldo insuficiente.${RESET}"
        echo -e "  Cliente : $nome"
        echo -e "  Saldo   : $(_cartao_formatar_moeda "$saldo")"
        echo -e "  Total   : $(_cartao_formatar_moeda "$total")"
        return 1
    fi

    novo_saldo=$(_cartao_subtrair "$saldo" "$total")
    CARTAO_VENDA_ID="$id_cartao"; CARTAO_VENDA_NOME="$nome"
    CARTAO_VENDA_SUBTOTAL="$subtotal"; CARTAO_VENDA_DESCONTO="$desconto"
    CARTAO_VENDA_TOTAL="$total"; CARTAO_VENDA_SALDO_ANTERIOR="$saldo"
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
    _cartao_sincronizar_silencioso "$CARTAO_VENDA_ID"
}

# ============================================================
# FUNÇÕES DO MENU
# ============================================================

_cartao_cadastrar_cliente() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | ADERIR CLIENTE${RESET}"
    separador

    local nome
    while true; do
        read -rp "  Nome do cliente: " nome < /dev/tty
        [ -n "$nome" ] && break
        echo -e "  ${VERMELHO}Nome obrigatorio.${RESET}"
    done

    local saldo_inicial
    while true; do
        read -rp "  Saldo inicial (KZ): " saldo_inicial < /dev/tty
        # BUG5 FIX: exigir mínimo de 0.01, consistente com _cartao_carregar_saldo
        _cartao_numero_valido "$saldo_inicial" && _cartao_maior_ou_igual "$saldo_inicial" "0.01" && break
        echo -e "  ${VERMELHO}Valor invalido. Ex: 5000 ou 5000.00${RESET}"
    done
    saldo_inicial=$(_cartao_formatar_valor "$saldo_inicial")

    local filial
    read -rp "  Filial de origem (Enter para $CARTAO_FILIAL_LOCAL): " filial < /dev/tty
    [ -z "$filial" ] && filial="$CARTAO_FILIAL_LOCAL"

    local id_cartao num_cartao data
    id_cartao=$(_cartao_proximo_id)
    num_cartao=$(_cartao_gerar_ean13)
    data=$(date '+%Y-%m-%d')

    echo "$id_cartao;$num_cartao;$nome;$saldo_inicial;$data;$filial" >> "$CLIENTES_FILE"
    _cartao_registar_movimento "$id_cartao" "CARGA_INICIAL" "$saldo_inicial" "0.00" "$saldo_inicial" "-"
    log_acao "CRIAR_CARTAO" "Cartao:$id_cartao Num:$num_cartao Cliente:$nome Saldo:$saldo_inicial Filial:$filial"
    _cartao_sincronizar_silencioso "$id_cartao"

    separador
    echo -e "  ${VERDE}[OK]${RESET} Cartao criado com sucesso."
    echo ""
    printf "  %-20s %s\n" "ID interno:"    "$id_cartao"
    printf "  %-20s %s\n" "Numero cartao:" "$num_cartao"
    printf "  %-20s %s\n" "Cliente:"       "$nome"
    printf "  %-20s %s\n" "Saldo inicial:" "$(_cartao_formatar_moeda "$saldo_inicial")"
    printf "  %-20s %s\n" "Filial:"        "$filial"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

_cartao_listar_clientes() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | CLIENTES REGISTADOS${RESET}"
    separador

    local total
    total=$(tail -n +2 "$CLIENTES_FILE" 2>/dev/null | grep -c '.' || echo 0)
    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum cliente registado.${RESET}"
        echo ""
        read -rp "  Prima Enter para voltar..." _ < /dev/tty
        return
    fi

    # Cabeçalho da tabela
    echo ""
    printf "  ┌──────────┬─────────────────┬──────────────────────────────┬──────────────────┬────────────┬─────────────┐\n"
    printf "  │ %-8s │ %-15s │ %-28s │ %-16s │ %-10s │ %-11s │\n" \
        "ID" "Nº CARTAO" "CLIENTE" "SALDO" "REGISTO" "FILIAL"
    printf "  ├──────────┼─────────────────┼──────────────────────────────┼──────────────────┼────────────┼─────────────┤\n"

    while IFS=';' read -r id num nome saldo data filial; do
        local saldo_fmt
        saldo_fmt=$(_cartao_formatar_moeda "$saldo")
        printf "  │ %-8s │ %-15s │ %-28s │ %-16s │ %-10s │ %-11s │\n" \
            "$id" "$num" "${nome:0:28}" "$saldo_fmt" "$data" "${filial:0:11}"
    done < <(tail -n +2 "$CLIENTES_FILE")

    printf "  └──────────┴─────────────────┴──────────────────────────────┴──────────────────┴────────────┴─────────────┘\n"
    echo ""
    echo -e "  Total: ${CIANO}${total}${RESET} cliente(s)"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

_cartao_consultar() {
    local id_cartao linha num nome saldo saldo_fmt data filial
    _cartao_pedir_id "CARTAO | CONSULTAR" || return

    id_cartao="$CARTAO_ID_LIDO"
    linha=$(cartao_obter_linha "$id_cartao")
    num=$(echo "$linha"    | cut -d';' -f2)
    nome=$(echo "$linha"   | cut -d';' -f3)
    saldo=$(echo "$linha"  | cut -d';' -f4)
    data=$(echo "$linha"   | cut -d';' -f5)
    filial=$(echo "$linha" | cut -d';' -f6)
    saldo_fmt=$(_cartao_formatar_moeda "$saldo")

    separador
    printf "  %-20s %s\n" "ID interno:"    "$id_cartao"
    printf "  %-20s %s\n" "Numero cartao:" "$num"
    printf "  %-20s %s\n" "Cliente:"       "$nome"
    printf "  %-20s \033[32m%s\033[0m\n" "Saldo:" "$saldo_fmt"
    printf "  %-20s %s\n" "Data registo:"  "$data"
    printf "  %-20s %s\n" "Filial origem:" "$filial"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

_cartao_carregar_saldo() {
    local id_cartao nome num saldo_ant saldo_ant_fmt valor saldo_novo
    _cartao_pedir_id "CARTAO | CARREGAR SALDO" || return

    id_cartao="$CARTAO_ID_LIDO"
    nome=$(cartao_obter_nome "$id_cartao")
    num=$(cartao_obter_num "$id_cartao")
    saldo_ant=$(_cartao_formatar_valor "$(cartao_obter_saldo "$id_cartao")")
    saldo_ant_fmt=$(_cartao_formatar_moeda "$saldo_ant")

    separador
    printf "  %-20s %s\n" "Cliente:"       "$nome"
    printf "  %-20s %s\n" "Numero cartao:" "$num"
    printf "  %-20s \033[33m%s\033[0m\n" "Saldo actual:" "$saldo_ant_fmt"
    separador
    echo ""

    while true; do
        read -rp "  Valor a carregar (KZ): " valor < /dev/tty
        _cartao_numero_valido "$valor" && _cartao_maior_ou_igual "$valor" "0.01" && break
        echo -e "  ${VERMELHO}Valor invalido. Ex: 5000 ou 5000.50${RESET}"
    done
    valor=$(_cartao_formatar_valor "$valor")
    saldo_novo=$(_cartao_somar "$saldo_ant" "$valor")

    _cartao_actualizar_saldo "$id_cartao" "$saldo_novo"
    _cartao_registar_movimento "$id_cartao" "CARREGAMENTO" "$valor" "$saldo_ant" "$saldo_novo" "-"
    log_acao "CARREGAR_CARTAO" "Cartao:$id_cartao Cliente:$nome Valor:$valor NovoSaldo:$saldo_novo"
    _cartao_sincronizar_silencioso "$id_cartao"

    echo ""
    echo -e "  ${VERDE}[OK]${RESET} Saldo actualizado com sucesso."
    echo ""
    printf "  %-20s %s\n" "Cliente:"        "$nome"
    printf "  %-20s %s\n" "Valor carregado:" "$(_cartao_formatar_moeda "$valor")"
    printf "  %-20s %s\n" "Saldo anterior:" "$saldo_ant_fmt"
    printf "  %-20s \033[32m%s\033[0m\n" "Novo saldo:" "$(_cartao_formatar_moeda "$saldo_novo")"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

_cartao_historico() {
    cabecalho
    echo -e "  ${NEGRITO}CARTAO | HISTORICO DE MOVIMENTOS${RESET}"
    separador
    echo ""

    while true; do
        read -rp "  ID do cartao: " id_cartao < /dev/tty

        # BUG4 FIX: Enter vazio deve sair da função, não continuar para a tabela
        [ -z "$id_cartao" ] && return

        if cartao_existe "$id_cartao"; then
            break
        fi

        echo ""
        echo -e "  ${VERMELHO}Cartao '$id_cartao' nao encontrado.${RESET}"
        echo ""

        read -rp "  Tentar novamente? (s/n): " resp < /dev/tty

        if [[ "$resp" =~ ^[nN]$ ]]; then
            return
        fi

        clear 2>/dev/null || printf "\033c"
        cabecalho
        echo -e "  ${NEGRITO}CARTAO | HISTORICO DE MOVIMENTOS${RESET}"
        separador
        echo 
    done
    echo ""

    printf "  ┌────────┬────────────┬──────────┬────────┬────────────────┬──────────────────┬──────────────────┬──────────────────┬────────┐\n"
    printf "  │ %-6s │ %-10s │ %-8s │ %-6s │ %-14s │ %-16s │ %-16s │ %-16s │ %-6s │\n" \
        "MOV" "DATA" "HORA" "CARTAO" "TIPO" "VALOR" "ANTES" "DEPOIS" "VENDA"
    printf "  ├────────┼────────────┼──────────┼────────┼────────────────┼──────────────────┼──────────────────┼──────────────────┼────────┤\n"

    local count=0
    while IFS=';' read -r id data hora cartao tipo valor antes depois venda filial operador; do
        [ -n "$id_cartao" ] && [ "$cartao" != "$id_cartao" ] && continue
        printf "  │ %-6s │ %-10s │ %-8s │ %-6s │ %-14s │ %-16s │ %-16s │ %-16s │ %-6s │\n" \
            "$id" "$data" "$hora" "$cartao" "${tipo:0:14}" \
            "$(_cartao_formatar_moeda "$valor")" \
            "$(_cartao_formatar_moeda "$antes")" \
            "$(_cartao_formatar_moeda "$depois")" \
            "$venda"
        count=$(( count + 1 ))
    done < <(tail -n +2 "$MOVIMENTOS_CARTAO_FILE" 2>/dev/null)

    printf "  └────────┴────────────┴──────────┴────────┴────────────────┴──────────────────┴──────────────────┴──────────────────┴────────┘\n"
    echo ""
    [ "$count" -eq 0 ] && echo -e "  ${AMARELO}Nenhum movimento encontrado.${RESET}"
    echo -e "  Total de movimentos: ${CIANO}${count}${RESET}"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

_cartao_estado_sincronizacao() {
    # A sincronização entre filiais é agora tratada pela fase10
    # (SSH, testada e funcional). O fase06 só dispara, não reimplementa.
    if command -v menu_rede >/dev/null 2>&1; then
        _sincronizar_todos_clientes
    else
        cabecalho
        echo -e "  ${NEGRITO}CARTAO | SINCRONIZACAO ENTRE FILIAIS${RESET}"
        separador
        echo -e "  ${VERMELHO}[ERRO]:${VERMELHO}Falha no carregamento do modulo, entre em contacto com o administrador.${RESET}"
        echo ""
        read -rp "  Prima Enter para voltar..." _ < /dev/tty
    fi
}


# ============================================================
# SINCRONIZAÇÃO
# Delegada à fase10 (sincronizar_cliente, via SSH). O fase06 só
# chama; configuração, log e testes de ligação vivem só na fase10.
# ============================================================
_cartao_sincronizar_silencioso() {
    local id_cartao="$1"
    [ -z "$id_cartao" ] && return 0
    command -v sincronizar_cliente >/dev/null 2>&1 || return 0
    sincronizar_cliente "$id_cartao" >/dev/null 2>&1 || true
}

# ============================================================
# MENU PRINCIPAL
# Admin: acesso completo | Gerente: consulta + histórico
# ============================================================
menu_cartao() {
    # [FIX] Antes só "admin" tinha acesso a cadastrar/listar/carregar
    # saldo/ver sincronização — mas o catolica_market.sh não tem essa
    # opção no painel do admin, só no do gerente. Resultado: ninguém
    # conseguia cadastrar clientes através do menu. Agora "gerente"
    # também tem essas permissões de gestão, alinhado com o cargo.
    _cartao_eh_gestor() {
        [ "$OPERADOR_PERFIL" = "admin" ] || [ "$OPERADOR_PERFIL" = "gerente" ] || [ "$OPERADOR_PERFIL" = "atendente" ]
    }

    while true; do
        cabecalho
        echo -e "  ${NEGRITO}CARTAO DE CLIENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        echo -e "  Perfil: ${AMARELO}${OPERADOR_PERFIL}${RESET}  Filial: ${AMARELO}${CARTAO_FILIAL_LOCAL}${RESET}"
        separador

        if _cartao_eh_gestor; then
            echo "  1) Cadastrar Cliente"
            echo "  2) Listar clientes"
            echo "  3) Consultar cartao"
            echo "  4) Carregar saldo"
            echo "  5) Historico de movimentos"
            echo "  6) Sincronizar Clientes"
        else
            echo "  3) Consultar cartao"
            echo "  5) Historico de movimentos"
        fi

        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opcao: " op < /dev/tty
        case "$op" in
            1) _cartao_eh_gestor && _cartao_cadastrar_cliente \
                   || echo -e "  ${VERMELHO}Sem permissao.${RESET}" ;;
            2) _cartao_eh_gestor && _cartao_listar_clientes \
                   || echo -e "  ${VERMELHO}Sem permissao.${RESET}" ;;
            3) _cartao_consultar ;;
            4) _cartao_eh_gestor && _cartao_carregar_saldo \
                   || echo -e "  ${VERMELHO}Sem permissao.${RESET}" ;;
            5) _cartao_historico ;;
            6) _cartao_eh_gestor && _cartao_estado_sincronizacao \
                   || echo -e "  ${VERMELHO}Sem permissao.${RESET}" ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opcao invalida.${RESET}"; sleep 1 ;;
        esac
    done
}
