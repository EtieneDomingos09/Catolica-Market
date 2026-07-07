#!/bin/bash
# ============================================================
# catolica_market.sh — Católica Market
# Script Principal 
#
# Responsável: Toda a equipa
#
# Carrega os módulos de cada fase via source e gere:
#   - Entrada / Saída com SHA-256 + salt (Fase 02)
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

# ── Controlo de entrada ──────────────────────────────────────
MAX_TENTATIVAS=3
TEMPO_BLOQUEIO=60

# ============================================================
# CTRL+C — Confirmação antes de sair
# O utilizador nunca sai acidentalmente do sistema.
# ============================================================
_confirmar_saida() {
    echo ""
    echo -ne "  ${AMARELO}Você deseja sair realmente? (s/N): ${RESET}"
    read -r resposta
    
    case "${resposta,,}" in
        n|não)
            #echo -e "  ${VERDE}A voltar ao login...${RESET}"
            sleep 1
            fazer_entrada
            return 0
            ;;
        *)
            # Qualquer outra coisa (s, sim, ou ENTER vazio) sai
            echo ""
            echo -e "  ${AMARELO}A encerrar o sistema...${RESET}"
            if [ -n "$OPERADOR_USERNAME" ]; then
                log_acao "SAIDA_FORCADA" "Sessão terminada por Ctrl+C — $OPERADOR_NOME ($OPERADOR_PERFIL)"
            fi
            sleep 1
            exit 0
            ;;
    esac
    
    # Restaurar trap de protecção
    trap '_confirmar_saida' INT
}

# Activar protecção Ctrl+C logo no arranque
trap '_confirmar_saida' INT

# ============================================================
# CARREGAR MÓDULOS DAS FASES
# Cada fase é um ficheiro independente carregado aqui.
# Quando um membro terminar a sua fase, basta adicionar
# o source correspondente abaixo.
# ============================================================
_carregar_modulos() {
    local dir="$BASE/scripts"

    # Fase 02 — Utilizadores & Permissões (Indira) 
    if [ -f "$dir/fase02_usuarios.sh" ]; then
        source "$dir/fase02_usuarios.sh"
    else
        echo -e "${VERMELHO}[ERRO]${RESET} fase02_usuarios.sh não encontrado em $dir"
        exit 1
    fi

    # Verificar que a fase02 exportou a variável crítica
    if [ -z "$CSV_USERS" ]; then
        echo -e "${VERMELHO}[ERRO]${RESET} CSV_USERS não definido pela fase02. Verifique fase02_usuarios.sh"
        exit 1
    fi

    # Fase 03 — Catálogo de Produtos (Amarildo) 
    [ -f "$dir/fase03_produtos.sh" ]  && source "$dir/fase03_produtos.sh"

    # Fase 04 — Controlo de Stock (Amarildo + Joyce) 
    [ -f "$dir/fase04_stock.sh" ]     && source "$dir/fase04_stock.sh"

    # Fase 05 — Caixas & Operadores (Joyce) 
    [ -f "$dir/fase05_caixas.sh" ]    && source "$dir/fase05_caixas.sh"

    # Fase 06 — Cartão de Cliente (Indira + Manuel) 
    [ -f "$dir/fase06_cartao.sh" ]    && source "$dir/fase06_cartao.sh"

    # Fase 07 — Cópia de Segurança Diária (Joyce + Etiene) 
    [ -f "$dir/fase07_backup.sh" ]    && source "$dir/fase07_backup.sh"

    # Fase 08 — Limpeza do Sistema (Joyce) 
    [ -f "$dir/fase08_limpeza.sh" ]   && source "$dir/fase08_limpeza.sh"

    # Fase 09 — Sistema de Ficheiros (Amarildo) 
    [ -f "$dir/fase09_ficheiros.sh" ] && source "$dir/fase09_ficheiros.sh"

    # Fase 10 — Rede & Filiais (Manuel) 
    [ -f "$dir/fase10_rede.sh" ]      && source "$dir/fase10_rede.sh"

    # Fase 11 — Auditoria & Registos (Etiene + Indira) 
    [ -f "$dir/fase11_auditoria.sh" ] && source "$dir/fase11_auditoria.sh"
}

# ============================================================
# UTILITÁRIOS GLOBAIS
# ============================================================
log_acao() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') | OP:${OPERADOR_ID:-SISTEMA} | ACAO:$1 | INFO:$2" >> "$LOG"
}

centralizar() {
    local texto="$1"
    local largura=$(tput cols)
    local comprimento=${#texto}

    # Remove códigos ANSI do cálculo (cores)
    local limpo
    limpo=$(echo -e "$texto" | sed 's/\x1B\[[0-9;]*[mK]//g')
    comprimento=${#limpo}

    local espacos=$(( (largura - comprimento) / 2 ))
    (( espacos < 0 )) && espacos=0

    printf "%*s%s\n" "$espacos" "" "$(echo -e "$texto")"
}

cabecalho() {
    clear
    echo -e "${AZUL}${NEGRITO}"
    echo " *************************************************************************"
    echo ""
    echo "      ██████╗ █████╗ ████████╗ ██████╗ ██╗      ██╗ ██████╗ █████╗ "
    echo "     ██╔════╝██╔══██╗╚══██╔══╝██╔═══██╗██║      ██║██╔════╝██╔══██╗"
    echo "     ██║     ███████║   ██║   ██║   ██║██║      ██║██║     ███████║"
    echo "     ██║     ██╔══██║   ██║   ██║   ██║██║      ██║██║     ██╔══██║"
    echo "     ╚██████╗██║  ██║   ██║   ╚██████╔╝███████╗ ██║╚██████╗██║  ██║"
    echo "      ╚═════╝╚═╝  ╚═╝   ╚═╝    ╚═════╝ ╚══════╝ ╚═╝ ╚═════╝╚═╝  ╚═╝"

    echo ""

    echo "         ███╗   ███╗ █████╗ ██████╗ ██╗  ██╗███████╗████████╗"
    echo "         ████╗ ████║██╔══██╗██╔══██╗██║ ██╔╝██╔════╝╚══██╔══╝"
    echo "         ██╔████╔██║███████║██████╔╝█████╔╝ █████╗     ██║   "
    echo "         ██║╚██╔╝██║██╔══██║██╔══██╗██╔═██╗ ██╔══╝     ██║   "
    echo "         ██║ ╚═╝ ██║██║  ██║██║  ██║██║  ██╗███████╗   ██║   "
    echo "         ╚═╝     ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝╚═╝  ╚═╝╚══════╝   ╚═╝   "

    echo ""
    echo "                    Sistema de Gestão Comercial"
    echo ""
    echo " *************************************************************************"
    echo -e "${RESET}"
}


cabecalho_centro() {
    clear
    centralizar "${AZUL}${NEGRITO}"
    centralizar "╔══════════════════════════════════════════╗"
    centralizar "║              CATÓLICA MARKET             ║"
    centralizar "╚══════════════════════════════════════════╝"
    centralizar "${RESET}"
}

separador() {
    echo -e "${CIANO}  ────────────────────────────────────────────────────────────────────────${RESET}"
}

separador_centro() {
    centralizar "${CIANO} ───────────────────────────────────────────────────${RESET}"
}

cancelar_operacao() {
    echo ""
    echo -e "  ${AMARELO}Operação cancelada.${RESET}"
    sleep 1
    return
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
# ENTRADA NO SISTEMA
# ============================================================
fazer_entrada() {
    local tentativas=0
    local bloqueio="/tmp/.cm_bloqueio"

    while true; do
        cabecalho
        echo -e "                         ${NEGRITO}ENTRAR NO SISTEMA${RESET}"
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

        _ler_password "  Senha:    "
        local password="$SENHA_LIDA"
        echo ""

        # ── Validação unificada — não revelar qual campo está errado ──
        local entrada_valida=0

        if usuario_existe_csv "$username" && usuario_ativo "$username" \
            && verificar_senha_interna "$username" "$password"; then
            entrada_valida=1
        fi

        if [ "$entrada_valida" -eq 1 ]; then
            # Entrada bem-sucedida
            rm -f "$bloqueio"
            tentativas=0
            OPERADOR_USERNAME="$username"
            OPERADOR_PERFIL=$(obter_grupo_usuario "$username")
            OPERADOR_NOME=$(grep -m1 "^[^;]*;${username};" "$CSV_USERS" | cut -d';' -f3)
            OPERADOR_ID=$(grep -m1 "^[^;]*;${username};" "$CSV_USERS" | cut -d';' -f1)
            log_acao "ENTRADA" "Sessão iniciada — perfil: $OPERADOR_PERFIL"
            _registar_acesso_csv "$username" "$OPERADOR_PERFIL" "ENTRADA" "OK"

            echo -e "  ${VERDE}[OK]${RESET} Bem-vindo, ${NEGRITO}${OPERADOR_NOME}${RESET}!"
            sleep 1
            return 0

        else
            # Conta inactiva — caso especial que não revela o username
            if usuario_existe_csv "$username" && ! usuario_ativo "$username"; then
                echo -e "  ${VERMELHO}[ERRO]${RESET} Conta suspensa. Contacte o administrador."
                log_acao "ENTRADA_FALHOU" "Conta '$username' inactiva"
                _registar_acesso_csv "$username" "" "ENTRADA" "CONTA_INACTIVA"
                sleep 2; continue
            fi

            # Mensagem genérica — não revela se o utilizador existe ou se foi a password
            tentativas=$(( tentativas + 1 ))
            local restantes=$(( MAX_TENTATIVAS - tentativas ))
            echo -e "  ${VERMELHO}[ERRO]${RESET} Utilizador ou password incorrectos."
            [ "$restantes" -gt 0 ] && \
                echo -e "  Tentativas restantes: ${AMARELO}${restantes}${RESET}"
            log_acao "ENTRADA_FALHOU" "Credenciais inválidas para '$username'"
            _registar_acesso_csv "$username" "" "ENTRADA" "FALHOU"

            if [ "$tentativas" -ge "$MAX_TENTATIVAS" ]; then
                date +%s > "$bloqueio"
                echo -e "  ${VERMELHO}[BLOQUEADO]${RESET} Limite atingido. Aguarde ${AMARELO}${TEMPO_BLOQUEIO}s${RESET}."
                log_acao "BLOQUEIO" "Utilizador '$username' bloqueado"
                sleep 3; continue
            fi
        fi

        sleep 3
    done
}

# ============================================================
# SAÍDA DO SISTEMA
# ============================================================
fazer_saida() {
    log_acao "SAIDA" "Sessão terminada — $OPERADOR_NOME ($OPERADOR_PERFIL)"
    _registar_acesso_csv "$OPERADOR_USERNAME" "$OPERADOR_PERFIL" "SAIDA" "OK"
    echo -e "\n  ${CIANO}Até logo, ${NEGRITO}${OPERADOR_NOME}${RESET}${CIANO}!${RESET}"
    OPERADOR_ID=""
    OPERADOR_USERNAME=""
    OPERADOR_NOME=""
    OPERADOR_PERFIL=""
    sleep 1
    # Não chama nada — o loop principal no ponto de entrada retoma
}

# ============================================================
# MENUS POR PERFIL
# ============================================================

# ── ADMIN ────────────────────────────────────────────────────
menu_admin() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}PAINEL ADMINISTRADOR${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Gestão de utilizadores"
        echo "  2) Logs do sistema"
        echo "  3) Backup manual"
        echo "  4) Limpeza do sistema"
        echo "  5) Configurar rede"
        echo "  6) Auditoria interna"
        separador
        echo "  0) Sair"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) if declare -f menu_gestao_utilizadores &>/dev/null; then
                   menu_gestao_utilizadores "admin"
               else
                   modulo_indisponivel "Fase 02 — Utilizadores" "Indira"
               fi ;;
            2) _ver_registos ;;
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
            0) fazer_saida; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── GERENTE ──────────────────────────────────────────────────
menu_gerente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}PAINEL GERENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Relatório de vendas do dia"
        echo "  2) Histórico de caixa"
        echo "  3) Logística"
        echo "  4) Auditoria interna"
        echo "  5) Cartão de cliente"
        separador
        echo "  0) Sair"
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
                   modulo_indisponivel "Fase 06 — Cartão de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_saida; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── LOGÍSTICA ────────────────────────────────────────────────
menu_logistica() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}PAINEL LOGÍSTICA${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"
        separador
        echo "  1) Catálogo de produtos"
        echo "  2) Controlo de stock"
        echo "  3) Alertas de stock mínimo"
        echo "  4) Cartão de cliente"
        separador
        echo "  0) Sair"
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
                   modulo_indisponivel "Fase 06 — Cartão de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_saida; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── ATENDENTE ────────────────────────────────────────────────
menu_atendente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}PAINEL ATENDENTE${RESET}  |  ${CIANO}${OPERADOR_NOME}${RESET}"

        # Mostrar estado da caixa directamente no painel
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
        echo "  6) Cartão de cliente"
        separador
        echo "  0) Sair"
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
                   modulo_indisponivel "Fase 06 — Cartão de Cliente" "Indira + Manuel"
               fi ;;
            0) fazer_saida; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── Ver registos (nativo do main) ───────────────────────────
_ver_registos() {
    cabecalho
    echo -e "  ${NEGRITO}ÚLTIMAS 30 ENTRADAS DO REGISTO${RESET}"
    separador
    echo ""
    tail -30 "$LOG" 2>/dev/null || echo -e "  ${AMARELO}Registo ainda vazio.${RESET}"
    echo ""
    separador
    echo -e "  Prima Enter para voltar..."; read -r
}

# ============================================================
# ROTEADOR DE PAINÉIS
# ============================================================
abrir_painel() {
    case "$OPERADOR_PERFIL" in
        admin)     menu_admin ;;
        gerente)   menu_gerente ;;
        logistica) menu_logistica ;;
        atendente) menu_atendente ;;
        *)
            echo -e "  ${VERMELHO}Perfil '$OPERADOR_PERFIL' não reconhecido. A terminar sessão.${RESET}"
            log_acao "ERRO_PERFIL" "Perfil '$OPERADOR_PERFIL' inválido para '$OPERADOR_USERNAME'"
            sleep 2
            fazer_saida ;;
    esac
}

# ============================================================
# PONTO DE ENTRADA
# ============================================================
# if [ "$EUID" -ne 0 ]; then
#    echo -e "${VERMELHO}[ERRO]${RESET} Execute como administrador: sudo bash catolica_market.sh"
#   exit 1
# fi

mkdir -p "$BASE/scripts" "$BASE/logs"

_carregar_modulos
setup_usuarios   # inicializa CSV e utilizador admin (Fase 02)

# Loop principal — elimina recursividade no logout
# fazer_saida limpa as variáveis de sessão e retorna aqui
while true; do
    fazer_entrada
    abrir_painel
done
