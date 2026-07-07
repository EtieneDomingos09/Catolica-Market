#!/bin/bash
# ============================================================
# fase08_limpeza.sh — Católica Market
# Fase 08: Limpeza e Manutenção do Sistema
#
# Responsável: Joyce
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expõe: menu_limpeza()
#
# Resolve: "falta de limpeza prejudica o desempenho" — enunciado SO I
#
# O que faz:
#   1) Arquiva vendas com mais de 30 dias (vendas.csv → historico_vendas.csv)
#   2) Compacta logs com mais de 1MB (gzip)
#   3) Remove ficheiros temporários órfãos e seguros de identificar:
#        - sobras de mktemp em $BASE (ex.: /tmp.XXXXXX criados por outros
#          módulos que falharam a meio antes do mv final)
#        - ficheiro de bloqueio de login (/tmp/.cm_bloqueio) SE já expirado
#        - backups antigos do /etc/fstab (gerados pela Fase 02 ao montar
#          a partição/loop device de backups) — mantém só os mais recentes
#   4) Agendamento via cron (semanal, domingo à meia-noite, configurável)
#
# Nunca remove ficheiro cujo "ser temporário" não seja certo por nome/
# padrão conhecido — preferimos deixar algo para trás a apagar por engano.
# ============================================================

# ── Caminhos (herdam BASE do main) ───────────────────────────
LIMPEZA_LOG="$BASE/logs/limpeza.log"
VENDAS_DIR="$BASE/vendas"
VENDAS_FILE_LIMPEZA="$VENDAS_DIR/vendas.csv"
HISTORICO_VENDAS_FILE="$VENDAS_DIR/historico_vendas.csv"
LIMPEZA_DIAS_VENDAS=30      # arquivar vendas com mais de N dias
LIMPEZA_TAMANHO_LOG="1M"    # compactar logs acima deste tamanho (find -size)
LIMPEZA_MAX_FSTAB_BAK=5     # quantos backups de fstab manter
LIMPEZA_HORA="00:00"        # valor padrão — substituído dinamicamente abaixo
CM_BLOQUEIO_FICHEIRO="/tmp/.cm_bloqueio"
TEMPO_BLOQUEIO_LIMPEZA="${TEMPO_BLOQUEIO:-60}"  # herda do main; fallback se não definido

# [Espelha o padrão da fase07] Ler a hora real instalada no crontab
# Formato da linha: MM HH * * D bash .../limpeza_auto.sh
_limpeza_sincronizar_hora_cron() {
    local linha_cron
    linha_cron=$(crontab -l 2>/dev/null | grep "limpeza_auto.sh" | head -1)
    if [ -n "$linha_cron" ]; then
        local min hora
        min=$(echo "$linha_cron" | awk '{print $1}')
        hora=$(echo "$linha_cron" | awk '{print $2}')
        LIMPEZA_HORA=$(printf "%02d:%02d" "$hora" "$min")
    fi
}
_limpeza_sincronizar_hora_cron

# ── Setup do módulo ──────────────────────────────────────────
_setup_limpeza() {
    mkdir -p "$VENDAS_DIR" "$BASE/logs"
    if [ ! -f "$LIMPEZA_LOG" ]; then
        echo "DATA;HORA;ACAO;DETALHE;ESTADO" > "$LIMPEZA_LOG"
    fi
    if [ ! -f "$HISTORICO_VENDAS_FILE" ]; then
        # Mesmo cabeçalho do vendas.csv (Fase 05) — formato consistente
        echo "ID_VENDA;ID_CAIXA;OPERADOR;DATA;HORA;COD_PRODUTO;NOME_PRODUTO;QTD;PRECO_UNIT;DESCONTO;TOTAL" \
            > "$HISTORICO_VENDAS_FILE"
    fi
}
_setup_limpeza

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

# Regista entrada no log de limpeza + log geral de auditoria
_log_limpeza() {
    local acao="$1" detalhe="$2" estado="$3"
    echo "$(date '+%Y-%m-%d');$(date '+%H:%M:%S');$acao;$detalhe;$estado" >> "$LIMPEZA_LOG"
    log_acao "LIMPEZA_${acao}" "$detalhe — Estado:$estado"
}

# Tamanho legível de um ficheiro/pasta
_limpeza_tamanho_legivel() {
    du -sh "$1" 2>/dev/null | cut -f1
}

# ============================================================
# 1) ARQUIVAR VENDAS ANTIGAS
# ============================================================
_arquivar_vendas_antigas() {
    if [ ! -f "$VENDAS_FILE_LIMPEZA" ]; then
        _log_limpeza "VENDAS" "vendas.csv não encontrado" "IGNORADO"
        return 0
    fi

    local limite
    limite=$(date -d "-${LIMPEZA_DIAS_VENDAS} days" '+%Y-%m-%d' 2>/dev/null)
    if [ -z "$limite" ]; then
        _log_limpeza "VENDAS" "Falha ao calcular data-limite" "ERRO"
        return 1
    fi

    # Cabeçalho: ID_VENDA;ID_CAIXA;OPERADOR;DATA;...  → campo 4 = DATA
    # Comparação lexicográfica funciona porque DATA está em YYYY-MM-DD.
    local total_linhas total_antigas
    total_linhas=$(tail -n +2 "$VENDAS_FILE_LIMPEZA" 2>/dev/null | grep -c '.')
    total_antigas=$(tail -n +2 "$VENDAS_FILE_LIMPEZA" 2>/dev/null \
        | awk -F';' -v lim="$limite" '$4 < lim' | grep -c '.')

    if [ "$total_antigas" -eq 0 ]; then
        _log_limpeza "VENDAS" "Nenhuma venda anterior a $limite" "OK"
        return 0
    fi

    local tmp_antigas tmp_recentes
    tmp_antigas=$(mktemp)
    tmp_recentes=$(mktemp)

    tail -n +2 "$VENDAS_FILE_LIMPEZA" | awk -F';' -v lim="$limite" '$4 <  lim' > "$tmp_antigas"
    tail -n +2 "$VENDAS_FILE_LIMPEZA" | awk -F';' -v lim="$limite" '$4 >= lim' > "$tmp_recentes"

    # Mover as antigas para o histórico (acrescentar, nunca sobrescrever)
    cat "$tmp_antigas" >> "$HISTORICO_VENDAS_FILE"

    # Reconstruir vendas.csv só com as recentes (mantém cabeçalho)
    {
        head -n1 "$VENDAS_FILE_LIMPEZA"
        cat "$tmp_recentes"
    } > "${VENDAS_FILE_LIMPEZA}.novo"
    mv "${VENDAS_FILE_LIMPEZA}.novo" "$VENDAS_FILE_LIMPEZA"

    rm -f "$tmp_antigas" "$tmp_recentes"

    _log_limpeza "VENDAS" "${total_antigas} de ${total_linhas} vendas arquivadas (anteriores a $limite)" "OK"
    echo "$total_antigas"
}

# ============================================================
# 2) COMPACTAR LOGS GRANDES
# ============================================================
_compactar_logs_grandes() {
    local logs_dir="$BASE/logs"
    [ -d "$logs_dir" ] || { _log_limpeza "LOGS" "Pasta de logs não encontrada" "IGNORADO"; return 0; }

    local count=0
    # mapfile evita o problema clássico de subshell em "find | while"
    local arquivos=()
    mapfile -t arquivos < <(find "$logs_dir" -maxdepth 1 -name '*.log' -size +"${LIMPEZA_TAMANHO_LOG}" 2>/dev/null)

    for ficheiro in "${arquivos[@]}"; do
        local nome tamanho_antes
        nome=$(basename "$ficheiro")
        tamanho_antes=$(_limpeza_tamanho_legivel "$ficheiro")

        # gzip mantém o ficheiro .gz e remove o original por padrão;
        # -f evita falhar se já existir um .gz antigo com o mesmo nome
        if gzip -f "$ficheiro" 2>/dev/null; then
            _log_limpeza "LOGS" "${nome} compactado (${tamanho_antes} → $(_limpeza_tamanho_legivel "${ficheiro}.gz"))" "OK"
            count=$(( count + 1 ))
        else
            _log_limpeza "LOGS" "Falha ao compactar ${nome}" "ERRO"
        fi
    done

    echo "$count"
}

# ============================================================
# 3) REMOVER TEMPORÁRIOS SEGUROS
# ============================================================

# 3a) Sobras de mktemp dentro de $BASE (ficheiros tmp.XXXXXXXXXX órfãos
#     deixados por módulos que falharam antes do "mv" final).
_limpar_temporarios_mktemp() {
    local count=0
    local arquivos=()
    # Padrão default do mktemp: tmp.XXXXXXXXXX (10 caracteres alfanuméricos)
    mapfile -t arquivos < <(find "$BASE" -maxdepth 3 -type f -name 'tmp.??????????' -mmin +60 2>/dev/null)

    for ficheiro in "${arquivos[@]}"; do
        rm -f "$ficheiro" && {
            _log_limpeza "TEMP" "Removido temporário órfão: $ficheiro" "OK"
            count=$(( count + 1 ))
        }
    done
    echo "$count"
}

# 3b) Ficheiro de bloqueio de login — só remove se já EXPIRADO
#     (mesma janela de tempo que o catolica_market.sh usa: TEMPO_BLOQUEIO)
_limpar_bloqueio_login_expirado() {
    [ -f "$CM_BLOQUEIO_FICHEIRO" ] || { echo 0; return 0; }

    local bloqueado_em agora decorrido
    bloqueado_em=$(cat "$CM_BLOQUEIO_FICHEIRO" 2>/dev/null)
    agora=$(date +%s)

    if ! [[ "$bloqueado_em" =~ ^[0-9]+$ ]]; then
        # Ficheiro corrompido/ilegível — não é seguro decidir, ignora.
        echo 0; return 0
    fi

    decorrido=$(( agora - bloqueado_em ))
    if [ "$decorrido" -ge "$TEMPO_BLOQUEIO_LIMPEZA" ]; then
        rm -f "$CM_BLOQUEIO_FICHEIRO"
        _log_limpeza "TEMP" "Bloqueio de login expirado removido (${decorrido}s)" "OK"
        echo 1
    else
        echo 0
    fi
}

# 3c) Backups antigos do /etc/fstab gerados pela Fase 02 — mantém só
#     os LIMPEZA_MAX_FSTAB_BAK mais recentes.
_limpar_fstab_bak_antigos() {
    local count=0
    local total
    total=$(ls -1 /etc/fstab.bak.* 2>/dev/null | wc -l)

    if [ "$total" -gt "$LIMPEZA_MAX_FSTAB_BAK" ]; then
        local excesso=$(( total - LIMPEZA_MAX_FSTAB_BAK ))
        local antigos=()
        mapfile -t antigos < <(ls -1t /etc/fstab.bak.* 2>/dev/null | tail -"$excesso")
        for f in "${antigos[@]}"; do
            rm -f "$f" && count=$(( count + 1 ))
        done
        [ "$count" -gt 0 ] && _log_limpeza "TEMP" "${count} backup(s) antigo(s) de fstab removidos" "OK"
    fi
    echo "$count"
}

# ============================================================
# FUNÇÃO PRINCIPAL DE LIMPEZA (usada pelo menu E pelo cron)
# ============================================================
_executar_limpeza_completa() {
    local vendas_arquivadas logs_compactados temp_removidos bloqueio_removido fstab_removidos

    vendas_arquivadas=$(_arquivar_vendas_antigas)
    logs_compactados=$(_compactar_logs_grandes)
    temp_removidos=$(_limpar_temporarios_mktemp)
    bloqueio_removido=$(_limpar_bloqueio_login_expirado)
    fstab_removidos=$(_limpar_fstab_bak_antigos)

    LIMPEZA_RESUMO_VENDAS="${vendas_arquivadas:-0}"
    LIMPEZA_RESUMO_LOGS="${logs_compactados:-0}"
    LIMPEZA_RESUMO_TEMP="$(( ${temp_removidos:-0} + ${bloqueio_removido:-0} + ${fstab_removidos:-0} ))"
}

# ============================================================
# MENU — Limpeza manual
# ============================================================
_limpeza_manual() {
    cabecalho
    echo -e "  ${NEGRITO}LIMPEZA | EXECUTAR AGORA${RESET}"
    separador
    echo -e "  Isto vai:"
    echo -e "    • Arquivar vendas com mais de ${CIANO}${LIMPEZA_DIAS_VENDAS}${RESET} dias"
    echo -e "    • Compactar logs com mais de ${CIANO}${LIMPEZA_TAMANHO_LOG}${RESET}"
    echo -e "    • Remover temporários seguros (mktemp órfãos, bloqueios expirados, fstab.bak antigos)"
    separador
    read -rp "  Confirmar execução? (s/N): " conf < /dev/tty
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    echo -e "\n  A executar limpeza...\n"
    _executar_limpeza_completa

    separador
    echo -e "  ${VERDE}[OK]${RESET} Limpeza concluída!"
    echo -e "  Vendas arquivadas:    ${CIANO}${LIMPEZA_RESUMO_VENDAS}${RESET}"
    echo -e "  Logs compactados:     ${CIANO}${LIMPEZA_RESUMO_LOGS}${RESET}"
    echo -e "  Temporários removidos: ${CIANO}${LIMPEZA_RESUMO_TEMP}${RESET}"
    separador
    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

# ============================================================
# MENU — Configurar agendamento automático (cron)
# ============================================================
_configurar_cron_limpeza() {
    _limpeza_sincronizar_hora_cron

    cabecalho
    echo -e "  ${NEGRITO}LIMPEZA | CONFIGURAR AGENDAMENTO AUTOMÁTICO${RESET}"
    separador

    local cron_actual
    cron_actual=$(crontab -l 2>/dev/null | grep "limpeza_auto.sh")

    if [ -n "$cron_actual" ]; then
        echo -e "  Cron actual:"
        echo -e "  ${CIANO}${cron_actual}${RESET}\n"
    else
        echo -e "  ${AMARELO}Nenhuma limpeza automática configurada.${RESET}\n"
    fi

    echo -e "  Frequência: ${CIANO}semanal, ao domingo${RESET}"
    echo -e "  Hora actual configurada: ${CIANO}${LIMPEZA_HORA}${RESET}"
    echo ""
    read -rp "  Nova hora (formato HH:MM, Enter para manter): " nova_hora < /dev/tty

    if [ -n "$nova_hora" ]; then
        if [[ ! "$nova_hora" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
            echo -e "  ${VERMELHO}Formato inválido. Use HH:MM (ex: 00:00).${RESET}"; sleep 2; return
        fi
        LIMPEZA_HORA="$nova_hora"
    fi

    local hora_h="${LIMPEZA_HORA%%:*}"
    local hora_m="${LIMPEZA_HORA##*:}"

    mkdir -p "$BASE/scripts"
    # Heredoc quoted ('LIMPEZA_SCRIPT') — variáveis runtime não expandem
    # agora; o script gerado é autónomo e chama as mesmas funções
    # carregando este próprio ficheiro como biblioteca.
    cat > "$BASE/scripts/limpeza_auto.sh" << 'LIMPEZA_SCRIPT'
#!/bin/bash
# Script autónomo de limpeza — gerado pelo fase08_limpeza.sh
# Chamado pelo cron; não depende do menu principal.
BASE="/opt/catolica_market"
LOG="$BASE/logs/sistema.log"

log_acao() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | OP:cron | ACAO:$1 | INFO:$2" >> "$LOG"
}

source "$BASE/scripts/fase08_limpeza.sh"
_executar_limpeza_completa
log_acao "LIMPEZA_AUTO" "Vendas:${LIMPEZA_RESUMO_VENDAS} Logs:${LIMPEZA_RESUMO_LOGS} Temp:${LIMPEZA_RESUMO_TEMP}"
LIMPEZA_SCRIPT
    chmod +x "$BASE/scripts/limpeza_auto.sh"

    local nova_linha="${hora_m} ${hora_h} * * 0 bash $BASE/scripts/limpeza_auto.sh"
    (crontab -l 2>/dev/null | grep -v "limpeza_auto.sh"; echo "$nova_linha") | crontab -

    echo ""
    if crontab -l 2>/dev/null | grep -q "limpeza_auto.sh"; then
        log_acao "CONFIGURAR_CRON_LIMPEZA" "Limpeza automática agendada para domingo ${LIMPEZA_HORA} por $OPERADOR_USERNAME"
        echo -e "  ${VERDE}[OK]${RESET} Limpeza automática configurada para domingo às ${CIANO}${LIMPEZA_HORA}${RESET}."
        echo -e "  Linha instalada no cron:"
        echo -e "  ${CIANO}${nova_linha}${RESET}"
    else
        echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível instalar o cron. Verifique as permissões."
    fi

    sleep 3
}

# ============================================================
# MENU — Ver histórico/log de limpezas
# ============================================================
_ver_log_limpeza() {
    cabecalho
    echo -e "  ${NEGRITO}LIMPEZA | HISTÓRICO DE EXECUÇÕES${RESET}"
    separador

    if [ ! -f "$LIMPEZA_LOG" ] || [ "$(wc -l < "$LIMPEZA_LOG")" -le 1 ]; then
        echo -e "\n  ${AMARELO}Nenhuma limpeza registada ainda.${RESET}"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
    fi

    echo ""
    printf "  %-12s %-10s %-14s %-45s %-8s\n" "DATA" "HORA" "ACAO" "DETALHE" "ESTADO"
    separador

    while IFS=';' read -r data hora acao detalhe estado; do
        local cor="$VERDE"
        [ "$estado" = "ERRO" ] && cor="$VERMELHO"
        [ "$estado" = "IGNORADO" ] && cor="$AMARELO"
        printf "  %-12s %-10s %-14s %-45s " "$data" "$hora" "$acao" "${detalhe:0:45}"
        echo -e "${cor}${estado}${RESET}"
    done < <(tail -n +2 "$LIMPEZA_LOG" | tail -50)

    echo -e "\n  Prima Enter..."; read -r < /dev/tty
}

# ============================================================
# MENU — Ver espaço ocupado (visão rápida antes/depois de limpar)
# ============================================================
_ver_espaco_ocupado() {
    cabecalho
    echo -e "  ${NEGRITO}LIMPEZA | ESPAÇO OCUPADO POR PASTA${RESET}"
    separador
    echo ""

    for pasta in produtos stock vendas clientes usuarios caixas logs backups; do
        if [ -d "$BASE/$pasta" ]; then
            printf "  %-15s %s\n" "${pasta}/" "$(_limpeza_tamanho_legivel "$BASE/$pasta")"
        fi
    done

    separador
    printf "  %-15s %s\n" "TOTAL" "$(_limpeza_tamanho_legivel "$BASE")"
    echo ""
    read -rp "  Prima Enter para voltar..." _ < /dev/tty
}

# ============================================================
# MENU — chamado pelo catolica_market.sh
# ============================================================
menu_limpeza() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}LIMPEZA & MANUTENÇÃO${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Executar limpeza agora"
        echo "  2) Configurar agendamento automático (cron)"
        echo "  3) Histórico de execuções"
        echo "  4) Ver espaço ocupado por pasta"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _limpeza_manual ;;
            2) _configurar_cron_limpeza ;;
            3) _ver_log_limpeza ;;
            4) _ver_espaco_ocupado ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
