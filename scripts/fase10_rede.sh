#!/bin/bash
# ============================================================
# fase10_rede.sh — Católica Market
# Fase 10: Rede & Sincronização entre Filiais
#
# Responsável: Manuel
#
# Protocolo: rsync daemon (sem SSH, porta não-privilegiada 8730, sem sudo)
#
# Expõe apenas duas funções públicas:
#   sincronizar_cliente()  ← chamada automaticamente pela fase05
#   menu_rede()            ← chamada pelo menu principal
# ============================================================

# Porta não-privilegiada — evita ter de correr o daemon com sudo
# (portas < 1024, como a 873 por omissão do rsync, só podem ser
# abertas por root; usando uma porta alta, tudo corre como utilizador normal)
_REDE_PORT="8730"

# Caminhos — herdam BASE do script principal
_REDE_DIR="${BASE}/rede"
_REDE_CONF="${_REDE_DIR}/rede.conf"
_REDE_LOG="${_REDE_DIR}/sincronizacao.log"
_RSYNCD_CONF="${_REDE_DIR}/rsyncd.conf"
_RSYNCD_PID="${_REDE_DIR}/rsyncd.pid"

# Criar pasta e log se não existirem
mkdir -p "$_REDE_DIR"
[ ! -f "$_REDE_LOG" ] && touch "$_REDE_LOG"

# ============================================================
# FUNÇÃO PÚBLICA — chamada automaticamente pela fase05
# Envia o clientes.csv actualizado para o outro PC
# Falha silenciosamente se a rede não estiver configurada
# ============================================================
















sincronizar_cliente() {
    local id_cartao="$1"

    # Sem configuração → sair silenciosamente
    [ ! -f "$_REDE_CONF" ] && return 0
    source "$_REDE_CONF"
    [ -z "$IP_REMOTO" ] && return 0

    # Enviar o CSV completo via rsync daemon
    # --mkpath cria a pasta "clientes/" do lado remoto se ainda não existir
    local erro_sync
    erro_sync="$(rsync -az --mkpath --timeout=5 \
        "$CLIENTES_FILE" \
        "rsync://${IP_REMOTO}:${_REDE_PORT}/catolica_market/clientes/clientes.csv" \
        2>&1)"
    if [ $? -eq 0 ]; then
        echo "$(date '+%Y-%m-%d %H:%M:%S') | OK   | CLIENTE:$id_cartao → $IP_REMOTO" >> "$_REDE_LOG"
    else
        echo "$(date '+%Y-%m-%d %H:%M:%S') | ERRO | CLIENTE:$id_cartao → $IP_REMOTO | ${erro_sync}" >> "$_REDE_LOG"
    fi

    return 0
}


















# ============================================================
# MENU PÚBLICO — todo o resto está aqui dentro
# ============================================================
menu_rede() {

    # ── variáveis locais do menu ──────────────────────────────
    local op IP_LOCAL IP_REMOTO

    # ── funções internas ─────────────────────────────────────

    _rede_carregar_conf() {
        [ ! -f "$_REDE_CONF" ] && return 1
        source "$_REDE_CONF"
        return 0
    }


























    _rede_iniciar_servidor() {
        # Se já houver um servidor activo, não iniciar outro
        # (evita processos rsync duplicados a disputar o mesmo pid file/porta)
        if _rede_servidor_ativo; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') | OK   | Servidor rsync já estava activo em :${_REDE_PORT}" >> "$_REDE_LOG"
            return 0
        fi

        # Se existir um pid file "morto" (processo já não existe), remove-lo
        # antes de arrancar, senão o rsync recusa-se a criar um novo lock
        if [ -f "$_RSYNCD_PID" ] && ! kill -0 "$(cat "$_RSYNCD_PID" 2>/dev/null)" 2>/dev/null; then
            rm -f "$_RSYNCD_PID"
        fi

        # Gerar ficheiro de configuração do rsync daemon
        # (sem uid/gid: só fazem sentido quando o daemon corre como root;
        # aqui corre com o utilizador normal do sistema, na mesma porta > 1024)
        cat > "$_RSYNCD_CONF" << EOF
pid file = ${_RSYNCD_PID}
log file = ${_REDE_LOG}
port = ${_REDE_PORT}

[catolica_market]
path = ${BASE}
read only = no
list = yes
EOF
        # Iniciar — sem sudo, porta não-privilegiada
        local erro
        erro="$(rsync --daemon --config="$_RSYNCD_CONF" 2>&1)"
        if [ $? -eq 0 ]; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') | OK   | Servidor rsync iniciado em :${_REDE_PORT}" >> "$_REDE_LOG"
            return 0
        else
            echo "$(date '+%Y-%m-%d %H:%M:%S') | ERRO | Falha ao iniciar servidor rsync: ${erro}" >> "$_REDE_LOG"
            return 1
        fi
    }















    _rede_servidor_ativo() {
        [ -f "$_RSYNCD_PID" ] && kill -0 "$(cat "$_RSYNCD_PID")" 2>/dev/null
    }






















    _rede_configurar() {
        cabecalho
        echo -e "  ${NEGRITO}REDE | CONFIGURAÇÃO${RESET}"
        separador
        echo -e "  Introduz os IPs das duas filiais.\n"

        local ip_local ip_remoto
        read -rp "  IP deste PC          (ex: 192.168.1.10): " ip_local < /dev/tty
        read -rp "  IP do outro PC       (ex: 192.168.1.20): " ip_remoto < /dev/tty

        # Validar que não ficaram vazios
        if [ -z "$ip_local" ] || [ -z "$ip_remoto" ]; then
            echo -e "\n  ${VERMELHO}Os dois IPs são obrigatórios.${RESET}"
            sleep 2; return
        fi

        # Guardar configuração
        cat > "$_REDE_CONF" << EOF
IP_LOCAL=$ip_local
IP_REMOTO=$ip_remoto
EOF

        # Iniciar servidor rsync neste PC
        echo -e "\n  A iniciar servidor de sincronização..."
        if _rede_iniciar_servidor; then
            echo -e "  ${VERDE}[OK]${RESET} Servidor iniciado. Este PC já aceita sincronizações."
        else
            echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível iniciar o servidor."
            echo -e "  ${AMARELO}Verifica se a porta ${_REDE_PORT} já está em uso.${RESET}"
        fi

        log_acao "CONFIGURAR_REDE" "Local:$ip_local Remoto:$ip_remoto"
        echo -e "\n  ${AMARELO}Faz o mesmo no outro PC com os IPs invertidos.${RESET}"
        sleep 3
    }
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    
    

    _rede_testar() {
        cabecalho
        echo -e "  ${NEGRITO}REDE | TESTAR LIGAÇÃO${RESET}"
        separador

        _rede_carregar_conf || {
            echo -e "  ${VERMELHO}Rede não configurada. Usa a opção 1 primeiro.${RESET}"
            sleep 2; return
        }

        echo -e "  A testar ligação a ${CIANO}${IP_REMOTO}${RESET}...\n"

        # Teste 1: ping
        if ping -c 2 -W 2 "$IP_REMOTO" > /dev/null 2>&1; then
            echo -e "  Ping:           ${VERDE}[OK]${RESET} — PC remoto acessível"
        else
            echo -e "  Ping:           ${VERMELHO}[FALHOU]${RESET} — PC remoto não responde"
            echo -e "\n  Verifica se os dois PCs estão na mesma rede WiFi."
            sleep 3; return
        fi

        # Teste 2: servidor rsync remoto
        if rsync --list-only "rsync://${IP_REMOTO}:${_REDE_PORT}/catolica_market/" > /dev/null 2>&1; then
            echo -e "  Servidor remoto:${VERDE}[OK]${RESET} — Pronto para receber ficheiros"
        else
            echo -e "  Servidor remoto:${VERMELHO}[FALHOU]${RESET} — Servidor não está activo no outro PC"
            echo -e "  ${AMARELO}Vai ao outro PC → Rede → opção 1 Configurar.${RESET}"
        fi

        # Teste 3: servidor local
        if _rede_servidor_ativo; then
            echo -e "  Servidor local: ${VERDE}[OK]${RESET} — Este PC aceita sincronizações"
        else
            echo -e "  Servidor local: ${AMARELO}[INACTIVO]${RESET} — Usa a opção 1 para iniciar"
        fi

        sleep 3
    }























    _rede_sincronizar() {
        cabecalho
        echo -e "  ${NEGRITO}REDE | SINCRONIZAR CLIENTES${RESET}"
        separador

        _rede_carregar_conf || {
            echo -e "  ${VERMELHO}Rede não configurada. Usa a opção 1 primeiro.${RESET}"
            sleep 2; return
        }

        echo -e "  A sincronizar clientes com ${CIANO}${IP_REMOTO}${RESET}...\n"

        local erro_sync
        erro_sync="$(rsync -avz --mkpath --timeout=10 \
            "$CLIENTES_FILE" \
            "rsync://${IP_REMOTO}:${_REDE_PORT}/catolica_market/clientes/clientes.csv" \
            2>&1)"
        if [ $? -eq 0 ]; then
            echo "$(date '+%Y-%m-%d %H:%M:%S') | OK   | SYNC_COMPLETO → $IP_REMOTO" >> "$_REDE_LOG"
            echo -e "  ${VERDE}[OK]${RESET} Clientes sincronizados com sucesso."
        else
            echo "$(date '+%Y-%m-%d %H:%M:%S') | ERRO | SYNC_COMPLETO → $IP_REMOTO | ${erro_sync}" >> "$_REDE_LOG"
            echo -e "  ${VERMELHO}[ERRO]${RESET} Não foi possível ligar a ${IP_REMOTO}."
            echo -e "  Verifica se o servidor rsync está activo no outro PC."
            echo -e "  ${AMARELO}Detalhe:${RESET} ${erro_sync}"
        fi

        sleep 2
    }























    _rede_historico() {
        cabecalho
        echo -e "  ${NEGRITO}REDE | HISTÓRICO DE SINCRONIZAÇÕES${RESET}"
        separador

        if [ ! -s "$_REDE_LOG" ]; then
            echo -e "  ${AMARELO}Nenhuma sincronização registada ainda.${RESET}"
            echo -e "\n  Prima Enter..."; read -r < /dev/tty; return
        fi

        tail -n 30 "$_REDE_LOG" | while IFS='|' read -r data estado info; do
            local cor="$VERDE"
            [[ "$estado" == *"ERRO"* ]] && cor="$VERMELHO"
            printf "  ${CIANO}%-22s${RESET} ${cor}%-8s${RESET} %s\n" \
                "$data" "$estado" "$info"
        done

        echo -e "\n  (Últimas 30 entradas)"
        echo -e "\n  Prima Enter..."; read -r < /dev/tty
    }

    # ── loop do menu ─────────────────────────────────────────
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}REDE & SINCRONIZAÇÃO${RESET}"

        # Mostrar estado actual
        if _rede_carregar_conf 2>/dev/null; then
            local estado_srv="${VERMELHO}INACTIVO${RESET}"
            _rede_servidor_ativo && estado_srv="${VERDE}ACTIVO${RESET}"
            echo -e "  Local: ${CIANO}${IP_LOCAL}${RESET}  →  Remoto: ${CIANO}${IP_REMOTO}${RESET}  |  Servidor: $estado_srv"
        else
            echo -e "  ${AMARELO}Rede não configurada${RESET}"
        fi

        separador
        echo "  1) Configurar rede"
        echo "  2) Testar ligação"
        echo "  3) Sincronizar clientes agora"
        echo "  4) Ver histórico"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op < /dev/tty

        case "$op" in
            1) _rede_configurar ;;
            2) _rede_testar ;;
            3) _rede_sincronizar ;;
            4) _rede_historico ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}
