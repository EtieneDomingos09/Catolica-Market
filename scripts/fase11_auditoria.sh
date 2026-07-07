#!/bin/bash
# ============================================================
# fase11_auditoria.sh — Católica Market
# FASE 11 — Auditoria Interna & Logs
#
# Responsáveis: Etiene (log_acao + integração) & Indira
#                (ligação dos logs de acesso aos utilizadores)
#
# Funcionalidades:
#   1) Consultar auditoria por data
#   2) Consultar auditoria por utilizador (ID ou nome, com
#      desambiguação se houver várias correspondências por nome)
#   3) Ranking de operações por utilizador
#   4) Relatório de entradas/saídas do dia
#   5) Monitorizar logs do sistema Linux (admin)
#   6) Exportar relatório de auditoria em CSV — tudo ou filtrado
#      por utilizador — com pré-visualização em tabela (admin)
# ============================================================

# ── Corrige um problema clássico do bash: `printf %-Ns` conta
#    BYTES, não caracteres visíveis. Palavras com acentos (ex.
#    "AÇÃO") ocupam mais bytes do que caracteres em UTF-8, o que
#    desalinhava as bordas das tabelas. Isto garante que o shell
#    está numa locale UTF-8 antes de calcularmos larguras. ───────
if [ "$(locale charmap 2>/dev/null)" != "UTF-8" ]; then
    export LC_ALL=C.UTF-8 2>/dev/null || export LC_ALL=en_US.UTF-8 2>/dev/null
fi

# ── Preenche uma string à direita até à largura pedida, contando
#    CARACTERES (não bytes) — usado para alinhar células de dados ─
_pad() {
    local str="$1" width="$2" len espacos
    len=${#str}
    espacos=$(( width - len ))
    [ "$espacos" -lt 0 ] && espacos=0
    printf '%s%*s' "$str" "$espacos" ""
}

# ── Centra uma string dentro da largura pedida — usado nos títulos ─
_pad_centro() {
    local str="$1" width="$2" len total esq dir
    len=${#str}
    total=$(( width - len ))
    [ "$total" -lt 0 ] && total=0
    esq=$(( total / 2 ))
    dir=$(( total - esq ))
    printf '%*s%s%*s' "$esq" "" "$str" "$dir" ""
}

# ── Largura real do terminal, com fallback generoso ──────────────
_auditoria_cols() {
    local c
    c=$(tput cols 2>/dev/null)
    if [ -z "$c" ] || ! [ "$c" -ge 40 ] 2>/dev/null; then
        c="${COLUMNS:-120}"
    fi
    echo "$c"
}

# ── Resolve ID de operador → "Nome (perfil)" ──────────────────
# Liga o log de acções ao utilizador real criado na Fase 02.
_auditoria_resolver_operador() {
    local id="$1"

    if [ -z "$id" ] || [ "$id" = "SISTEMA" ]; then
        echo "SISTEMA"
        return
    fi

    if [ -z "$CSV_USERS" ] || [ ! -f "$CSV_USERS" ]; then
        echo "ID:$id"
        return
    fi

    local linha nome perfil
    linha=$(grep -m1 "^${id};" "$CSV_USERS")
    if [ -z "$linha" ]; then
        echo "ID:$id (desconhecido)"
        return
    fi

    nome=$(echo "$linha" | cut -d';' -f3)
    perfil=$(echo "$linha" | cut -d';' -f4)

    echo "${nome:-ID:$id} (${perfil:-?})"
}

# ── Pesquisa um utilizador por ID (exacto) ou por nome (parcial,
#    case-insensitive). Se houver várias correspondências por
#    nome, apresenta uma lista numerada para o admin/gerente
#    escolher. Devolve o ID único do utilizador escolhido, ou
#    nada se não encontrar / a escolha for inválida.
# ────────────────────────────────────────────────────────────────
_auditoria_pesquisar_id() {
    local termo="$1"

    if [ -z "$CSV_USERS" ] || [ ! -f "$CSV_USERS" ]; then
        return 1
    fi

    # 1) Tentar como ID exacto
    if grep -q "^${termo};" "$CSV_USERS"; then
        echo "$termo"
        return 0
    fi

    # 2) Tentar como nome (correspondência parcial, sem distinguir maiúsculas/minúsculas)
    local resultados total
    resultados=$(awk -F';' -v t="${termo,,}" 'tolower($3) ~ t {print $1";"$3}' "$CSV_USERS")

    if [ -z "$resultados" ]; then
        return 1
    fi

    total=$(echo "$resultados" | wc -l)

    if [ "$total" -eq 1 ]; then
        echo "$resultados" | cut -d';' -f1
        return 0
    fi

    # 3) Múltiplas correspondências → apresentar escolha ao utilizador
    echo -e "\n  ${AMARELO}Vários utilizadores correspondem a '$termo':${RESET}" >&2
    local i=1 uid unome escolha
    local -a mapa_ids
    while IFS=';' read -r uid unome; do
        printf "  %d) ID:%-6s %s\n" "$i" "$uid" "$unome" >&2
        mapa_ids[$i]="$uid"
        i=$(( i + 1 ))
    done <<< "$resultados"

    read -rp "  Escolha o número (0 para cancelar): " escolha >&2
    if [ -z "$escolha" ] || [ "$escolha" = "0" ] || [ -z "${mapa_ids[$escolha]:-}" ]; then
        return 1
    fi

    echo "${mapa_ids[$escolha]}"
    return 0
}

# ── Larguras das colunas da tabela de auditoria ─────────────────
_AUD_COL_DATA=19
_AUD_COL_ACAO=18
_AUD_COL_USER=26

# Largura da coluna DETALHE ajusta-se à largura do terminal
# (overhead = 4 colunas → 5 bordas verticais + 2 espaços de padding por coluna = 13)
_auditoria_largura_detalhe() {
    local cols total_fixo largura
    cols=$(_auditoria_cols)
    total_fixo=$(( _AUD_COL_DATA + _AUD_COL_ACAO + _AUD_COL_USER + 13 ))
    largura=$(( cols - total_fixo ))
    [ "$largura" -lt 40 ] && largura=40
    echo "$largura"
}

# ── Desenha uma borda horizontal (topo/meio/fundo) da tabela de log ──
_auditoria_log_borda() {
    local tipo="$1" det_w="$2" esq meio dir
    case "$tipo" in
        topo)  esq="┌"; meio="┬"; dir="┐" ;;
        meio)  esq="├"; meio="┼"; dir="┤" ;;
        fundo) esq="└"; meio="┴"; dir="┘" ;;
    esac
    printf "  %s" "$esq"
    printf '─%.0s' $(seq 1 $(( _AUD_COL_DATA + 2 ))); printf '%s' "$meio"
    printf '─%.0s' $(seq 1 $(( _AUD_COL_ACAO + 2 ))); printf '%s' "$meio"
    printf '─%.0s' $(seq 1 $(( _AUD_COL_USER + 2 ))); printf '%s' "$meio"
    printf '─%.0s' $(seq 1 $(( det_w + 2 )));         printf '%s\n' "$dir"
}

# ── Cabeçalho da tabela (topo + títulos centrados + separador) ──
_auditoria_tabela_cabecalho() {
    local det_w
    det_w=$(_auditoria_largura_detalhe)
    _auditoria_log_borda topo "$det_w"
    printf "  │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │\n" \
        "$(_pad_centro "DATA/HORA" "$_AUD_COL_DATA")" \
        "$(_pad_centro "AÇÃO" "$_AUD_COL_ACAO")" \
        "$(_pad_centro "UTILIZADOR" "$_AUD_COL_USER")" \
        "$(_pad_centro "DETALHE" "$det_w")"
    _auditoria_log_borda meio "$det_w"
}

# ── Uma linha de dados da tabela — o DETALHE é quebrado em várias
#    linhas dentro da própria célula em vez de ser cortado ──────
_auditoria_tabela_linha() {
    local data="$1" acao="$2" user="$3" info="$4"
    local det_w
    det_w=$(_auditoria_largura_detalhe)

    local -a partes
    mapfile -t partes < <(fold -s -w "$det_w" <<< "$info")
    [ "${#partes[@]}" -eq 0 ] && partes=("")

    local i
    for i in "${!partes[@]}"; do
        if [ "$i" -eq 0 ]; then
            printf "  │ %s │ ${AMARELO}%s${RESET} │ ${CIANO}%s${RESET} │ %s │\n" \
                "$(_pad "$data" "$_AUD_COL_DATA")" \
                "$(_pad "$acao" "$_AUD_COL_ACAO")" \
                "$(_pad "$user" "$_AUD_COL_USER")" \
                "$(_pad "${partes[$i]}" "$det_w")"
        else
            printf "  │ %s │ %s │ %s │ %s │\n" \
                "$(_pad "" "$_AUD_COL_DATA")" \
                "$(_pad "" "$_AUD_COL_ACAO")" \
                "$(_pad "" "$_AUD_COL_USER")" \
                "$(_pad "${partes[$i]}" "$det_w")"
        fi
    done
}

# ── Fecha a tabela com a borda inferior ──────────────────────────
_auditoria_tabela_fundo() {
    local det_w
    det_w=$(_auditoria_largura_detalhe)
    _auditoria_log_borda fundo "$det_w"
}

# ── Formatar e imprimir os resultados como tabela com grade ──────
_auditoria_formatar_linhas() {
    local total=0
    _auditoria_tabela_cabecalho
    while IFS='|' read -r p_data p_op p_acao p_info; do
        [ -z "$p_data" ] && continue
        local data op acao info nome_perfil
        data=$(echo "$p_data"  | xargs)
        op=$(echo "$p_op"      | sed 's/OP://'   | xargs)
        acao=$(echo "$p_acao"  | sed 's/ACAO://' | xargs)
        info=$(echo "$p_info"  | sed 's/INFO://' | xargs)
        nome_perfil=$(_auditoria_resolver_operador "$op")

        _auditoria_tabela_linha "$data" "$acao" "$nome_perfil" "$info"
        total=$(( total + 1 ))
    done
    _auditoria_tabela_fundo
    return "$total" 2>/dev/null
}

# ============================================================
# EXPORTAÇÃO EM CSV (ponto;vírgula, igual às restantes bases
# de dados do projecto: produtos.csv, clientes.csv, vendas.csv)
# ============================================================

# ── Cabeçalho do ficheiro CSV ────────────────────────────────────
_auditoria_csv_cabecalho() {
    echo "DATA;HORA;ID_UTILIZADOR;NOME;PERFIL;ACAO;DETALHE"
}

# ── Converte linhas cruas do sistema.log em linhas CSV ──────────
# Lê do stdin no formato: DATA HORA | OP:ID | ACAO:X | INFO:Y
_auditoria_csv_linha() {
    while IFS='|' read -r p_data p_op p_acao p_info; do
        [ -z "$p_data" ] && continue
        local datahora data hora op acao info id nome perfil linha_user

        datahora=$(echo "$p_data" | xargs)
        data="${datahora% *}"
        hora="${datahora#* }"
        op=$(echo "$p_op"   | sed 's/OP://'   | xargs)
        acao=$(echo "$p_acao" | sed 's/ACAO://' | xargs)
        info=$(echo "$p_info" | sed 's/INFO://' | xargs)
        info="${info//;/,}"   # sanitizar o delimitador do CSV

        if [ -z "$op" ] || [ "$op" = "SISTEMA" ]; then
            id="-"; nome="SISTEMA"; perfil="-"
        else
            linha_user=$(grep -m1 "^${op};" "$CSV_USERS" 2>/dev/null)
            id="$op"
            if [ -n "$linha_user" ]; then
                nome=$(echo "$linha_user" | cut -d';' -f3)
                perfil=$(echo "$linha_user" | cut -d';' -f4)
            else
                nome="desconhecido"; perfil="?"
            fi
        fi

        echo "${data};${hora};${id};${nome};${perfil};${acao};${info}"
    done
}

# ── Largura da coluna DETALHE para a pré-visualização do CSV ────
# (overhead = 7 colunas → 8 bordas verticais + 2 espaços de padding por coluna = 22)
_auditoria_largura_detalhe_csv() {
    local cols fixo largura
    cols=$(_auditoria_cols)
    fixo=$(( 10+8+6+22+12+18 + 22 ))
    largura=$(( cols - fixo ))
    [ "$largura" -lt 40 ] && largura=40
    echo "$largura"
}

# ── Desenha uma borda horizontal (topo/meio/fundo) da tabela CSV ──
_auditoria_csv_borda() {
    local tipo="$1" det_w="$2" esq meio dir
    case "$tipo" in
        topo)  esq="┌"; meio="┬"; dir="┐" ;;
        meio)  esq="├"; meio="┼"; dir="┤" ;;
        fundo) esq="└"; meio="┴"; dir="┘" ;;
    esac
    printf "  %s" "$esq"
    printf '─%.0s' $(seq 1 12); printf '%s' "$meio"   # DATA   (10+2)
    printf '─%.0s' $(seq 1 10); printf '%s' "$meio"   # HORA   (8+2)
    printf '─%.0s' $(seq 1 8);  printf '%s' "$meio"   # ID     (6+2)
    printf '─%.0s' $(seq 1 24); printf '%s' "$meio"   # NOME   (22+2)
    printf '─%.0s' $(seq 1 14); printf '%s' "$meio"   # PERFIL (12+2)
    printf '─%.0s' $(seq 1 20); printf '%s' "$meio"   # AÇÃO   (18+2)
    printf '─%.0s' $(seq 1 $(( det_w + 2 ))); printf '%s\n' "$dir"
}

_auditoria_csv_tabela_cabecalho() {
    local det_w
    det_w=$(_auditoria_largura_detalhe_csv)
    _auditoria_csv_borda topo "$det_w"
    printf "  │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │\n" \
        "$(_pad_centro "DATA" 10)" \
        "$(_pad_centro "HORA" 8)" \
        "$(_pad_centro "ID" 6)" \
        "$(_pad_centro "NOME" 22)" \
        "$(_pad_centro "PERFIL" 12)" \
        "$(_pad_centro "AÇÃO" 18)" \
        "$(_pad_centro "DETALHE" "$det_w")"
    _auditoria_csv_borda meio "$det_w"
}

_auditoria_csv_tabela_linha() {
    local data="$1" hora="$2" id="$3" nome="$4" perfil="$5" acao="$6" info="$7"
    local det_w
    det_w=$(_auditoria_largura_detalhe_csv)

    local -a partes
    mapfile -t partes < <(fold -s -w "$det_w" <<< "$info")
    [ "${#partes[@]}" -eq 0 ] && partes=("")

    local i
    for i in "${!partes[@]}"; do
        if [ "$i" -eq 0 ]; then
            printf "  │ %s │ %s │ %s │ ${CIANO}%s${RESET} │ %s │ ${AMARELO}%s${RESET} │ %s │\n" \
                "$(_pad "$data" 10)" "$(_pad "$hora" 8)" "$(_pad "$id" 6)" \
                "$(_pad "$nome" 22)" "$(_pad "$perfil" 12)" "$(_pad "$acao" 18)" \
                "$(_pad "${partes[$i]}" "$det_w")"
        else
            printf "  │ %s │ %s │ %s │ %s │ %s │ %s │ %s │\n" \
                "$(_pad "" 10)" "$(_pad "" 8)" "$(_pad "" 6)" \
                "$(_pad "" 22)" "$(_pad "" 12)" "$(_pad "" 18)" \
                "$(_pad "${partes[$i]}" "$det_w")"
        fi
    done
}

_auditoria_csv_tabela_fundo() {
    local det_w
    det_w=$(_auditoria_largura_detalhe_csv)
    _auditoria_csv_borda fundo "$det_w"
}

# ── Lê um ficheiro CSV já exportado e mostra-o como tabela ──────
_auditoria_mostrar_csv_tabela() {
    local ficheiro="$1"
    [ -f "$ficheiro" ] || return 1

    _auditoria_csv_tabela_cabecalho
    local primeira=1
    while IFS=';' read -r c_data c_hora c_id c_nome c_perfil c_acao c_info; do
        if [ "$primeira" -eq 1 ]; then primeira=0; continue; fi
        [ -z "$c_data" ] && continue
        _auditoria_csv_tabela_linha "$c_data" "$c_hora" "$c_id" "$c_nome" "$c_perfil" "$c_acao" "$c_info"
    done < "$ficheiro"
    _auditoria_csv_tabela_fundo
}

# ── Opção 1: Filtrar por data ──────────────────────────────────
_auditoria_por_data() {
    cabecalho
    echo -e "  ${NEGRITO}AUDITORIA — FILTRAR POR DATA${RESET}"
    separador
    read -rp "  Data (AAAA-MM-DD, vazio = hoje): " data
    [ -z "$data" ] && data=$(date '+%Y-%m-%d')

    echo ""
    local resultados
    resultados=$(grep "^$data" "$LOG" 2>/dev/null)

    if [ -z "$resultados" ]; then
        echo -e "  ${AMARELO}Sem registos para $data.${RESET}"
    else
        echo "$resultados" | _auditoria_formatar_linhas
    fi

    log_acao "AUDITORIA_CONSULTA" "Consulta por data: $data"
    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# ── Opção 2: Filtrar por utilizador (por ID ou por nome) ───────
_auditoria_por_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}AUDITORIA — FILTRAR POR UTILIZADOR${RESET}"
    separador
    read -rp "  ID ou nome do trabalhador: " termo
    if [ -z "$termo" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 1; return
    fi

    local id
    id=$(_auditoria_pesquisar_id "$termo")
    if [ -z "$id" ]; then
        echo -e "\n  ${VERMELHO}Nenhum utilizador encontrado para '$termo'.${RESET}"
        sleep 2; return
    fi

    local nome_perfil resultados
    nome_perfil=$(_auditoria_resolver_operador "$id")
    echo -e "\n  A mostrar actividade de: ${AMARELO}${nome_perfil}${RESET} (ID:$id)"
    echo ""

    resultados=$(grep "OP:${id} |" "$LOG" 2>/dev/null)

    if [ -z "$resultados" ]; then
        echo -e "  ${AMARELO}Sem registos para este utilizador.${RESET}"
    else
        echo "$resultados" | _auditoria_formatar_linhas
    fi

    log_acao "AUDITORIA_CONSULTA" "Consulta por utilizador ID:$id ($nome_perfil)"
    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# ── Largura da coluna UTILIZADOR no ranking ──────────────────────
# (overhead = 2 colunas → 3 bordas verticais + 2 espaços de padding por coluna = 7)
_auditoria_ranking_largura_user() {
    local cols largura
    cols=$(_auditoria_cols)
    largura=$(( cols - 10 - 7 ))
    [ "$largura" -lt 30 ] && largura=30
    echo "$largura"
}

_auditoria_ranking_borda() {
    local tipo="$1" user_w="$2" esq meio dir
    case "$tipo" in
        topo)  esq="┌"; meio="┬"; dir="┐" ;;
        meio)  esq="├"; meio="┼"; dir="┤" ;;
        fundo) esq="└"; meio="┴"; dir="┘" ;;
    esac
    printf "  %s" "$esq"
    printf '─%.0s' $(seq 1 12); printf '%s' "$meio"
    printf '─%.0s' $(seq 1 $(( user_w + 2 ))); printf '%s\n' "$dir"
}

# ── Opção 3: Ranking de operações por utilizador ───────────────
# _auditoria_ranking() {
#     cabecalho
#     echo -e "  ${NEGRITO}AUDITORIA — RANKING DE OPERAÇÕES${RESET}"
#     separador
#     echo ""

#     if [ ! -s "$LOG" ]; then
#         echo -e "  ${AMARELO}Registo vazio.${RESET}"
#     else
#         local user_w
#         user_w=$(_auditoria_ranking_largura_user)

#         _auditoria_ranking_borda topo "$user_w"
#         printf "  │ ${NEGRITO}%s${RESET} │ ${NEGRITO}%s${RESET} │\n" \
#             "$(_pad_centro "AÇÕES" 10)" "$(_pad_centro "UTILIZADOR" "$user_w")"
#         _auditoria_ranking_borda meio "$user_w"

#         awk -F'|' '{gsub(/^[ \t]+|[ \t]+$/,"",$2); print $2}' "$LOG" \
#             | sed 's/OP://' \
#             | sort | uniq -c | sort -rn \
#             | while read -r contagem id; do
#                 nome_perfil=$(_auditoria_resolver_operador "$id")
#                 printf "  │ ${AMARELO}%s${RESET} │ ${CIANO}%s${RESET} │\n" \
#                     "$(_pad "$contagem" 10)" "$(_pad "$nome_perfil" "$user_w")"
#               done

#         _auditoria_ranking_borda fundo "$user_w"
#     fi

#     separador
#     echo -e "  Prima Enter para voltar..."; read -r
# }

# ── Opção 4: Entradas/saídas do dia ─────────────────────────────
_auditoria_entradas_saidas() {
    cabecalho
    echo -e "  ${NEGRITO}AUDITORIA — ENTRADAS/SAÍDAS DE HOJE${RESET}"
    separador

    local hoje resultados
    hoje=$(date '+%Y-%m-%d')
    echo ""
    resultados=$(grep "^$hoje" "$LOG" 2>/dev/null \
        | grep -E "ACAO:(ENTRADA|SAIDA|SAIDA_FORCADA|ENTRADA_FALHOU|BLOQUEIO)")

    if [ -z "$resultados" ]; then
        echo -e "  ${AMARELO}Sem entradas/saídas registadas hoje.${RESET}"
    else
        echo "$resultados" | _auditoria_formatar_linhas
    fi

    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# # ── Opção 5: Monitorizar logs do sistema Linux (admin) ─────────
# _auditoria_logs_sistema() {
#     if [ "$OPERADOR_PERFIL" != "admin" ]; then
#         echo -e "\n  ${VERMELHO}[ACESSO NEGADO]${RESET} Apenas o administrador pode ver os logs do sistema."
#         sleep 2; return
#     fi

#     cabecalho
#     echo -e "  ${NEGRITO}LOGS DO SISTEMA LINUX${RESET}"
#     separador

#     echo -e "\n  ${CIANO}── /var/log/syslog (últimas 15 linhas) ──${RESET}"
#     if [ -r /var/log/syslog ]; then
#         tail -15 /var/log/syslog
#     else
#         echo -e "  ${AMARELO}Sem permissão ou ficheiro inexistente.${RESET}"
#     fi

#     echo -e "\n  ${CIANO}── /var/log/auth.log (últimas 15 linhas) ──${RESET}"
#     if [ -r /var/log/auth.log ]; then
#         tail -15 /var/log/auth.log
#     else
#         echo -e "  ${AMARELO}Sem permissão ou ficheiro inexistente.${RESET}"
#     fi

#     echo -e "\n  ${CIANO}── journalctl (cron, hoje) ──${RESET}"
#     if command -v journalctl &>/dev/null; then
#         journalctl -u cron --since today --no-pager 2>/dev/null \
#             || echo -e "  ${AMARELO}Sem permissão para consultar journalctl.${RESET}"
#     else
#         echo -e "  ${AMARELO}journalctl não disponível neste sistema.${RESET}"
#     fi

#     echo ""
#     log_acao "AUDITORIA_LOGS_SISTEMA" "Admin consultou logs do sistema Linux"
#     separador
#     echo -e "  Prima Enter para voltar..."; read -r
# }

# ── Opção 6: Exportar relatório de auditoria em CSV (admin) ────
_auditoria_exportar() {
    if [ "$OPERADOR_PERFIL" != "admin" ]; then
        echo -e "\n  ${VERMELHO}[ACESSO NEGADO]${RESET} Apenas o administrador pode exportar relatórios."
        sleep 2; return
    fi

    cabecalho
    echo -e "  ${NEGRITO}EXPORTAR RELATÓRIO DE AUDITORIA (CSV)${RESET}"
    separador
    echo "  1) Exportar toda a actividade (todos os utilizadores)"
    echo "  2) Exportar actividade de um utilizador específico (ID ou nome)"
    echo "  0) Cancelar"
    separador
    read -rp "  Opção: " sub_op

    local filtro_id="" filtro_nome="TODOS OS UTILIZADORES" termo

    case "$sub_op" in
        1) : ;;
        2)
            read -rp "  ID ou nome do trabalhador: " termo
            if [ -z "$termo" ]; then
                echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 1; return
            fi
            filtro_id=$(_auditoria_pesquisar_id "$termo")
            if [ -z "$filtro_id" ]; then
                echo -e "\n  ${VERMELHO}Nenhum utilizador encontrado para '$termo'.${RESET}"
                sleep 2; return
            fi
            filtro_nome=$(_auditoria_resolver_operador "$filtro_id")
            ;;
        0) return ;;
        *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1; return ;;
    esac

    local linhas_log
    if [ -n "$filtro_id" ]; then
        linhas_log=$(grep "OP:${filtro_id} |" "$LOG" 2>/dev/null)
    else
        linhas_log=$(cat "$LOG" 2>/dev/null)
    fi

    local data destino
    data=$(date '+%Y%m%d_%H%M%S')
    if [ -n "$filtro_id" ]; then
        destino="$BASE/logs/auditoria_ID${filtro_id}_${data}.csv"
    else
        destino="$BASE/logs/auditoria_todos_${data}.csv"
    fi

    {
        _auditoria_csv_cabecalho
        if [ -n "$linhas_log" ]; then
            echo "$linhas_log" | _auditoria_csv_linha
        fi
    } > "$destino" 2>/dev/null

    if [ ! -s "$destino" ]; then
        echo -e "\n  ${VERMELHO}[ERRO]${RESET} Falha ao gerar o ficheiro CSV."
        sleep 2; return
    fi

    log_acao "RELATORIO_AUDITORIA" "CSV exportado (${filtro_nome}): $destino"

    echo -e "\n  ${VERDE}[OK]${RESET} CSV exportado para:"
    echo -e "  ${CIANO}${destino}${RESET}"
    echo -e "  Âmbito: ${AMARELO}${filtro_nome}${RESET}"
    echo ""
    separador
    echo -e "  ${NEGRITO}Pré-visualização${RESET}"
    separador
    echo ""
    _auditoria_mostrar_csv_tabela "$destino"

    echo ""
    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# ============================================================
# MENU DE AUDITORIA (chamado por menu_admin e menu_gerente)
# ============================================================
menu_auditoria() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}AUDITORIA INTERNA${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Consultar por data"
        echo "  2) Consultar por utilizador (ID ou nome)"
        echo "  3) Entradas/saídas de hoje"
        if [ "$OPERADOR_PERFIL" = "admin" ]; then
            echo "  4) Exportar relatório de auditoria (CSV)"
        fi
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _auditoria_por_data ;;
            2) _auditoria_por_utilizador ;;
            3) _auditoria_entradas_saidas ;;
            4) if [ "$OPERADOR_PERFIL" = "admin" ]; then
                   _auditoria_exportar
               else
                   echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1
               fi ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
