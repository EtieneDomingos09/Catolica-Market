#!/bin/bash
# ============================================================
# fase07_backup.sh — Católica Market
# Fase 07: Backup Diário Automatizado
#
# Responsável: Joyce + Etiene
#
# Biblioteca carregada pelo catolica_market.sh via source.
# Expõe: menu_backup()
#
# Resolve: "recorrentes perdas de dados devido à ausência de
# um mecanismo de backup diário" — enunciado SO I
# ============================================================

# ── Caminhos (herdam BASE do main) ───────────────────────────
BACKUP_DIR="$BASE/backups"
BACKUP_LOG="$BASE/logs/backup.log"
BACKUP_MAX=7        # número máximo de backups a guardar
BACKUP_HORA="02:00" # hora do backup automático (cron)

# ── Setup do módulo ──────────────────────────────────────────
_setup_backup() {
    mkdir -p "$BACKUP_DIR"
    if [ ! -f "$BACKUP_LOG" ]; then
        echo "DATA;HORA;FICHEIRO;TAMANHO;ESTADO" > "$BACKUP_LOG"
    fi
}
_setup_backup

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

# Regista entrada no log de backups
_log_backup() {
    local ficheiro="$1" tamanho="$2" estado="$3"
    echo "$(date '+%Y-%m-%d');$(date '+%H:%M:%S');$ficheiro;$tamanho;$estado" >> "$BACKUP_LOG"
    log_acao "BACKUP" "Ficheiro:$ficheiro Tamanho:$tamanho Estado:$estado"
}

# Remove backups mais antigos, mantendo apenas os últimos BACKUP_MAX
_limpar_backups_antigos() {
    local count
    count=$(ls -1 "$BACKUP_DIR"/backup_*.tar.gz 2>/dev/null | wc -l)
    if [ "$count" -gt "$BACKUP_MAX" ]; then
        local excesso=$(( count - BACKUP_MAX ))
        ls -1t "$BACKUP_DIR"/backup_*.tar.gz | tail -"$excesso" | while read -r ficheiro; do
            rm -f "$ficheiro"
            echo -e "  ${AMARELO}Backup antigo removido:${RESET} $(basename "$ficheiro")"
        done
    fi
}

# Calcula tamanho legível de um ficheiro
_tamanho_legivel() {
    local ficheiro="$1"
    du -sh "$ficheiro" 2>/dev/null | cut -f1
}

# ============================================================
# FUNÇÕES PRINCIPAIS
# ============================================================

_fazer_backup() {
    cabecalho
    echo -e "  ${NEGRITO}BACKUP | CRIAR BACKUP AGORA${RESET}"
    separador

    local timestamp data hora nome_ficheiro caminho_backup
    timestamp=$(date '+%Y%m%d_%H%M%S')
    data=$(date '+%Y-%m-%d')
    hora=$(date '+%H:%M:%S')
    nome_ficheiro="backup_${timestamp}.tar.gz"
    caminho_backup="$BACKUP_DIR/$nome_ficheiro"

    echo -e "  A criar backup de todos os dados do sistema...\n"

    # Listar o que vai ser incluído
    local pastas_backup=()
    [ -d "$BASE/produtos" ]  && pastas_backup+=("$BASE/produtos")
    [ -d "$BASE/stock" ]     && pastas_backup+=("$BASE/stock")
    [ -d "$BASE/vendas" ]    && pastas_backup+=("$BASE/vendas")
    [ -d "$BASE/clientes" ]  && pastas_backup+=("$BASE/clientes")
    [ -d "$BASE/usuarios" ]  && pastas_backup+=("$BASE/usuarios")
    [ -d "$BASE/caixas" ]    && pastas_backup+=("$BASE/caixas")
    [ -d "$BASE/logs" ]      && pastas_backup+=("$BASE/logs")

    if [ "${#pastas_backup[@]}" -eq 0 ]; then
        echo -e "  ${VERMELHO}Nenhuma pasta encontrada para backup.${RESET}"
        sleep 2; return
    fi

    for pasta in "${pastas_backup[@]}"; do
        echo -e "  ${VERDE}✓${RESET} $(basename "$pasta")/"
    done

    echo ""

    # Criar o backup comprimido
    if tar -czf "$caminho_backup" "${pastas_backup[@]}" 2>/dev/null; then
        local tamanho
        tamanho=$(_tamanho_legivel "$caminho_backup")
        _log_backup "$nome_ficheiro" "$tamanho" "OK"
        _limpar_backups_antigos

        separador
        echo -e "  ${VERDE}[OK]${RESET} Backup criado com sucesso!"
        echo -e "  Ficheiro:  ${CIANO}${nome_ficheiro}${RESET}"
        echo -e "  Tamanho:   ${tamanho}"
        echo -e "  Guardado em: ${BASE}/backups/"
    else
        _log_backup "$nome_ficheiro" "0" "ERRO"
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao criar backup."
    fi

    echo -e "\n  Prima Enter..."; read -r
}

_listar_backups() {
    cabecalho
    echo -e "  ${NEGRITO}BACKUP | BACKUPS DISPONÍVEIS${RESET}"
    separador

    local backups
    backups=$(ls -1t "$BACKUP_DIR"/backup_*.tar.gz 2>/dev/null)

    if [ -z "$backups" ]; then
        echo -e "\n  ${AMARELO}Nenhum backup encontrado.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  %-35s %-10s %-20s\n" "FICHEIRO" "TAMANHO" "DATA/HORA"
    separador

    while read -r ficheiro; do
        local nome tamanho data_hora
        nome=$(basename "$ficheiro")
        tamanho=$(_tamanho_legivel "$ficheiro")
        # Extrair data/hora do nome: backup_YYYYMMDD_HHMMSS.tar.gz
        local raw="${nome#backup_}"; raw="${raw%.tar.gz}"
        local d="${raw:0:8}" h="${raw:9:6}"
        data_hora="${d:0:4}-${d:4:2}-${d:6:2} ${h:0:2}:${h:2:2}:${h:4:2}"
        printf "  %-35s %-10s %-20s\n" "$nome" "$tamanho" "$data_hora"
    done <<< "$backups"

    local total
    total=$(echo "$backups" | grep -c '.')
    separador
    echo -e "  Total: ${CIANO}${total}${RESET} backup(s) | Máximo configurado: ${CIANO}${BACKUP_MAX}${RESET}"
    echo -e "\n  Prima Enter..."; read -r
}

_restaurar_backup() {
    cabecalho
    echo -e "  ${NEGRITO}BACKUP | RESTAURAR BACKUP${RESET}"
    separador
    echo -e "  ${VERMELHO}⚠  ATENÇÃO: Restaurar substitui TODOS os dados actuais!${RESET}\n"

    local backups
    backups=$(ls -1t "$BACKUP_DIR"/backup_*.tar.gz 2>/dev/null)

    if [ -z "$backups" ]; then
        echo -e "  ${AMARELO}Nenhum backup disponível.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo -e "  Backups disponíveis:\n"
    local i=1
    while read -r ficheiro; do
        local nome tamanho
        nome=$(basename "$ficheiro")
        tamanho=$(_tamanho_legivel "$ficheiro")
        echo -e "  ${CIANO}${i})${RESET} $nome  (${tamanho})"
        i=$(( i + 1 ))
    done <<< "$backups"

    echo ""
    read -rp "  Número do backup a restaurar: " escolha

    if [[ ! "$escolha" =~ ^[0-9]+$ ]] || [ "$escolha" -lt 1 ]; then
        echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 2; return
    fi

    local ficheiro_escolhido
    ficheiro_escolhido=$(echo "$backups" | sed -n "${escolha}p")

    if [ -z "$ficheiro_escolhido" ]; then
        echo -e "  ${VERMELHO}Backup não encontrado.${RESET}"; sleep 2; return
    fi

    echo ""
    echo -e "  Backup seleccionado: ${NEGRITO}$(basename "$ficheiro_escolhido")${RESET}"
    read -rp "  Confirmar restauro? Isto apaga os dados actuais. (s/N): " conf
    [[ ! "$conf" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    echo -e "\n  A restaurar..."
    if tar -xzf "$ficheiro_escolhido" -C / 2>/dev/null; then
        log_acao "RESTAURAR_BACKUP" "Ficheiro:$(basename "$ficheiro_escolhido") por:$OPERADOR_USERNAME"
        echo -e "  ${VERDE}[OK]${RESET} Dados restaurados com sucesso!"
    else
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao restaurar backup."
    fi

    sleep 2
}

_configurar_cron() {
    cabecalho
    echo -e "  ${NEGRITO}BACKUP | CONFIGURAR BACKUP AUTOMÁTICO${RESET}"
    separador

    # Verificar se já existe cron configurado
    local cron_actual
    cron_actual=$(crontab -l 2>/dev/null | grep "catolica_market.*backup\|fase07_backup")

    if [ -n "$cron_actual" ]; then
        echo -e "  Cron actual:"
        echo -e "  ${CIANO}${cron_actual}${RESET}\n"
    else
        echo -e "  ${AMARELO}Nenhum backup automático configurado.${RESET}\n"
    fi

    echo -e "  Hora actual configurada: ${CIANO}${BACKUP_HORA}${RESET}"
    echo ""
    read -rp "  Nova hora (formato HH:MM, Enter para manter): " nova_hora

    if [ -n "$nova_hora" ]; then
        if [[ ! "$nova_hora" =~ ^([01][0-9]|2[0-3]):[0-5][0-9]$ ]]; then
            echo -e "  ${VERMELHO}Formato inválido. Use HH:MM (ex: 02:00).${RESET}"; sleep 2; return
        fi
        BACKUP_HORA="$nova_hora"
    fi

    local hora_h="${BACKUP_HORA%%:*}"
    local hora_m="${BACKUP_HORA##*:}"

    # Caminho do script de backup autónomo
    local script_backup="$BASE/scripts/fase07_backup.sh"

    # Criar script autónomo de backup (para o cron chamar sem o main)
    cat > "$BASE/scripts/backup_auto.sh" << BACKUP_SCRIPT
#!/bin/bash
BASE="$BASE"
LOG="$BASE/logs/sistema.log"
BACKUP_DIR="$BASE/backups"
BACKUP_MAX=$BACKUP_MAX
OPERADOR_USERNAME="cron"

mkdir -p "\$BACKUP_DIR"
timestamp=\$(date '+%Y%m%d_%H%M%S')
nome="backup_\${timestamp}.tar.gz"
pastas=()
for p in produtos stock vendas clientes usuarios caixas logs; do
    [ -d "\$BASE/\$p" ] && pastas+=("\$BASE/\$p")
done
if tar -czf "\$BACKUP_DIR/\$nome" "\${pastas[@]}" 2>/dev/null; then
    echo "\$(date '+%Y-%m-%d %H:%M:%S') | USER:cron | ACAO:BACKUP_AUTO | INFO:$\nome OK" >> "\$LOG"
    # Remover backups acima do máximo
    ls -1t "\$BACKUP_DIR"/backup_*.tar.gz 2>/dev/null | tail -n +\$(( BACKUP_MAX + 1 )) | xargs rm -f
fi
BACKUP_SCRIPT
    chmod +x "$BASE/scripts/backup_auto.sh"

    # Registar no crontab
    local nova_linha="${hora_m} ${hora_h} * * * bash $BASE/scripts/backup_auto.sh"
    # Remover linha antiga do cron relacionada com o sistema
    (crontab -l 2>/dev/null | grep -v "backup_auto.sh"; echo "$nova_linha") | crontab -

    log_acao "CONFIGURAR_CRON" "Backup automático agendado para ${BACKUP_HORA} por $OPERADOR_USERNAME"

    echo -e "\n  ${VERDE}[OK]${RESET} Backup automático configurado para as ${CIANO}${BACKUP_HORA}${RESET} diariamente."
    echo -e "  O sistema fará backup de todos os dados todos os dias a essa hora."
    sleep 3
}

_ver_log_backup() {
    cabecalho
    echo -e "  ${NEGRITO}BACKUP | HISTÓRICO DE BACKUPS${RESET}"
    separador

    if [ ! -f "$BACKUP_LOG" ] || [ "$(wc -l < "$BACKUP_LOG")" -le 1 ]; then
        echo -e "\n  ${AMARELO}Nenhum backup registado ainda.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  %-12s %-10s %-35s %-8s %-6s\n" "DATA" "HORA" "FICHEIRO" "TAMANHO" "ESTADO"
    separador

    while IFS=';' read -r data hora ficheiro tamanho estado; do
        local cor="$VERDE"
        [ "$estado" = "ERRO" ] && cor="$VERMELHO"
        printf "  %-12s %-10s %-35s %-8s " "$data" "$hora" "${ficheiro:0:35}" "$tamanho"
        echo -e "${cor}${estado}${RESET}"
    done < <(tail -n +2 "$BACKUP_LOG")

    echo -e "\n  Prima Enter..."; read -r
}

# ============================================================
# MENU — chamado pelo catolica_market.sh
# ============================================================
menu_backup() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}BACKUP & RECUPERAÇÃO${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Fazer backup agora"
        echo "  2) Listar backups disponíveis"
        echo "  3) Restaurar backup"
        echo "  4) Configurar backup automático (cron)"
        echo "  5) Histórico de backups"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _fazer_backup ;;
            2) _listar_backups ;;
            3) _restaurar_backup ;;
            4) _configurar_cron ;;
            5) _ver_log_backup ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
