#!/bin/bash
# ============================================================
# fase02_usuarios.sh — Católica Market
# Fase 02: Gestão de Utilizadores, Grupos & Permissões
#
# Os utilizadores são geridos INTERNAMENTE pelo sistema
# (CSV + hash de senha). Não são criados utilizadores Linux.
# Executar como root ou com sudo (necessário para permissões
# de pastas e escrita em /opt).
# ============================================================

# ── Importar módulo de produtos ─────────────────────────────
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODULO_PRODUTOS="$SCRIPT_DIR/fase03_catalogar_produtos.sh"

if [ -f "$MODULO_PRODUTOS" ]; then
    source "$MODULO_PRODUTOS"
    inicializar_modulo_produtos
else
    echo -e "${VERMELHO}[AVISO] Módulo de produtos não encontrado em: $MODULO_PRODUTOS${RESET}"
    echo -e "${AMARELO}As funções de gestão de produtos não estarão disponíveis.${RESET}"
    # Definir função substituta para evitar erros
    menu_gestao_produtos() {
        echo -e "  ${VERMELHO}Módulo de produtos não disponível.${RESET}"
        echo -e "  Certifique-se que o arquivo fase03_catalogo_produtos.sh está no mesmo diretório."
        sleep 2
    }
fi

# ── Diretórios base ─────────────────────────────────────────
BASE="/opt/catolica_market"
DADOS_USERS="$BASE/usuarios"
PASTA_SENHAS="$BASE/.senhas_seguras"   # pasta oculta, só root
CSV_USERS="$DADOS_USERS/usuarios.csv"
CSV_LOGINS="$BASE/logs/logins.csv"
LOG_SISTEMA="$BASE/logs/sistema.log"

# ── Grupos válidos do sistema ────────────────────────────────
GRUPOS_VALIDOS="gerentes logistica stock admin_market atendentes"

# ── Cores ────────────────────────────────────────────────────
VERDE="\e[32m"
VERMELHO="\e[31m"
AMARELO="\e[33m"
AZUL="\e[34m"
CIANO="\e[36m"
NEGRITO="\e[1m"
RESET="\e[0m"

# ── Controlo de login ────────────────────────────────────────
MAX_TENTATIVAS=3
TEMPO_BLOQUEIO=60

# ── Sessão activa ────────────────────────────────────────────
UTILIZADOR_ATUAL=""
GRUPO_ATUAL=""

# __ Variáveis de produtos ____________________________________
CATEGORIAS_PRODUTOS=("Alimentação" "Vestuário" "Bebidas" "Limpeza" "Hortifrutiadmin")

# ============================================================
# SETUP INICIAL
# ============================================================
setup_inicial() {
    mkdir -p "$DADOS_USERS" "$BASE/logs" "$PASTA_SENHAS"

    # Pasta de senhas acessível apenas por root
    chmod 700 "$PASTA_SENHAS"

    # Criar CSV de utilizadores se não existir
    if [ ! -f "$CSV_USERS" ]; then
        echo "ID;USERNAME;NOME_COMPLETO;GRUPO;DATA_CRIACAO;ESTADO" > "$CSV_USERS"
    fi

    # Criar CSV de logins se não existir
    if [ ! -f "$CSV_LOGINS" ]; then
        echo "DATA;HORA;USERNAME;GRUPO;ACAO;RESULTADO" > "$CSV_LOGINS"
    fi

    # ── Garantir utilizador gerente inicial ──────────────────
    # Verifica CSV e hash separadamente — funciona mesmo após
    # apagar o CSV ou o ficheiro de hash.
    local PASS_INICIAL="gerente123"

    # 1) Registar no CSV se não estiver
    if ! grep -q "^[^;]*;gerente;" "$CSV_USERS" 2>/dev/null; then
        local pid
        pid=$(proximo_id_usuario)
        echo "$pid;gerente;Gerente Principal;gerentes;$(date '+%Y-%m-%d');ativo" >> "$CSV_USERS"
        echo -e "${AMARELO}[INFO] Utilizador 'gerente' criado. Password: ${NEGRITO}${PASS_INICIAL}${RESET}"
        sleep 2
    fi

    # 2) Recriar hash da senha se não existir
    if [ ! -f "$PASTA_SENHAS/gerente.hash" ]; then
        guardar_senha_interna "gerente" "$PASS_INICIAL"
        echo -e "${AMARELO}[AVISO] Hash da password do 'gerente' recriado: ${NEGRITO}${PASS_INICIAL}${RESET}"
        sleep 2
    fi
}

# ============================================================
# FUNÇÕES UTILITÁRIAS
# ============================================================

log_sistema() {
    local acao="$1" info="$2"
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USER:${UTILIZADOR_ATUAL:-sistema} | ACAO:$acao | INFO:$info" >> "$LOG_SISTEMA"
}

log_login() {
    local user="$1" grupo="$2" acao="$3" resultado="$4"
    echo "$(date '+%Y-%m-%d');$(date '+%H:%M:%S');$user;$grupo;$acao;$resultado" >> "$CSV_LOGINS"
}

# Hash SHA-256 com salt
guardar_senha_interna() {
    local username="$1" password="$2"
    local salt hash
    salt=$(openssl rand -hex 8 2>/dev/null || echo "salt$(date +%s)")
    hash=$(echo -n "${salt}${password}" | sha256sum | awk '{print $1}')
    echo "${salt}:${hash}" > "$PASTA_SENHAS/${username}.hash"
    chmod 600 "$PASTA_SENHAS/${username}.hash"
}

verificar_senha_interna() {
    local username="$1" password="$2"
    local ficheiro="$PASTA_SENHAS/${username}.hash"
    [ ! -f "$ficheiro" ] && return 1
    local salt hash_guardado hash_calc
    salt=$(cut -d':' -f1 "$ficheiro")
    hash_guardado=$(cut -d':' -f2 "$ficheiro")
    hash_calc=$(echo -n "${salt}${password}" | sha256sum | awk '{print $1}')
    [ "$hash_calc" = "$hash_guardado" ]
}

# Leitura de password com asteriscos
ler_password() {
    local prompt="$1"
    local password="" char
    printf "%s" "$prompt"
    while IFS= read -r -s -n1 char; do
        if [[ -z "$char" ]]; then
            echo ""; break
        elif [[ "$char" == $'\x7f' ]]; then
            if [ -n "$password" ]; then
                password="${password%?}"
                printf "\b \b"
            fi
        else
            password+="$char"
            printf "*"
        fi
    done
    SENHA_LIDA="$password"
}

# Próximo ID sequencial
proximo_id_usuario() {
    local ultimo_id
    ultimo_id=$(tail -n +2 "$CSV_USERS" 2>/dev/null | cut -d';' -f1 | grep -E '^U[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo_id" ]; then
        echo "U001"
    else
        local num="${ultimo_id#U}"
        num=$((10#$num + 1))
        printf "U%03d" "$num"
    fi
}

# grep com âncora — evita falsos positivos (ex: "ana" em "joana")
usuario_existe_csv() {
    grep -q "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null
}

obter_grupo_usuario() {
    grep -m1 "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null | cut -d';' -f4
}

# Verifica se o utilizador tem estado "ativo"
usuario_ativo() {
    grep -m1 "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null | grep -q ";ativo$"
}

# ── Visual ───────────────────────────────────────────────────
cabecalho() {
    clear
    echo -e "${AZUL}${NEGRITO}"
    echo "  ╔══════════════════════════════════════════╗"
    echo "  ║         CATÓLICA MARKET — G'SUDO         ║"
    echo "  ╚══════════════════════════════════════════╝"
    echo -e "${RESET}"
}

separador() {
    echo -e "${CIANO}  ──────────────────────────────────────────${RESET}"
}

em_desenvolvimento() {
    echo -e "\n  ${AMARELO}[EM DESENVOLVIMENTO]${RESET} Será implementado nas próximas fases."
    echo -e "  Prima Enter para voltar..."
    read -r
}

# ============================================================
# SISTEMA DE LOGIN
# ============================================================
tela_login() {
    local tentativas=0
    local ficheiro_bloqueio="/tmp/.cm_bloqueio"

    while true; do
        cabecalho
        echo -e "  ${NEGRITO}AUTENTICAÇÃO DO SISTEMA${RESET}"
        separador

        # Verificar bloqueio por tempo
        if [ -f "$ficheiro_bloqueio" ]; then
            local bloqueado_em agora decorrido restante
            bloqueado_em=$(cat "$ficheiro_bloqueio")
            agora=$(date +%s)
            decorrido=$(( agora - bloqueado_em ))
            if [ "$decorrido" -lt "$TEMPO_BLOQUEIO" ]; then
                restante=$(( TEMPO_BLOQUEIO - decorrido ))
                echo -e "\n  ${VERMELHO}[BLOQUEADO]${RESET} Muitas tentativas falhadas."
                echo -e "  Aguarde ${AMARELO}${restante}${RESET} segundos.\n"
                sleep 3; continue
            else
                rm -f "$ficheiro_bloqueio"
                tentativas=0
            fi
        fi

        echo ""
        read -rp "  Utilizador: " username
        [ -z "$username" ] && { echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 1; continue; }

        ler_password "  Palavra-Passe:   "
        local password="$SENHA_LIDA"
        echo ""

        if ! usuario_existe_csv "$username"; then
            echo -e "  ${VERMELHO}[ERRO]${RESET} Utilizador não encontrado."
            log_login "$username" "-" "LOGIN" "FALHOU-inexistente"
            tentativas=$(( tentativas + 1 ))

        elif ! usuario_ativo "$username"; then
            echo -e "  ${VERMELHO}[ERRO]${RESET} Conta inativa. Contacte o administrador."
            log_login "$username" "$(obter_grupo_usuario "$username")" "LOGIN" "FALHOU-inativo"
            sleep 2; continue

        elif verificar_senha_interna "$username" "$password"; then
            rm -f "$ficheiro_bloqueio"
            tentativas=0
            UTILIZADOR_ATUAL="$username"
            GRUPO_ATUAL=$(obter_grupo_usuario "$username")
            log_login "$username" "$GRUPO_ATUAL" "LOGIN" "OK"
            log_sistema "LOGIN" "Utilizador '$username' entrou"
            echo -e "  ${VERDE}[OK]${RESET} Bem-vindo, ${NEGRITO}${username}${RESET} (${GRUPO_ATUAL})"
            sleep 1
            menu_principal
            continue

        else
            tentativas=$(( tentativas + 1 ))
            local restantes=$(( MAX_TENTATIVAS - tentativas ))
            echo -e "  ${VERMELHO}[ERRO]${RESET} Password incorreta. Restam: ${AMARELO}${restantes}${RESET}"
            log_login "$username" "$(obter_grupo_usuario "$username")" "LOGIN" "FALHOU-password"

            if [ "$tentativas" -ge "$MAX_TENTATIVAS" ]; then
                date +%s > "$ficheiro_bloqueio"
                echo -e "  ${VERMELHO}[BLOQUEADO]${RESET} Limite atingido. Aguarde ${AMARELO}${TEMPO_BLOQUEIO}s${RESET}."
                log_sistema "BLOQUEIO" "Utilizador '$username' bloqueado"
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
    log_login "$UTILIZADOR_ATUAL" "$GRUPO_ATUAL" "LOGOUT" "OK"
    log_sistema "LOGOUT" "Utilizador '$UTILIZADOR_ATUAL' saiu"
    echo -e "\n  ${CIANO}Até logo, ${NEGRITO}${UTILIZADOR_ATUAL}${RESET}${CIANO}!${RESET}"
    sleep 1
    UTILIZADOR_ATUAL=""
    GRUPO_ATUAL=""
}

# ============================================================
# MENU PRINCIPAL — redireciona por grupo
# ============================================================
menu_principal() {
    case "$GRUPO_ATUAL" in
        gerentes)     menu_gerente ;;
        admin_market) menu_admin ;;
        stock)        menu_stock ;;
        logistica)    menu_logistica ;;
        atendentes)   menu_atendente ;;
        *)
            echo -e "  ${VERMELHO}Grupo '$GRUPO_ATUAL' sem menu definido.${RESET}"
            sleep 2; fazer_logout ;;
    esac
}

# ============================================================
# MENU — GERENTE
# ============================================================
menu_gerente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU GERENTE${RESET}  |  ${CIANO}${UTILIZADOR_ATUAL}${RESET}"
        separador
        echo "  1) Gestão de Produtos"
        echo "  2) Controlo de Stock"
        echo "  3) Registo de Vendas"
        echo "  4) Cartão de Cliente"
        echo "  5) Relatórios e Auditoria"
        echo "  6) Gestão de Utilizadores"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) menu_gestao_produtos;;
            2|3|4|5) em_desenvolvimento ;;
            6) menu_gestao_utilizadores ;;
            0) fazer_logout; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ============================================================
# MENU — ADMINISTRADOR
# ============================================================
menu_admin() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU ADMINISTRADOR${RESET}  |  ${CIANO}${UTILIZADOR_ATUAL}${RESET}"
        separador
        echo "  1) Gestão de Utilizadores"
        echo "  2) Listar Grupos do Sistema"
        echo "  3) Backup e Manutenção"
        echo "  4) Configuração de Rede"
        echo "  5) Logs e Auditoria"
        echo "  6) Sistema de Ficheiros"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) menu_gestao_utilizadores ;;
            2) listar_grupos ;;
            3|4|5|6) em_desenvolvimento ;;
            0) fazer_logout; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ============================================================
# MENU — STOCK
# ============================================================
menu_stock() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU STOCK${RESET}  |  ${CIANO}${UTILIZADOR_ATUAL}${RESET}"
        separador
        echo "  1) Consultar Stock de Produto"
        echo "  2) Atualizar Quantidade"
        echo "  3) Alertas de Stock Mínimo"
        echo "  4) Registar Entrada de Mercadoria"
        echo "  5) Relatório de Stock"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1|2|3|4|5) em_desenvolvimento ;;
            0) fazer_logout; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ============================================================
# MENU — LOGÍSTICA
# ============================================================
menu_logistica() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU LOGÍSTICA${RESET}  |  ${CIANO}${UTILIZADOR_ATUAL}${RESET}"
        separador
        echo "  1) Sincronizar Dados entre Filiais"
        echo "  2) Estado da Rede"
        echo "  3) Transferir Ficheiro para Filial"
        echo "  4) Ver Logs de Sincronização"
        echo "  5) Configurar Filial Remota"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1|2|3|4|5) em_desenvolvimento ;;
            0) fazer_logout; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ============================================================
# MENU — ATENDENTE
# ============================================================
menu_atendente() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}MENU ATENDENTE${RESET}  |  ${CIANO}${UTILIZADOR_ATUAL}${RESET}"
        separador
        echo "  1) Registar Venda"
        echo "  2) Consultar Produto por Código"
        echo "  3) Verificar Cartão de Cliente"
        echo "  4) Aplicar Desconto de Cartão"
        separador
        echo "  0) Logout"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1|2|3|4) em_desenvolvimento ;;
            0) fazer_logout; return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ------------------------------------------------------------
# ============================================================
# GESTÃO DE UTILIZADORES
# ============================================================
menu_gestao_utilizadores() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}GESTÃO DE UTILIZADORES${RESET}"
        separador
        echo "  1) Criar Utilizador"
        echo "  2) Listar Utilizadores"
        echo "  3) Remover Utilizador"
        echo "  4) Alterar Password"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) criar_utilizador ;;
            2) listar_utilizadores ;;
            3) remover_utilizador ;;
            4) alterar_password_utilizador ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── Criar utilizador ─────────────────────────────────────────
criar_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}CRIAR UTILIZADOR${RESET}"
    separador

    read -rp "  Username:      " novo_user
    if [ -z "$novo_user" ]; then
        echo -e "  ${VERMELHO}Username obrigatório.${RESET}"; sleep 2; return
    fi
    if usuario_existe_csv "$novo_user"; then
        echo -e "  ${VERMELHO}Utilizador '$novo_user' já existe.${RESET}"; sleep 2; return
    fi
    # Validar: apenas letras, números e underscore
    if [[ ! "$novo_user" =~ ^[a-zA-Z0-9_]+$ ]]; then
        echo -e "  ${VERMELHO}Username inválido (use apenas letras, números e _).${RESET}"; sleep 2; return
    fi

    read -rp "  Nome completo: " nome_completo
    if [ -z "$nome_completo" ]; then
        echo -e "  ${VERMELHO}Nome obrigatório.${RESET}"; sleep 2; return
    fi

    echo ""
    echo -e "  Grupos: ${CIANO}gerentes | logistica | stock | admin_market | atendentes${RESET}"
    read -rp "  Grupo:         " grupo_escolhido
    if ! echo "$GRUPOS_VALIDOS" | grep -qw "$grupo_escolhido"; then
        echo -e "  ${VERMELHO}Grupo inválido.${RESET}"; sleep 2; return
    fi

    ler_password "  Password:      "
    local pass1="$SENHA_LIDA"
    ler_password "  Confirmar:     "
    local pass2="$SENHA_LIDA"
    echo ""

    if [ "$pass1" != "$pass2" ]; then
        echo -e "  ${VERMELHO}Passwords não coincidem.${RESET}"; sleep 2; return
    fi
    if [ "${#pass1}" -lt 4 ]; then
        echo -e "  ${VERMELHO}Password demasiado curta (mínimo 4 caracteres).${RESET}"; sleep 2; return
    fi

    # Guardar apenas no CSV e no ficheiro de hash — sem tocar no Linux
    guardar_senha_interna "$novo_user" "$pass1"
    local novo_id
    novo_id=$(proximo_id_usuario)
    echo "$novo_id;$novo_user;$nome_completo;$grupo_escolhido;$(date '+%Y-%m-%d');ativo" >> "$CSV_USERS"

    log_sistema "CRIAR_USER" "Utilizador '$novo_user' criado no grupo '$grupo_escolhido' por '$UTILIZADOR_ATUAL'"

    echo -e "\n  ${VERDE}[OK]${RESET} Utilizador ${NEGRITO}${novo_user}${RESET} criado!"
    echo -e "  ID: ${CIANO}${novo_id}${RESET} | Grupo: ${CIANO}${grupo_escolhido}${RESET}"
    echo -e "\n  Prima Enter para continuar..."; read -r
}

# ── Listar utilizadores ──────────────────────────────────────
listar_utilizadores() {
    cabecalho
    echo -e "  ${NEGRITO}LISTA DE UTILIZADORES${RESET}"
    separador

    local total
    total=$(tail -n +2 "$CSV_USERS" 2>/dev/null | grep -c '.' || echo 0)

    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum utilizador registado.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  ┌──────┬──────────────────────┬──────────────────────────────┬──────────────┬────────────┬────────┐\n"
    printf "  │ %-4s │ %-20s │ %-28s │ %-12s │ %-10s │ %-6s │\n" \
        "ID" "USERNAME" "NOME COMPLETO" "GRUPO" "DATA" "ESTADO"
    printf "  ├──────┼──────────────────────┼──────────────────────────────┼──────────────┼────────────┼────────┤\n"

    while IFS=';' read -r id user nome grupo data estado; do
        printf "  │ %-4s │ %-20s │ %-28s │ %-12s │ %-10s │ %-6s │\n" \
            "${id:0:4}" "${user:0:20}" "${nome:0:28}" "${grupo:0:12}" "${data:0:10}" "${estado:0:6}"
    done < <(tail -n +2 "$CSV_USERS")

    printf "  └──────┴──────────────────────┴──────────────────────────────┴──────────────┴────────────┴────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} utilizador(es)"
    echo -e "\n  Prima Enter para voltar..."; read -r
}

# ── Remover utilizador ───────────────────────────────────────
remover_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}REMOVER UTILIZADOR${RESET}"
    separador

    # Listar apenas usernames ativos (sem bloquear o fluxo)
    echo -e "  Utilizadores ativos:"
    tail -n +2 "$CSV_USERS" | grep ";ativo$" | cut -d';' -f2 | while read -r u; do
        echo "    - $u"
    done
    echo ""

    read -rp "  Username a remover: " user_rem

    if [ -z "$user_rem" ]; then
        echo -e "  ${VERMELHO}Username obrigatório.${RESET}"; sleep 2; return
    fi
    if [ "$user_rem" = "$UTILIZADOR_ATUAL" ]; then
        echo -e "  ${VERMELHO}Não pode remover a sua própria conta.${RESET}"; sleep 2; return
    fi
    if ! usuario_existe_csv "$user_rem"; then
        echo -e "  ${VERMELHO}Utilizador '$user_rem' não encontrado.${RESET}"; sleep 2; return
    fi

    read -rp "  Confirmar remoção de '$user_rem'? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    # Apagar hash de senha
    rm -f "$PASTA_SENHAS/${user_rem}.hash"

    # Marcar como inativo no CSV (preserva histórico de auditoria)
    sed -i "/^[^;]*;${user_rem};/s/;ativo$/;inativo/" "$CSV_USERS"

    log_sistema "REMOVER_USER" "Utilizador '$user_rem' removido por '$UTILIZADOR_ATUAL'"
    echo -e "\n  ${VERDE}[OK]${RESET} Utilizador '${user_rem}' desativado."
    sleep 2
}

# ── Alterar password ─────────────────────────────────────────
alterar_password_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}ALTERAR PASSWORD${RESET}"
    separador

    read -rp "  Username: " user_alt
    if ! usuario_existe_csv "$user_alt"; then
        echo -e "  ${VERMELHO}Utilizador não encontrado.${RESET}"; sleep 2; return
    fi

    ler_password "  Nova password:  "
    local pass1="$SENHA_LIDA"
    ler_password "  Confirmar:      "
    local pass2="$SENHA_LIDA"
    echo ""

    if [ "$pass1" != "$pass2" ]; then
        echo -e "  ${VERMELHO}Passwords não coincidem.${RESET}"; sleep 2; return
    fi
    if [ "${#pass1}" -lt 4 ]; then
        echo -e "  ${VERMELHO}Password demasiado curta.${RESET}"; sleep 2; return
    fi

    guardar_senha_interna "$user_alt" "$pass1"

    log_sistema "ALTERAR_PASS" "Password de '$user_alt' alterada por '$UTILIZADOR_ATUAL'"
    echo -e "\n  ${VERDE}[OK]${RESET} Password de '${user_alt}' actualizada."
    sleep 2
}

# ── Listar grupos (a partir do CSV, não do Linux) ────────────
listar_grupos() {
    cabecalho
    echo -e "  ${NEGRITO}GRUPOS DO SISTEMA${RESET}"
    separador
    printf "  %-20s %-10s\n" "GRUPO" "Nº MEMBROS"
    separador
    for grupo in $GRUPOS_VALIDOS; do
        local count
        count=$(tail -n +2 "$CSV_USERS" | grep ";${grupo};" | grep -c ";ativo$" || echo 0)
        printf "  %-20s %-10s\n" "$grupo" "$count"
    done
    separador
    echo -e "\n  Prima Enter para voltar..."; read -r
}

# ============================================================
# PONTO DE ENTRADA
# ============================================================
if [ "$EUID" -ne 0 ]; then
    echo -e "\e[31m[ERRO]\e[0m Execute como root: sudo bash fase02_usuarios.sh"
    exit 1
fi

setup_inicial
tela_login
