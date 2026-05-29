#!/bin/bash
# ============================================================
# fase02_usuarios.sh — Católica Market
# Fase 02: Gestão de Utilizadores, Grupos & Permissões
#
# Responsável: Indira
#
# Este ficheiro é uma BIBLIOTECA — não tem ponto de entrada
# próprio. É carregado pelo catolica_market.sh via source.
#
# Expõe:
#   - setup_usuarios()          → chamada no arranque do main
#   - menu_gestao_utilizadores() → chamada pelos menus de admin/gerente
#   - Funções de autenticação usadas pelo main:
#       verificar_senha_interna(), guardar_senha_interna(),
#       usuario_existe_csv(), usuario_ativo(), obter_grupo_usuario()
# ============================================================

# ── Caminhos (herdam o BASE definido no main) ────────────────
DADOS_USERS="$BASE/usuarios"
PASTA_SENHAS="$BASE/.senhas_seguras"
CSV_USERS="$DADOS_USERS/usuarios.csv"
CSV_LOGINS="$BASE/logs/logins.csv"

# ── Perfis válidos (alinhados com o main) ───────────────────
PERFIS_VALIDOS="admin gerente logistica atendente"

# ============================================================
# SETUP — chamado pelo main no arranque
# ============================================================
setup_usuarios() {
    mkdir -p "$DADOS_USERS" "$BASE/logs" "$PASTA_SENHAS"
    chmod 700 "$PASTA_SENHAS"

    # CSV de utilizadores
    if [ ! -f "$CSV_USERS" ]; then
        echo "ID;USERNAME;NOME_COMPLETO;PERFIL;DATA_CRIACAO;ESTADO" > "$CSV_USERS"
    fi

    # CSV de logins
    if [ ! -f "$CSV_LOGINS" ]; then
        echo "DATA;HORA;USERNAME;PERFIL;ACAO;RESULTADO" > "$CSV_LOGINS"
    fi

    # ── Utilizador admin inicial ─────────────────────────────
    local PASS_INICIAL="admin123"

    # 1) Registar no CSV se não existir
    if ! grep -q "^[^;]*;admin;" "$CSV_USERS" 2>/dev/null; then
        local pid
        pid=$(_proximo_id)
        echo "$pid;admin;Administrador;admin;$(date '+%Y-%m-%d');ativo" >> "$CSV_USERS"
        echo -e "${AMARELO}[INFO] Utilizador 'admin' criado. Password: ${NEGRITO}${PASS_INICIAL}${RESET}"
        sleep 2
    fi

    # 2) Recriar hash se não existir (resistente a reinstalação)
    if [ ! -f "$PASTA_SENHAS/admin.hash" ]; then
        guardar_senha_interna "admin" "$PASS_INICIAL"
        echo -e "${AMARELO}[AVISO] Hash do 'admin' recriado. Password: ${NEGRITO}${PASS_INICIAL}${RESET}"
        sleep 2
    fi
}

# ============================================================
# FUNÇÕES DE AUTENTICAÇÃO
# (usadas pelo catolica_market.sh — não remover)
# ============================================================

# Guarda senha com SHA-256 + salt aleatório
guardar_senha_interna() {
    local username="$1" password="$2"
    local salt hash
    salt=$(openssl rand -hex 8 2>/dev/null || echo "salt$(date +%s)")
    hash=$(echo -n "${salt}${password}" | sha256sum | awk '{print $1}')
    echo "${salt}:${hash}" > "$PASTA_SENHAS/${username}.hash"
    chmod 600 "$PASTA_SENHAS/${username}.hash"
}

# Verifica senha contra o hash guardado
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

# Verifica se utilizador existe no CSV (com âncora — evita falsos positivos)
usuario_existe_csv() {
    grep -q "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null
}

# Obtém o perfil do utilizador
obter_grupo_usuario() {
    grep -m1 "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null | cut -d';' -f4
}

# Verifica se a conta está activa
usuario_ativo() {
    grep -m1 "^[^;]*;${1};" "$CSV_USERS" 2>/dev/null | grep -q ";ativo$"
}

# ============================================================
# FUNÇÕES INTERNAS
# ============================================================

_proximo_id() {
    local ultimo_id
    ultimo_id=$(tail -n +2 "$CSV_USERS" 2>/dev/null \
        | cut -d';' -f1 | grep -E '^U[0-9]+$' | sort | tail -1)
    if [ -z "$ultimo_id" ]; then
        echo "U001"
    else
        local num="${ultimo_id#U}"
        num=$((10#$num + 1))
        printf "U%03d" "$num"
    fi
}

_ler_password() {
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

# ============================================================
# MENU DE GESTÃO DE UTILIZADORES
# (chamado pelo main — admin e gerente têm acesso)
# ============================================================
menu_gestao_utilizadores() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}GESTÃO DE UTILIZADORES${RESET}"
        separador
        echo "  1) Criar utilizador"
        echo "  2) Listar utilizadores"
        echo "  3) Remover utilizador"
        echo "  4) Alterar password"
        echo "  5) Listar perfis e membros"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _criar_utilizador ;;
            2) _listar_utilizadores ;;
            3) _remover_utilizador ;;
            4) _alterar_password ;;
            5) _listar_perfis ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ── Criar ────────────────────────────────────────────────────
_criar_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}CRIAR UTILIZADOR${RESET}"
    separador

    read -rp "  Username:      " novo_user
    if [ -z "$novo_user" ]; then
        echo -e "  ${VERMELHO}Username obrigatório.${RESET}"; sleep 2; return
    fi
    if [[ ! "$novo_user" =~ ^[a-zA-Z0-9_]+$ ]]; then
        echo -e "  ${VERMELHO}Apenas letras, números e _ são permitidos.${RESET}"; sleep 2; return
    fi
    if usuario_existe_csv "$novo_user"; then
        echo -e "  ${VERMELHO}Utilizador '$novo_user' já existe.${RESET}"; sleep 2; return
    fi

    read -rp "  Nome completo: " nome_completo
    if [ -z "$nome_completo" ]; then
        echo -e "  ${VERMELHO}Nome obrigatório.${RESET}"; sleep 2; return
    fi

    echo ""
    echo -e "  Perfis: ${CIANO}admin | gerente | logistica | atendente${RESET}"
    read -rp "  Perfil:        " perfil_escolhido
    if ! echo "$PERFIS_VALIDOS" | grep -qw "$perfil_escolhido"; then
        echo -e "  ${VERMELHO}Perfil inválido.${RESET}"; sleep 2; return
    fi

    _ler_password "  Password:      "
    local pass1="$SENHA_LIDA"
    _ler_password "  Confirmar:     "
    local pass2="$SENHA_LIDA"
    echo ""

    if [ "$pass1" != "$pass2" ]; then
        echo -e "  ${VERMELHO}Passwords não coincidem.${RESET}"; sleep 2; return
    fi
    if [ "${#pass1}" -lt 4 ]; then
        echo -e "  ${VERMELHO}Mínimo 4 caracteres.${RESET}"; sleep 2; return
    fi

    guardar_senha_interna "$novo_user" "$pass1"
    local novo_id
    novo_id=$(_proximo_id)
    echo "$novo_id;$novo_user;$nome_completo;$perfil_escolhido;$(date '+%Y-%m-%d');ativo" >> "$CSV_USERS"
    log_acao "CRIAR_USER" "Utilizador '$novo_user' ($perfil_escolhido) criado por '$OPERADOR_USERNAME'"

    echo -e "\n  ${VERDE}[OK]${RESET} Utilizador ${NEGRITO}${novo_user}${RESET} criado!"
    echo -e "  ID: ${CIANO}${novo_id}${RESET} | Perfil: ${CIANO}${perfil_escolhido}${RESET}"
    echo -e "\n  Prima Enter..."; read -r
}

# ── Listar ───────────────────────────────────────────────────
_listar_utilizadores() {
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
    printf "  ┌──────┬──────────────────────┬──────────────────────────────┬────────────┬────────────┬────────┐\n"
    printf "  │ %-4s │ %-20s │ %-28s │ %-10s │ %-10s │ %-6s │\n" \
        "ID" "USERNAME" "NOME COMPLETO" "PERFIL" "DATA" "ESTADO"
    printf "  ├──────┼──────────────────────┼──────────────────────────────┼────────────┼────────────┼────────┤\n"

    while IFS=';' read -r id user nome perfil data estado; do
        printf "  │ %-4s │ %-20s │ %-28s │ %-10s │ %-10s │ %-6s │\n" \
            "${id:0:4}" "${user:0:20}" "${nome:0:28}" \
            "${perfil:0:10}" "${data:0:10}" "${estado:0:6}"
    done < <(tail -n +2 "$CSV_USERS")

    printf "  └──────┴──────────────────────┴──────────────────────────────┴────────────┴────────────┴────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} utilizador(es)"
    echo -e "\n  Prima Enter..."; read -r
}

# ── Remover ──────────────────────────────────────────────────
_remover_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}REMOVER UTILIZADOR${RESET}"
    separador

    echo -e "  Utilizadores activos:"
    tail -n +2 "$CSV_USERS" | grep ";ativo$" | cut -d';' -f2 | while read -r u; do
        echo "    - $u"
    done
    echo ""

    read -rp "  Username a remover: " user_rem

    [ -z "$user_rem" ] && { echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 2; return; }
    [ "$user_rem" = "$OPERADOR_USERNAME" ] && {
        echo -e "  ${VERMELHO}Não pode remover a sua própria conta.${RESET}"; sleep 2; return; }
    ! usuario_existe_csv "$user_rem" && {
        echo -e "  ${VERMELHO}Utilizador '$user_rem' não encontrado.${RESET}"; sleep 2; return; }

    read -rp "  Confirmar remoção de '$user_rem'? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    rm -f "$PASTA_SENHAS/${user_rem}.hash"
    sed -i "/^[^;]*;${user_rem};/s/;ativo$/;inativo/" "$CSV_USERS"
    log_acao "REMOVER_USER" "Utilizador '$user_rem' desactivado por '$OPERADOR_USERNAME'"

    echo -e "\n  ${VERDE}[OK]${RESET} Utilizador '${user_rem}' desactivado."
    sleep 2
}

# ── Alterar password ─────────────────────────────────────────
_alterar_password() {
    cabecalho
    echo -e "  ${NEGRITO}ALTERAR PASSWORD${RESET}"
    separador

    read -rp "  Username: " user_alt
    if ! usuario_existe_csv "$user_alt"; then
        echo -e "  ${VERMELHO}Utilizador não encontrado.${RESET}"; sleep 2; return
    fi

    _ler_password "  Nova password:  "
    local pass1="$SENHA_LIDA"
    _ler_password "  Confirmar:      "
    local pass2="$SENHA_LIDA"
    echo ""

    [ "$pass1" != "$pass2" ] && { echo -e "  ${VERMELHO}Passwords não coincidem.${RESET}"; sleep 2; return; }
    [ "${#pass1}" -lt 4 ]    && { echo -e "  ${VERMELHO}Mínimo 4 caracteres.${RESET}"; sleep 2; return; }

    guardar_senha_interna "$user_alt" "$pass1"
    log_acao "ALTERAR_PASS" "Password de '$user_alt' alterada por '$OPERADOR_USERNAME'"

    echo -e "\n  ${VERDE}[OK]${RESET} Password actualizada."
    sleep 2
}

# ── Listar perfis ─────────────────────────────────────────────
_listar_perfis() {
    cabecalho
    echo -e "  ${NEGRITO}PERFIS DO SISTEMA${RESET}"
    separador
    printf "  %-15s %-10s\n" "PERFIL" "Nº ACTIVOS"
    separador
    for perfil in $PERFIS_VALIDOS; do
        local count
        count=$(tail -n +2 "$CSV_USERS" \
            | awk -F';' -v p="$perfil" '$4==p && $6=="ativo"' | grep -c '.' || echo 0)
        printf "  %-15s %-10s\n" "$perfil" "$count"
    done
    separador
    echo -e "\n  Prima Enter..."; read -r
}
