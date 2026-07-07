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
#   - setup_usuarios()             → chamada no arranque do main
#   - menu_gestao_utilizadores()   → chamada pelo painel admin
#   - _registar_acesso_csv()       → chamada pelo main para preencher logins.csv
#   - Funções de autenticação usadas pelo main:
#       verificar_senha_interna(), guardar_senha_interna(),
#       usuario_existe_csv(), usuario_ativo(), obter_grupo_usuario()
# ============================================================

# ── Caminhos (herdam o BASE definido no main) ────────────────
DADOS_USERS="$BASE/usuarios"
PASTA_SENHAS="$BASE/.senhas_seguras"
CSV_USERS="$DADOS_USERS/usuarios.csv"
CSV_LOGINS="$BASE/logs/acessos.csv"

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

    # CSV de acessos (substituiu logins.csv — mais descritivo)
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
        echo -e "${AMARELO}[AVISO] Credencial do 'admin' recriada. Password: ${NEGRITO}${PASS_INICIAL}${RESET}"
        sleep 2
    fi

    # 3) Espaço dedicado para backups (não bloqueia o arranque se falhar)
    configurar_particao_backup || {
        echo -e "${AMARELO}[AVISO] Espaço dedicado de backup não configurado. A usar pasta padrão.${RESET}"
        sleep 2
    }
}

# ============================================================
# PARTIÇÃO/ESPAÇO DEDICADO PARA BACKUPS (Fase 02 → usado na Fase 07)
#
# Objectivo: os backups (Fase 07) não devem viver na mesma partição
# dos dados operacionais. Isto isola o "/opt/catolica_market/backups"
# num sistema de ficheiros próprio, montado via /etc/fstab.
#
# Estratégia (com guard-rails — nunca toca em dados existentes):
#   1) Se já houver algo montado em PB_PONTO_MONTAGEM → não faz nada.
#   2) Procurar um disco com espaço NÃO ALOCADO (livre) >= 800MB.
#      - Nunca redimensiona, apaga ou altera partições existentes.
#      - Só usa espaço que o sistema já reporta como livre.
#   3) Se existir esse espaço → pede confirmação NOMINAL explícita
#      do disco antes de criar a partição real.
#   4) Se NÃO existir esse espaço (caso mais comum em VMs de aula,
#      onde o disco já vem 100% alocado) → cria automaticamente um
#      ficheiro de 800MB (/opt/catolica_market/.backup_data.img),
#      associa a loop device, formata e monta — sem qualquer risco
#      ao disco real. Do ponto de vista do resto do sistema, o
#      resultado é idêntico: um ponto de montagem dedicado.
#
# Tudo registado em log_acao(). Em caso de qualquer falha a meio do
# processo, o script aborta sem deixar o fstab num estado inválido.
# ============================================================

PB_PONTO_MONTAGEM="$BASE/backups"
PB_TAMANHO_MB=800
PB_MARGEM_MB=4
PB_TAMANHO_MIN_KB=$(( (PB_TAMANHO_MB + PB_MARGEM_MB) * 1024 ))
PB_IMG_FICHEIRO="$BASE/.backup_data.img"
PB_FSTAB="/etc/fstab"

# ── Verifica se o ponto de montagem já tem algo montado ──────
_pb_ja_montado() {
    mountpoint -q "$PB_PONTO_MONTAGEM" 2>/dev/null
}

# ── Lista discos físicos (exclui partições, loop, rom, etc.) ─
_pb_listar_discos() {
    lsblk -dn -o NAME,TYPE 2>/dev/null | awk '$2=="disk"{print $1}'
}

# ── Maior bloco de espaço livre (não alocado) num disco ───────
# Devolve "INICIO_MiB TAMANHO_MiB" do maior bloco contíguo, ou
# nada se não houver "parted" ou não houver espaço livre.
_pb_maior_bloco_livre_mib() {
    local disco="$1"
    command -v parted >/dev/null 2>&1 || return
    parted --script "/dev/$disco" unit MiB print free 2>/dev/null \
        | awk '/Free Space/{
            gsub("MiB","",$1); gsub("MiB","",$3);
            if ($3+0 > maior+0) { maior=$3; inicio=$1 }
        } END { if (maior+0 > 0) print inicio, maior }'
}

# ── Maior bloco de espaço livre, em KB (usado só para comparação)
_pb_maior_espaco_livre_kb() {
    local disco="$1" tamanho_mib
    tamanho_mib=$(_pb_maior_bloco_livre_mib "$disco" | awk '{print $2}')
    if [ -z "$tamanho_mib" ]; then
        echo 0
    else
        awk -v v="$tamanho_mib" 'BEGIN{printf "%d", (v+0)*1024}'
    fi
}

# ── Procura o melhor disco candidato com espaço livre suficiente
# Devolve "NOME_DISCO" em stdout, ou nada se não houver nenhum.
_pb_disco_candidato() {
    local disco livre melhor_disco="" melhor_livre=0
    for disco in $(_pb_listar_discos); do
        livre=$(_pb_maior_espaco_livre_kb "$disco")
        if [ "$livre" -ge "$PB_TAMANHO_MIN_KB" ] && [ "$livre" -gt "$melhor_livre" ]; then
            melhor_disco="$disco"
            melhor_livre="$livre"
        fi
    done
    [ -n "$melhor_disco" ] && echo "$melhor_disco"
}

# ── Faz backup do fstab antes de qualquer edição ──────────────
_pb_backup_fstab() {
    cp "$PB_FSTAB" "${PB_FSTAB}.bak.$(date '+%Y%m%d%H%M%S')" 2>/dev/null
}

# ── Caminho A: criar partição REAL num disco com espaço livre ─
# Só é chamado depois de confirmação nominal explícita do operador.
_pb_criar_particao_real() {
    local disco="$1"
    local dispositivo="/dev/$disco"
    local bloco inicio_mib tamanho_disponivel_mib fim_mib

    bloco=$(_pb_maior_bloco_livre_mib "$disco")
    inicio_mib=$(echo "$bloco" | awk '{print $1}')
    tamanho_disponivel_mib=$(echo "$bloco" | awk '{print $2}')

    if [ -z "$inicio_mib" ] || [ -z "$tamanho_disponivel_mib" ]; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível determinar o espaço livre em ${dispositivo}."
        log_acao "ERRO_PARTICAO_BACKUP" "Bloco livre indeterminado em $dispositivo"
        return 1
    fi

    # Fim = início + 800MB, mas nunca além do bloco livre real (margem de
    # 1MiB para não tentar ultrapassar o limite físico do disco/bloco).
    fim_mib=$(awk -v i="$inicio_mib" -v t="$PB_TAMANHO_MB" -v disp="$tamanho_disponivel_mib" '
        BEGIN {
            fim_desejado = i + t
            fim_maximo   = i + disp - 1
            print (fim_desejado < fim_maximo) ? fim_desejado : fim_maximo
        }')

    echo -e "\n  A criar partição de ${PB_TAMANHO_MB}MB em ${NEGRITO}${dispositivo}${RESET}"
    echo -e "  (de ${inicio_mib}MiB a ${fim_mib}MiB, dentro do espaço livre existente)...\n"

    if ! parted --script "$dispositivo" mkpart primary ext4 "${inicio_mib}MiB" "${fim_mib}MiB" 2>/dev/null; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível criar a partição."
        log_acao "ERRO_PARTICAO_BACKUP" "Falha ao criar partição em $dispositivo"
        return 1
    fi

    partprobe "$dispositivo" 2>/dev/null
    sleep 1

    # Identificar a nova partição (a última numerada do disco)
    local nova_particao
    nova_particao=$(lsblk -ln -o NAME "$dispositivo" 2>/dev/null | tail -1)
    nova_particao="/dev/$nova_particao"

    if [ ! -b "$nova_particao" ]; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Partição criada mas não foi detectada pelo sistema."
        log_acao "ERRO_PARTICAO_BACKUP" "Partição não detectada após mkpart em $dispositivo"
        return 1
    fi

    echo -e "  A formatar ${nova_particao} como ext4..."
    if ! mkfs.ext4 -q -F "$nova_particao" 2>/dev/null; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao formatar a partição."
        log_acao "ERRO_PARTICAO_BACKUP" "Falha ao formatar $nova_particao"
        return 1
    fi

    _pb_montar_e_persistir "$nova_particao" "particao"
}

# ── Caminho B: ficheiro .img + loop device (sempre seguro) ───
_pb_criar_loop_device() {
    echo -e "\n  ${AMARELO}Sem espaço livre não-alocado suficiente no disco.${RESET}"
    echo -e "  A criar espaço dedicado para backups via ficheiro (sem tocar no disco real)...\n"

    mkdir -p "$BASE"

    if ! dd if=/dev/zero of="$PB_IMG_FICHEIRO" bs=1M count="$PB_TAMANHO_MB" status=none 2>/dev/null; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao criar ficheiro de ${PB_TAMANHO_MB}MB."
        log_acao "ERRO_PARTICAO_BACKUP" "Falha ao criar $PB_IMG_FICHEIRO"
        return 1
    fi
    chmod 600 "$PB_IMG_FICHEIRO"

    echo -e "  A formatar ${PB_IMG_FICHEIRO} como ext4 (via loop device)..."
    if ! mkfs.ext4 -q -F "$PB_IMG_FICHEIRO" 2>/dev/null; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao formatar o ficheiro de backup."
        log_acao "ERRO_PARTICAO_BACKUP" "Falha ao formatar $PB_IMG_FICHEIRO"
        rm -f "$PB_IMG_FICHEIRO"
        return 1
    fi

    _pb_montar_e_persistir "$PB_IMG_FICHEIRO" "loop"
}

# ── Monta o dispositivo/ficheiro e regista no /etc/fstab ─────
# tipo: "particao" (entrada normal por UUID) ou "loop" (entrada com loop=)
_pb_montar_e_persistir() {
    local origem="$1" tipo="$2"
    local uuid linha_fstab

    mkdir -p "$PB_PONTO_MONTAGEM"

    if [ "$tipo" = "particao" ]; then
        uuid=$(blkid -s UUID -o value "$origem" 2>/dev/null)
        if [ -z "$uuid" ]; then
            echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível obter o UUID de ${origem}."
            log_acao "ERRO_PARTICAO_BACKUP" "UUID não encontrado para $origem"
            return 1
        fi
        linha_fstab="UUID=${uuid} ${PB_PONTO_MONTAGEM} ext4 defaults 0 2"
    else
        linha_fstab="${origem} ${PB_PONTO_MONTAGEM} ext4 loop,defaults 0 0"
    fi

    _pb_backup_fstab

    # Remover qualquer entrada antiga para este ponto de montagem
    # antes de adicionar a nova (evita duplicar no fstab).
    sed -i "\|[[:space:]]${PB_PONTO_MONTAGEM//\//\\/}[[:space:]]|d" "$PB_FSTAB"
    echo "$linha_fstab" >> "$PB_FSTAB"

    if ! mount -a 2>/dev/null || ! mountpoint -q "$PB_PONTO_MONTAGEM"; then
        echo -e "  ${VERMELHO}[ERRO]${RESET} Falha ao montar. A repor fstab anterior..."
        cp "$(ls -t "${PB_FSTAB}.bak."* 2>/dev/null | head -1)" "$PB_FSTAB" 2>/dev/null
        log_acao "ERRO_PARTICAO_BACKUP" "Falha ao montar $origem em $PB_PONTO_MONTAGEM — fstab revertido"
        return 1
    fi

    chmod 750 "$PB_PONTO_MONTAGEM"

    echo -e "  ${VERDE}[OK]${RESET} Backups agora isolados em sistema de ficheiros próprio."
    echo -e "  Ponto de montagem: ${CIANO}${PB_PONTO_MONTAGEM}${RESET}"
    df -h "$PB_PONTO_MONTAGEM" 2>/dev/null | tail -1

    log_acao "PARTICAO_BACKUP" "Tipo:${tipo} Origem:${origem} Montado em:${PB_PONTO_MONTAGEM}"
    return 0
}

# ── Ponto de entrada do módulo — chamado por setup_usuarios() ─
# Idempotente: se já houver algo montado, não faz nada.
#
# [Privilégio mínimo] Esta é a ÚNICA operação de todo o sistema que
# precisa de root (cria partição/loop device, edita /etc/fstab,
# monta sistemas de ficheiros). Por isso o catolica_market.sh deixou
# de exigir sudo para o programa inteiro — só esta função verifica
# o privilégio, e só no momento em que de facto precisa dele.
#
# Se já estiver montado (caso normal no dia-a-dia) → sai já, sem
# pedir root a ninguém. Se ainda não estiver montado E o utilizador
# não tiver privilégios → avisa com instruções claras, não trava o
# resto do sistema.
configurar_particao_backup() {
    if _pb_ja_montado; then
        return 0
    fi

    if [ "$EUID" -ne 0 ]; then
        cabecalho
        echo -e "  ${NEGRITO}ESPAÇO DEDICADO PARA BACKUPS${RESET}"
        separador
        echo -e "  ${AMARELO}[AVISO]${RESET} O espaço dedicado para backups ainda não está"
        echo -e "  configurado, e esta operação requer privilégios de administrador"
        echo -e "  (cria sistema de ficheiros e edita /etc/fstab)."
        echo ""
        echo -e "  Para configurar agora, peça a um administrador para executar:"
        echo -e "  ${CIANO}sudo bash $BASE/scripts/catolica_market.sh${RESET}"
        echo -e "  (só esta primeira vez — depois de configurado, não precisa mais)"
        separador
        echo -e "\n  A continuar sem espaço dedicado — os backups usarão a pasta padrão."
        sleep 3
        return 1
    fi

    cabecalho
    echo -e "  ${NEGRITO}ESPAÇO DEDICADO PARA BACKUPS${RESET}"
    separador
    echo -e "  Os backups do sistema (Fase 07) devem ficar isolados dos"
    echo -e "  dados operacionais, num sistema de ficheiros próprio de"
    echo -e "  ${CIANO}${PB_TAMANHO_MB}MB${RESET}, montado em ${CIANO}${PB_PONTO_MONTAGEM}${RESET}."
    separador

    local disco_candidato
    disco_candidato=$(_pb_disco_candidato)

    if [ -n "$disco_candidato" ]; then
        echo -e "\n  Disco com espaço livre suficiente detectado: ${NEGRITO}/dev/${disco_candidato}${RESET}"
        echo -e "  ${AMARELO}[ATENÇÃO] Esta operação cria uma nova partição neste disco.${RESET}"
        echo -e "  ${AMARELO}Nenhuma partição existente será alterada ou apagada.${RESET}\n"
        read -rp "  Para confirmar, digite exactamente '/dev/${disco_candidato}': " confirmacao < /dev/tty

        if [ "$confirmacao" = "/dev/${disco_candidato}" ]; then
            if _pb_criar_particao_real "$disco_candidato"; then
                sleep 2; return 0
            fi
            echo -e "  ${AMARELO}A tentar alternativa segura (ficheiro dedicado)...${RESET}"
        else
            echo -e "\n  ${AMARELO}Confirmação não corresponde. A usar alternativa segura.${RESET}"
            log_acao "PARTICAO_BACKUP" "Operador cancelou criação de partição real em /dev/${disco_candidato}"
        fi
    else
        echo -e "\n  ${AMARELO}Nenhum disco com ${PB_TAMANHO_MB}MB livres não-alocados foi encontrado.${RESET}"
        echo -e "  (Situação normal em VMs de aula — o disco já vem totalmente alocado.)"
    fi

    _pb_criar_loop_device
    sleep 2
}

# ============================================================
# FUNÇÕES DE AUTENTICAÇÃO
# (usadas pelo catolica_market.sh — não remover nem renomear)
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

# Verifica se utilizador existe no CSV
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

# Regista cada acesso/saída no CSV de acessos
# Chamada pelo main após entrada bem-sucedida ou saída
_registar_acesso_csv() {
    local username="$1" perfil="$2" acao="$3" resultado="$4"
    echo "$(date '+%Y-%m-%d');$(date '+%H:%M:%S');${username};${perfil};${acao};${resultado}" \
        >> "$CSV_LOGINS"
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

# Leitura de password com máscara de asteriscos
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
# Recebe o modo como argumento: "admin" ou "gerente"
# O modo controla quais as opções disponíveis.
# ============================================================
menu_gestao_utilizadores() {
    local modo="${1:-admin}"

    while true; do
        cabecalho
        echo -e "  ${NEGRITO}GESTÃO DE UTILIZADORES${RESET}"
        separador
        echo "  1) Criar utilizador"
        echo "  2) Listar utilizadores"
        # Opção 3 e 4 apenas para administradores
        [ "$modo" = "admin" ] && echo "  3) Activar utilizador"
        [ "$modo" = "admin" ] && echo "  4) Desactivar utilizador"
        echo "  5) Alterar palavra-passe"
        echo "  6) Listar perfis e membros"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) _criar_utilizador ;;
            2) _listar_utilizadores ;;
            3) if [ "$modo" = "admin" ]; then
                   _ativar_utilizador
               else
                   echo -e "  ${VERMELHO}Sem permissão para esta acção.${RESET}"; sleep 2
               fi ;;
            4) if [ "$modo" = "admin" ]; then
                   _remover_utilizador
               else
                   echo -e "  ${VERMELHO}Sem permissão para esta acção.${RESET}"; sleep 2
               fi ;;
            5) _alterar_password ;;
            6) _listar_perfis ;;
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

    read -rp "  Nome de utilizador: " novo_user
    if [ -z "$novo_user" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 2; return
    fi
    if [ "${#novo_user}" -lt 3 ]; then
        echo -e "  ${VERMELHO}O nome de utilizador deve ter pelo menos 3 caracteres.${RESET}"; sleep 2; return
    fi
    if [[ ! "$novo_user" =~ ^[a-zA-Z0-9_]+$ ]]; then
        echo -e "  ${VERMELHO}Apenas letras, números e _ são permitidos.${RESET}"; sleep 2; return
    fi
    if usuario_existe_csv "$novo_user"; then
        echo -e "  ${VERMELHO}O utilizador '$novo_user' já existe.${RESET}"; sleep 2; return
    fi

    read -rp "  Nome completo:      " nome_completo
    if [ -z "$nome_completo" ]; then
        echo -e "  ${VERMELHO}Nome obrigatório.${RESET}"; sleep 2; return
    fi

    echo ""
    echo -e "  Perfis disponíveis: ${CIANO}admin | gerente | logistica | atendente${RESET}"
    read -rp "  Perfil:             " perfil_escolhido
    if ! echo "$PERFIS_VALIDOS" | grep -qw "$perfil_escolhido"; then
        echo -e "  ${VERMELHO}Perfil inválido.${RESET}"; sleep 2; return
    fi

    _ler_password "  Palavra-passe:      "
    local pass1="$SENHA_LIDA"
    _ler_password "  Confirmar:          "
    local pass2="$SENHA_LIDA"
    echo ""

    if [ "$pass1" != "$pass2" ]; then
        echo -e "  ${VERMELHO}As palavras-passe não coincidem.${RESET}"; sleep 2; return
    fi
    if [ "${#pass1}" -lt 4 ]; then
        echo -e "  ${VERMELHO}Mínimo 4 caracteres.${RESET}"; sleep 2; return
    fi

    guardar_senha_interna "$novo_user" "$pass1"
    local novo_id
    novo_id=$(_proximo_id)
    echo "$novo_id;$novo_user;$nome_completo;$perfil_escolhido;$(date '+%Y-%m-%d');ativo" >> "$CSV_USERS"
    log_acao "CRIAR_USER" "Utilizador '$novo_user' ($perfil_escolhido) criado por '$OPERADOR_USERNAME'"

    echo -e "\n  ${VERDE}[OK]${RESET} Utilizador ${NEGRITO}${novo_user}${RESET} criado com sucesso."
    echo -e "  ID: ${CIANO}${novo_id}${RESET} | Perfil: ${CIANO}${perfil_escolhido}${RESET}"
    echo -e "\n  Prima Enter..."; read -r
}

# ── Listar ───────────────────────────────────────────────────
_listar_utilizadores() {
    cabecalho
    echo -e "  ${NEGRITO}LISTA DE UTILIZADORES${RESET}"
    separador

    # awk conta linhas — sem dependência de grep -c
    local total
    total=$(tail -n +2 "$CSV_USERS" 2>/dev/null | awk 'END{print NR+0}')

    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum utilizador registado.${RESET}"
        echo -e "\n  Prima Enter..."; read -r; return
    fi

    echo ""
    printf "  ┌──────┬──────────────────────┬──────────────────────────────┬────────────┬────────────┬─────────┐\n"
    printf "  │ %-4s │ %-20s │ %-28s │ %-10s │ %-10s │ %-7s │\n" \
        "ID" "UTILIZADOR" "NOME COMPLETO" "PERFIL" "DATA" "ESTADO"
    printf "  ├──────┼──────────────────────┼──────────────────────────────┼────────────┼────────────┼─────────┤\n"

    while IFS=';' read -r id user nome perfil data estado; do
        printf "  │ %-4s │ %-20s │ %-28s │ %-10s │ %-10s │ %-7s │\n" \
            "${id:0:4}" "${user:0:20}" "${nome:0:28}" \
            "${perfil:0:10}" "${data:0:10}" "${estado:0:7}"
    done < <(tail -n +2 "$CSV_USERS")

    printf "  └──────┴──────────────────────┴──────────────────────────────┴────────────┴────────────┴─────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} utilizador(es)"
    echo -e "\n  Prima Enter..."; read -r
}

# ── Desactivar (antes: remover) ──────────────────────────────
_remover_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}DESACTIVAR UTILIZADOR${RESET}"
    separador

    echo -e "  Utilizadores activos:"
    tail -n +2 "$CSV_USERS" | grep ";ativo$" | cut -d';' -f2 | while read -r u; do
        echo "    - $u"
    done
    echo ""

    read -rp "  Nome de utilizador a desactivar: " user_rem

    if [ -z "$user_rem" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 2; return
    fi
    if [ "$user_rem" = "$OPERADOR_USERNAME" ]; then
        echo -e "  ${VERMELHO}Não pode desactivar a sua própria conta.${RESET}"; sleep 2; return
    fi
    if ! usuario_existe_csv "$user_rem"; then
        echo -e "  ${VERMELHO}Utilizador '$user_rem' não encontrado.${RESET}"; sleep 2; return
    fi

    read -rp "  Confirmar desactivação de '$user_rem'? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    # Marcar como inativo no CSV primeiro — só depois apagar o hash
    sed -i "/^[^;]*;${user_rem};/s/;ativo$/;inativo/" "$CSV_USERS"

    # Verificar que o sed correu com sucesso antes de apagar o hash
    if grep -q "^[^;]*;${user_rem};.*inativo$" "$CSV_USERS"; then
        #rm -f "$PASTA_SENHAS/${user_rem}.hash"
        log_acao "DESACTIVAR_USER" "Utilizador '$user_rem' desactivado por '$OPERADOR_USERNAME'"
        echo -e "\n  ${VERDE}[OK]${RESET} Utilizador '${user_rem}' desactivado com sucesso."
    else
        log_acao "ERRO_DESACTIVAR" "Falha ao desactivar '$user_rem' por '$OPERADOR_USERNAME'"
        echo -e "\n  ${VERMELHO}[ERRO]${RESET} Não foi possível desactivar o utilizador. Tente novamente."
    fi

    sleep 2
}


# ── Activar (antes: remover) ──────────────────────────────
_ativar_utilizador() {
    cabecalho
    echo -e "  ${NEGRITO}ACTIVAR UTILIZADOR${RESET}"
    separador

    echo -e "  Utilizadores inactivos:"
    tail -n +2 "$CSV_USERS" | grep ";inativo$" | cut -d';' -f2 | while read -r u; do
        echo "    - $u"
    done
    echo ""

    read -rp "  Nome de utilizador a activar: " user_active

    if [ -z "$user_active" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"; sleep 2; return
    fi
    if [ "$user_active" = "$OPERADOR_USERNAME" ]; then
        echo -e "  ${VERMELHO}Não pode activar a sua própria conta.${RESET}"; sleep 2; return
    fi
    if ! usuario_existe_csv "$user_active"; then
        echo -e "  ${VERMELHO}Utilizador '$user_active' não encontrado.${RESET}"; sleep 2; return
    fi

    read -rp "  Confirmar activação de '$user_active'? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Cancelado.${RESET}"; sleep 1; return; }

    # Marcar como ativo no CSV primeiro — só depois apagar o hash
    sed -i "/^[^;]*;${user_active};/s/;inativo$/;ativo/" "$CSV_USERS"

    # Verificar que o sed correu com sucesso antes de apagar o hash
    if grep -q "^[^;]*;${user_active};.*ativo$" "$CSV_USERS"; then
        #rm -f "$PASTA_SENHAS/${user_active}.hash"
        log_acao "ACTIVAR_USER" "Utilizador '$user_active' activado por '$OPERADOR_USERNAME'"
        echo -e "\n  ${VERDE}[OK]${RESET} Utilizador '${user_active}' activado com sucesso."
    else
        log_acao "ERRO_ACTIVATE" "Falha ao activar '$user_active' por '$OPERADOR_USERNAME'"
        echo -e "\n  ${VERMELHO}[ERRO]${RESET} Não foi possível activar o utilizador. Tente novamente."
    fi

    sleep 2
}

# ── Alterar palavra-passe ────────────────────────────────────
_alterar_password() {
    cabecalho
    echo -e "  ${NEGRITO}ALTERAR PALAVRA-PASSE${RESET}"
    separador

    read -rp "  Nome de utilizador: " user_alt
    if ! usuario_existe_csv "$user_alt"; then
        echo -e "  ${VERMELHO}Utilizador não encontrado.${RESET}"; sleep 2; return
    fi

    _ler_password "  Nova palavra-passe: "
    local pass1="$SENHA_LIDA"
    _ler_password "  Confirmar:          "
    local pass2="$SENHA_LIDA"
    echo ""

    if [ "$pass1" != "$pass2" ]; then
        echo -e "  ${VERMELHO}As palavras-passe não coincidem.${RESET}"; sleep 2; return
    fi
    if [ "${#pass1}" -lt 4 ]; then
        echo -e "  ${VERMELHO}Mínimo 4 caracteres.${RESET}"; sleep 2; return
    fi

    guardar_senha_interna "$user_alt" "$pass1"
    log_acao "ALTERAR_PASS" "Palavra-passe de '$user_alt' alterada por '$OPERADOR_USERNAME'"

    echo -e "\n  ${VERDE}[OK]${RESET} Palavra-passe actualizada com sucesso."
    sleep 2
}

# ── Listar perfis ─────────────────────────────────────────────
_listar_perfis() {
    cabecalho
    echo -e "  ${NEGRITO}PERFIS DO SISTEMA${RESET}"
    separador
    printf "  %-15s %-12s\n" "PERFIL" "Nº ACTIVOS"
    separador

    for perfil in $PERFIS_VALIDOS; do
        # awk conta e imprime 0 se não houver nenhum — sem grep -c
        local count
        count=$(tail -n +2 "$CSV_USERS" \
            | awk -F';' -v p="$perfil" '$4==p && $6=="ativo" {c++} END{print c+0}')
        printf "  %-15s %-12s\n" "$perfil" "$count"
    done

    separador
    echo -e "\n  Prima Enter..."; read -r
}
