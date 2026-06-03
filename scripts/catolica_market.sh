#!/bin/bash
# ============================================================
# catolica_market.sh — Católica Market
# Script Principal — Fase 12
#
# Responsável: Toda a equipa
#
# Carrega os módulos de cada fase via source e gere:
#   - Login / Logout com SHA-256 + salt (Fase 02)
#   - Menus por perfil: admin, gerente, logistica, atendente
#   - Chamada aos módulos das fases seguintes
#
# Uso: sudo bash catolica_market.sh
# ============================================================

BASE="/opt/catolica_market"
LOG="$BASE/logs/sistema.log"

# ── Cores ────────────────────────────────────────────────────
VERDE="\e[32m"
VERMELHO="\e[31m"
AMARELO="\e[33m"
AZUL="\e[34m"
CIANO="\e[36m"
NEGRITO="\e[1m"
RESET="\e[0m"

# ── Sessão activa ────────────────────────────────────────────
OPERADOR_ID=""
OPERADOR_USERNAME=""
OPERADOR_NOME=""
OPERADOR_PERFIL=""

# ── Controlo de login ────────────────────────────────────────
MAX_TENTATIVAS=3
TEMPO_BLOQUEIO=60

# ============================================================
# CARREGAR MÓDULOS DAS FASES
# Cada fase é um ficheiro independente carregado aqui.
# Quando um membro terminar a sua fase, basta adicionar
# o source correspondente abaixo.
# ============================================================
_carregar_modulos() {
    local dir="$BASE/scripts"

    # Fase 02 — Utilizadores & Permissões (Indira) ✅
    if [ -f "$dir/fase02_usuarios.sh" ]; then
        source "$dir/fase02_usuarios.sh"
    else
        echo -e "${VERMELHO}[ERRO]${RESET} fase02_usuarios.sh não encontrado em $dir"
        exit 1
    fi

    # Fase 03 — Catálogo de Produtos (Amarildo) 🔄
    [ -f "$dir/fase03_produtos.sh" ]  && source "$dir/fase03_produtos.sh"

    # Fase 04 — Controlo de Stock (Amarildo + Joyce) 🔄
    [ -f "$dir/fase04_stock.sh" ]     && source "$dir/fase04_stock.sh"

    # Fase 05 — Caixas & Operadores (Joyce) 🔄
    [ -f "$dir/fase05_caixas.sh" ]    && source "$dir/fase05_caixas.sh"

    # Fase 06 — Cartão de Cliente (Indira + Manuel) 🔄
    [ -f "$dir/fase06_cartao.sh" ]    && source "$dir/fase06_cartao.sh"

    # Fase 07 — Backup Diário (Joyce + Etiene) 🔄
    [ -f "$dir/fase07_backup.sh" ]    && source "$dir/fase07_backup.sh"

    # Fase 08 — Limpeza do Sistema (Joyce) 🔄
    [ -f "$dir/fase08_limpeza.sh" ]   && source "$dir/fase08_limpeza.sh"

    # Fase 09 — Sistema de Ficheiros (Amarildo) 🔄
    [ -f "$dir/fase09_ficheiros.sh" ] && source "$dir/fase09_ficheiros.sh"

    # Fase 10 — Rede & Filiais (Manuel) 🔄
    [ -f "$dir/fase10_rede.sh" ]      && source "$dir/fase10_rede.sh"

    # Fase 11 — Auditoria & Logs (Etiene + Indira) 🔄
    [ -f "$dir/fase11_auditoria.sh" ] && source "$dir/fase11_auditoria.sh"
}

# ============================================================
# UTILITÁRIOS GLOBAIS
# ============================================================
log_acao() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | OP:${OPERADOR_ID:-SISTEMA} | ACAO:$1 | INFO:$2" >> "$LOG"
}

cabecalho() {
    clear
    echo -e "${AZUL}${NEGRITO}"
    echo "  ╔══════════════════════════════════════════╗"
    echo "  ║         CATÓLICA MARKET — SO I           ║"
    echo "  ╚══════════════════════════════════════════╝"
    echo -e "${RESET}"
}

separador() {
    echo -e "${CIANO}  ──────────────────────────────────────────${RESET}"
}

# Chamada quando um módulo ainda não foi implementado
modulo_indisponivel() {
    local fase="$1" responsavel="$2"
    echo -e "\n  ${AMARELO}[EM DESENVOLVIMENTO]${RESET}"
    echo -e "  Módulo: ${NEGRITO}${fase}${RESET}"
    echo -e "  Responsável: ${CIANO}${responsavel}${RESET}"
    echo -e "\n  Prima Enter para voltar..."
    read -r
}

# ============================================================
# LOGIN
# ============================================================
fazer_login() {
    local tentativas=0
    local bloqueio="/tmp/.cm_bloqueio"

    while true; do
        cabecalho
        echo -e "  ${NEGRITO}LOGIN DO SISTEMA${RESET}"
        separador

        # Verificar bloqueio
        if [ -f "$bloqueio" ]; then
            local bloqueado_em agora decorrido restante
            bloqueado_em=$(cat "$bloqueio")
            agora=$(date +%s)
            decorrido=$(( agora - bloqueado_em ))
            if [ "$decorrido" -lt "$TEMPO_BLOQUEIO" ]; then
                restante=$(( TEMPO_BLOQUEIO - decorrido ))
                echo -e "\n  ${VERMELHO}[BLOQUEADO]${RESET} Demasiadas tentativas falhadas."
                echo -e "  Aguarde ${AMARELO}${restante}s${RESET}.\n"
                sleep 3; continue
            else
                rm -f "$bloqueio"
                tentativas=0
            fi
        fi

        echo ""
        read -rp "  Utilizador: " username
        [ -z "$username" ] && { echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 1; continue; }

        # Usa a leitura com asteriscos da fase02
        _ler_password "  Password:   "
        local password="$SENHA_LIDA"
        echo ""

        if ! usuario_existe_csv "$username"; then
            echo -e "  ${VERMELHO}[ERRO]${RESET} Utilizador não encontrado."
            log_acao "LOGIN_FALHOU" "Utilizador '$username' inexistente"
            tentativas=$(( tentativas + 1 ))

        elif ! usuario_ativo "$username"; then
            echo -e "  ${VERMELHO}[ERRO]${RESET} Conta inactiva. Contacte o administrador."
            log_acao "LOGIN_FALHOU" "Conta '$username' inactiva"
            sleep 2; continue

        elif verificar_senha_interna "$username" "$password"; then
            # Login bem-sucedido
            rm -f "$bloqueio"
            tentativas=0
            OPERADOR_USERNAME="$username"
            OPERADOR_PERFIL=$(obter_grupo_usuario "$username")
            OPERADOR_NOME=$(grep -m1 "^[^;]*;${username};" "$CSV_USERS" | cut -d';' -f3)
            OPERADOR_ID=$(grep -m1 "^[^;]*;${username};" "$CSV_USERS" | cut -d';' -f1)
            log_acao "LOGIN" "Sessão iniciada — perfil: $OPERADOR_PERFIL"
            echo -e "  ${VERDE}[OK]${RESET} Bem-vindo, ${NEGRITO}${OPERADOR_NOME}${RESET}!"
            sleep 1
            return 0

        else
            tentativas=$(( tentativas + 1 ))
            local restantes=$(( MAX_TENTATIVAS - tentativas ))
            echo -e "  ${VERMELHO}[ERRO]${RESET} Password incorrecta. Restam: ${AMARELO}${restantes}${RESET}"
            log_acao "LOGIN_FALHOU" "Password errada para '$username'"

            if [ "$tentativas" -ge "$MAX_TENTATIVAS" ]; then
                date +%s > "$bloqueio"
                echo -e "  ${VERMELHO}[BLOQUEADO]${RESET} Limite atingido. Aguarde ${AMARELO}${TEMPO_BLOQUEIO}s${RESET}."
                log_acao "BLOQUEIO" "Utilizador '$username' bloqueado"
                sleep 3; continue
            fi
        fi

        sleep 1
    done
}

# ============================================================
# LOGOUT
# ============================================================
fazer_logout() {
    log_acao "LOGOUT" "Sessão terminada — $OPERADOR_NOME ($OPERADOR_PERFIL)"
    echo -e "\n  ${CIANO}Até logo, ${NEGRITO}${OPERADOR_NOME}${RESET}${CIANO}!${RESET}"
    OPERADOR_ID=""
    OPERADOR_USERNAME=""
    OPERADOR_NOME=""
    OPERADOR_PERFIL=""
    sleep 1
    fazer_login
    abrir_menu
}

# ============================================================
# MENUS POR PERFIL
# ============================================================

# ── ADMIN ────────────────────────────────────────────────────
# Responsabilidades: utilizadores, logs, backup, limpeza, rede, auditoria
menu_admin() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU ADMINISTRADOR${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Gestão de utilizadores"
        echo "  2) Ver logs do sistema"
        echo "  3) Backup manual"
        echo "  4) Limpeza do sistema"
        echo "  5) Configurar rede"
        echo "  6) Auditoria interna"
        echo "  7) Cartao de cliente"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) menu_gestao_utilizadores ;;
            2) _ver_logs ;;
            3) if declare -f menu_backup &>/dev/null; then
                   menu_backup
               else
                   modulo_indisponivel "Fase 07 — Backup" "Joyce + Etiene"
               fi ;;
            4) if declare -f menu_limpeza &>/dev/null; then
                   menu_limpeza
               else
                   modulo_indisponivel "Fase 08 — Limpeza" "Joyce"
               fi ;;
            5) if declare -f menu_rede &>/dev/null; then
                   menu_rede
               else
                   modulo_indisponivel "Fase 10 — Rede" "Manuel"
               fi ;;
            6) if declare -f menu_auditoria &>/dev/null; then
                   menu_auditoria
               else
                   modulo_indisponivel "Fase 11 — Auditoria" "Etiene + Indira"
               fi ;;
            7) if declare -f menu_cartao &>/dev/null; then
                   menu_cartao
               else
                   modulo_indisponivel "Fase 06 - Cartao de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_logout ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── GERENTE ──────────────────────────────────────────────────
# Responsabilidades: relatório de vendas, logística (emergência),
#                    auditoria interna
# NOTA: gestão de utilizadores removida — exclusividade do Admin
#       para evitar criação de contas falsas
menu_gerente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU GERENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Relatório de vendas do dia"
        echo "  2) Histórico de caixa"
        echo "  3) Logística (emergência)"
        echo "  4) Auditoria interna"
        echo "  5) Cartao de cliente"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) if declare -f _relatorio_dia &>/dev/null; then
                   _relatorio_dia
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            2) if declare -f _historico_caixa &>/dev/null; then
                   _historico_caixa
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            3) if declare -f menu_stock &>/dev/null; then
                   menu_stock
               else
                   modulo_indisponivel "Fase 04 — Stock" "Amarildo + Joyce"
               fi ;;
            4) if declare -f menu_auditoria &>/dev/null; then
                   menu_auditoria
               else
                   modulo_indisponivel "Fase 11 — Auditoria" "Etiene + Indira"
               fi ;;
            5) if declare -f menu_cartao &>/dev/null; then
                   menu_cartao
               else
                   modulo_indisponivel "Fase 06 - Cartao de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_logout ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── LOGÍSTICA ────────────────────────────────────────────────
# Responsabilidades: catálogo de produtos, controlo de stock
#                    completo, alertas de rotura
menu_logistica() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU LOGÍSTICA${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Catálogo de produtos"
        echo "  2) Controlo de stock"
        echo "  3) Alertas de stock mínimo"
        echo "  4) Cartao de cliente"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) if declare -f menu_produtos &>/dev/null; then
                   menu_produtos
               else
                   modulo_indisponivel "Fase 03 — Produtos" "Amarildo"
               fi ;;
            2) if declare -f menu_stock &>/dev/null; then
                   menu_stock
               else
                   modulo_indisponivel "Fase 04 — Stock" "Amarildo + Joyce"
               fi ;;
            3) if declare -f _alertas_stock &>/dev/null; then
                   _alertas_stock
               else
                   modulo_indisponivel "Fase 04 — Stock" "Amarildo + Joyce"
               fi ;;
            4) if declare -f menu_cartao &>/dev/null; then
                   menu_cartao
               else
                   modulo_indisponivel "Fase 06 - Cartao de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_logout ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── ATENDENTE ────────────────────────────────────────────────
# Responsabilidades: abrir/fechar caixa, registar vendas,
#                    consultar histórico da sua caixa
menu_atendente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU ATENDENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"

        # Mostrar estado da caixa directamente no menu
        if declare -f _id_caixa_aberta &>/dev/null; then
            local id_aberta
            id_aberta=$(_id_caixa_aberta)
            if [ -n "$id_aberta" ]; then
                echo -e "  Caixa activa: ${VERDE}${id_aberta}${RESET}"
            else
                echo -e "  Caixa activa: ${VERMELHO}Nenhuma${RESET}"
            fi
        fi

        separador
        echo "  1) Abrir caixa"
        echo "  2) Fechar caixa"
        echo "  3) Registar venda"
        echo "  4) Histórico da minha caixa"
        echo "  5) Relatório do dia"
        echo "  6) Cartao de cliente"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) if declare -f _abrir_caixa &>/dev/null; then
                   _abrir_caixa
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            2) if declare -f _fechar_caixa &>/dev/null; then
                   _fechar_caixa
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            3) if declare -f _registar_venda &>/dev/null; then
                   _registar_venda
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            4) if declare -f _historico_caixa &>/dev/null; then
                   _historico_caixa
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            5) if declare -f _relatorio_dia &>/dev/null; then
                   _relatorio_dia
               else
                   modulo_indisponivel "Fase 05 — Caixas" "Joyce"
               fi ;;
            6) if declare -f menu_cartao &>/dev/null; then
                   menu_cartao
               else
                   modulo_indisponivel "Fase 06 - Cartao de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_logout ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── Ver logs (nativo do main) ────────────────────────────────
_ver_logs() {
    cabecalho
    echo -e "  ${NEGRITO}ÚLTIMAS 30 ENTRADAS DO LOG${RESET}"
    separador
    echo ""
    tail -30 "$LOG" 2>/dev/null || echo -e "  ${AMARELO}Log ainda vazio.${RESET}"
    echo ""
    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# ============================================================
# ROTEADOR DE MENUS
# ============================================================
abrir_menu() {
    case "$OPERADOR_PERFIL" in
        admin)     menu_admin ;;
        gerente)   menu_gerente ;;
        logistica) menu_logistica ;;
        atendente) menu_atendente ;;
        *)
            echo -e "  ${VERMELHO}Perfil '$OPERADOR_PERFIL' não reconhecido.${RESET}"
            sleep 2; fazer_logout ;;
    esac
}

# ============================================================
# PONTO DE ENTRADA
# ============================================================
if [ "$EUID" -ne 0 ]; then
    echo -e "${VERMELHO}[ERRO]${RESET} Execute como root: sudo bash catolica_market.sh"
    exit 1
fi

mkdir -p "$BASE/scripts" "$BASE/logs"

_carregar_modulos
setup_usuarios   # inicializa CSV e utilizador admin (Fase 02)
fazer_login
abrir_menu
