#!/bin/bash
# ============================================================
# fase03_catalogo_produtos.sh — Católica Market
# Fase 03: Catálogo de Produtos & Gestão de Stock
#
# Este módulo contém todas as funções relacionadas com
# gestão de produtos, stock e catálogo.
# ============================================================

# ── Diretórios base ─────────────────────────────────────────
BASE="/opt/catolica_market"
PRODUTOS_FILE="$BASE/data/produtos.csv"
STOCK_FILE="$BASE/data/stock.csv"
LOG_SISTEMA="$BASE/logs/sistema.log"

# ── Categorias de produtos ─────────────────────────────────
CATEGORIAS_PRODUTOS=("Alimentação" "Vestuário" "Bebidas" "Limpeza" "Hortifruti")

# ── Garantir diretórios ────────────────────────────────────
garantir_diretorios_produtos() {
    mkdir -p "$BASE/data"
    mkdir -p "$BASE/logs"
    
    # Criar ficheiros se não existirem
    if [ ! -f "$PRODUTOS_FILE" ]; then
        echo "CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO" > "$PRODUTOS_FILE"
    fi
    
    if [ ! -f "$STOCK_FILE" ]; then
        echo "CODIGO;QUANTIDADE;LOCALIZACAO" > "$STOCK_FILE"
    fi
}

# ============================================================
# FUNÇÕES DE PRODUTOS
# ============================================================

# ── Gerar código único do produto ──────────────────────────
gerar_codigo_produto() {
    echo "PRD-$(date +%s%N | cut -c1-13)"
}

# ── Validar se produto existe ──────────────────────────────
produto_existe() {
    local codigo="$1"
    grep -q "^${codigo};" "$PRODUTOS_FILE" 2>/dev/null
}

# ── Obter nome do produto pelo código ──────────────────────
obter_nome_produto() {
    local codigo="$1"
    grep "^${codigo};" "$PRODUTOS_FILE" 2>/dev/null | cut -d';' -f2
}

# ── Obter stock atual ──────────────────────────────────────
obter_stock_atual() {
    local codigo="$1"
    local stock
    stock=$(grep "^${codigo};" "$STOCK_FILE" 2>/dev/null | cut -d';' -f2)
    echo "${stock:-0}"
}

# ============================================================
# FUNÇÕES PRINCIPAIS
# ============================================================

# ── Criar produto ───────────────────────────────────────────
cadastrar_produto() {
    # Garantir que o utilizador atual está definido
    local usuario_logado="${UTILIZADOR_ATUAL:-sistema}"
    
    cabecalho
    echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS | CRIAR PRODUTO${RESET}"
    separador

    read -rp "  Nome do produto: " nome_produto
    if [[ -z "$nome_produto" ]]; then
        echo -e "  ${VERMELHO}O nome do produto é obrigatório.${RESET}"
        sleep 2
        return
    fi

    echo -e "  Categorias disponíveis: ${CIANO}$(IFS='|'; echo "${CATEGORIAS_PRODUTOS[*]}")${RESET}"
    read -rp "  Categoria: " categoria
    if ! printf '%s\n' "${CATEGORIAS_PRODUTOS[@]}" | grep -qx "$categoria"; then
        echo -e "  ${VERMELHO}Categoria inválida.${RESET}"
        sleep 2
        return
    fi

    # Validar preço (deve ser número)
    while true; do
        read -rp "  Preço (AOA): " preco
        if [[ "$preco" =~ ^[0-9]+(\.[0-9]{1,2})?$ ]]; then
            break
        else
            echo -e "  ${VERMELHO}Preço inválido. Use apenas números (ex: 10.50)${RESET}"
        fi
    done

    # Validar desconto (0-100)
    while true; do
        read -rp "  Desconto cartão (%): " desconto_cartao
        if [[ "$desconto_cartao" =~ ^[0-9]+$ ]] && [ "$desconto_cartao" -ge 0 ] && [ "$desconto_cartao" -le 100 ]; then
            break
        else
            echo -e "  ${VERMELHO}Desconto inválido. Use um número entre 0 e 100${RESET}"
        fi
    done

    # Stock
    while true; do
        read -rp "  Quantidade em stock: " quantidade
        if [[ "$quantidade" =~ ^[0-9]+$ ]]; then
            break
        else
            echo -e "  ${VERMELHO}Quantidade inválida. Use um número inteiro${RESET}"
        fi
    done

    read -rp "  Localização (ex: A1, B2, Prateleira3): " localizacao
    if [[ -z "$localizacao" ]]; then
        localizacao="N/A"
    fi

    codigo=$(gerar_codigo_produto)

    garantir_diretorios_produtos

    echo "$codigo;$nome_produto;$categoria;$preco;$desconto_cartao" >> "$PRODUTOS_FILE"
    echo "$codigo;$quantidade;$localizacao" >> "$STOCK_FILE"
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USUÁRIO:$UTILIZADOR_ATUAL | ACÇÃO:CRIAR_PRODUTO | CÓDIGO:$codigo | NOME:$nome_produto | CATEGORIA:$categoria | PREÇO:$preco | DESCR.:$desconto_cartao | QTD.:$quantidade | LOC:$localizacao" >> "$LOG_SISTEMA"
    
    separador
    echo -e "  ${VERDE}✓ Produto cadastrado com sucesso!${RESET}"
    echo -e "  Código do produto: ${CIANO}${codigo}${RESET}"
    separador
    echo -e "\n  Prima Enter para continuar..."
    read -r
}

# ── Listar produtos ─────────────────────────────────────────
listar_produtos() {
    cabecalho
    echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS | LISTA DE PRODUTOS${RESET}"
    separador

    local total
    total=$(tail -n +2 "$PRODUTOS_FILE" 2>/dev/null | grep -c '.' || echo 0)

    if [ "$total" -eq 0 ]; then
        echo -e "  ${AMARELO}Nenhum produto cadastrado.${RESET}"
        echo -e "\n  Prima Enter para continuar..."
        read -r
        return
    fi

echo ""
printf "  ┌──────────────┬────────────────────────────────┬────────────────┬────────────┬──────────────┬────────────┐\n"
printf "  │ %-13s │ %-30s │ %-14s │ %-11s │ %-12s │ %-10s │\n" \
    "CÓDIGO" "NOME" "CATEGORIA" "PREÇO" "DESCONTO" "STOCK"
printf "  ├──────────────┼────────────────────────────────┼────────────────┼────────────┼──────────────┼────────────┤\n"

while IFS=';' read -r codigo nome categoria preco desconto; do
    local stock localizacao
    stock=$(obter_stock_atual "$codigo")
    localizacao=$(grep "^${codigo};" "$STOCK_FILE" 2>/dev/null | cut -d';' -f3)
    
    printf "  │ %-12s │ %-30s │ %-14s │ %10s │ %12s │ %10s │\n" \
        "${codigo:0:12}" \
        "${nome:0:30}" \
        "${categoria:0:14}" \
        "KZ ${preco}" \
        "${desconto}%" \
        "${stock} und"
done < <(tail -n +2 "$PRODUTOS_FILE")

printf "  └──────────────┴────────────────────────────────┴────────────────┴────────────┴──────────────┴────────────┘\n"
    echo -e "\n  Total: ${CIANO}${total}${RESET} produto(s)"
    echo -e "\n  Prima Enter para voltar..."
    read -r
}

# ── Remover produto ─────────────────────────────────────────
remover_produto() {
    cabecalho
    echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS | REMOVER PRODUTO${RESET}"
    separador

    echo -e "  ${AMARELO}⚠️  ATENÇÃO: Esta ação é irreversível!${RESET}"
    echo ""

    read -rp "  Código do produto a remover: " codigo

    if [ -z "$codigo" ]; then
        echo -e "  ${VERMELHO}Código obrigatório.${RESET}"
        sleep 2
        return
    fi

    if ! produto_existe "$codigo"; then
        echo -e "  ${VERMELHO}Produto com código '$codigo' não encontrado.${RESET}"
        sleep 2
        return
    fi

    # Mostrar informações do produto
    local nome categoria preco
    nome=$(obter_nome_produto "$codigo")
    categoria=$(grep "^${codigo};" "$PRODUTOS_FILE" | cut -d';' -f3)
    preco=$(grep "^${codigo};" "$PRODUTOS_FILE" | cut -d';' -f4)
    
    echo -e "  ${CIANO}══════════════════════════════════════════════════════${RESET}"
    echo ""
    echo -e "  Produto a remover:"
    echo -e "    Nome: ${CIANO}${nome}${RESET}"
    echo -e "    Categoria: ${CIANO}${categoria}${RESET}"
    echo -e "    Preço: ${CIANO}KZ ${preco}${RESET}"
    echo ""
    echo -e "  ${CIANO}══════════════════════════════════════════════════════${RESET}"

    read -rp "  Confirmar remoção? (s/N): " confirma
    [[ ! "$confirma" =~ ^[sS]$ ]] && { echo -e "  ${AMARELO}Operação cancelada.${RESET}"; sleep 1; return; }

    # Remover do arquivo de produtos
    local temp_file=$(mktemp)
    grep -v "^${codigo};" "$PRODUTOS_FILE" > "$temp_file"
    mv "$temp_file" "$PRODUTOS_FILE"

    # Remover do arquivo de stock
    temp_file=$(mktemp)
    grep -v "^${codigo};" "$STOCK_FILE" > "$temp_file"
    mv "$temp_file" "$STOCK_FILE"

    # Log de ação
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USUÁRIO:${UTILIZADOR_ATUAL:-sistema} | ACAO:REMOVER_PRODUTO | CODIGO:$codigo | NOME:$nome" >> "$LOG_SISTEMA"

    echo -e "\n  ${VERDE}✓ Produto '${nome}' removido com sucesso!${RESET}"
    sleep 2
}

# ── Consultar produto específico ────────────────────────────
consultar_produto() {
    cabecalho
    echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS | CONSULTAR PRODUTO${RESET}"
    separador

    read -rp "  Código ou nome do produto: " busca

    if [ -z "$busca" ]; then
        echo -e "  ${VERMELHO}Campo obrigatório.${RESET}"
        sleep 2
        return
    fi

    # Buscar por código ou nome
    local resultados
    resultados=$(grep -i "^${busca};\|;${busca};" "$PRODUTOS_FILE" 2>/dev/null)

    if [ -z "$resultados" ]; then
        echo -e "  ${AMARELO}Nenhum produto encontrado para '${busca}'.${RESET}"
        sleep 2
        return
    fi

    echo ""
    echo -e "  ${NEGRITO}Resultados da pesquisa:${RESET}\n"

    while IFS=';' read -r codigo nome categoria preco desconto; do
        local stock localizacao
        stock=$(obter_stock_atual "$codigo")
        localizacao=$(grep "^${codigo};" "$STOCK_FILE" 2>/dev/null | cut -d';' -f3)
        
        echo -e "  ${CIANO}══════════════════════════════════════════════════════${RESET}"
        echo ""
        echo -e "  ${NEGRITO}Código:${RESET} $codigo"
        echo -e "  ${NEGRITO}Nome:${RESET} $nome"
        echo -e "  ${NEGRITO}Categoria:${RESET} $categoria"
        echo -e "  ${NEGRITO}Preço:${RESET} KZ $preco"
        echo -e "  ${NEGRITO}Desconto cartão:${RESET} $desconto%"
        echo -e "  ${NEGRITO}Stock atual:${RESET} $stock unidades"
        echo -e "  ${NEGRITO}Localização:${RESET} ${localizacao:-N/A}"
        echo ""
        echo -e "  ${CIANO}══════════════════════════════════════════════════════${RESET}"
    done <<< "$resultados"

    echo -e "  Prima Enter para continuar..."
    read -r
}

# ── Atualizar stock ─────────────────────────────────────────
atualizar_stock() {
    cabecalho
    echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS | ATUALIZAR STOCK${RESET}"
    separador

    read -rp "  Código do produto: " codigo

    if ! produto_existe "$codigo"; then
        echo -e "  ${VERMELHO}Produto não encontrado.${RESET}"
        sleep 2
        return
    fi

    local nome stock_atual
    nome=$(obter_nome_produto "$codigo")
    stock_atual=$(obter_stock_atual "$codigo")

    echo ""
    echo -e "  Produto: ${CIANO}${nome}${RESET}"
    echo -e "  Stock atual: ${CIANO}${stock_atual}${RESET} unidades"
    echo ""

    read -rp "  Nova quantidade em stock: " nova_quantidade

    if [[ ! "$nova_quantidade" =~ ^[0-9]+$ ]]; then
        echo -e "  ${VERMELHO}Quantidade inválida.${RESET}"
        sleep 2
        return
    fi

    # Atualizar stock
    local temp_file=$(mktemp)
    while IFS=';' read -r cod stock loc; do
        if [ "$cod" = "$codigo" ]; then
            echo "$cod;$nova_quantidade;$loc"
        else
            echo "$cod;$stock;$loc"
        fi
    done < "$STOCK_FILE" > "$temp_file"
    mv "$temp_file" "$STOCK_FILE"

    # Log
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USUÁRIO:${UTILIZADOR_ATUAL:-sistema} | ACÇÃO:ATUALIZAR_STOCK | CÓDIGO:$codigo | NOME:$nome | ANTIGO:$stock_atual | NOVO:$nova_quantidade" >> "$LOG_SISTEMA"

    echo -e "\n  ${VERDE}✓ Stock atualizado com sucesso!${RESET}"
    echo -e "  ${CIANO}${nome}${RESET}: ${stock_atual} → ${nova_quantidade} unidades"
    sleep 2
}

# ============================================================
# MENU GESTÃO DE PRODUTOS
# ============================================================
menu_gestao_produtos() {
    while true; do
        cabecalho
        echo -e "  ${NEGRITO}GESTÃO DE PRODUTOS${RESET}"
        separador
        echo "  1) Criar Produto"
        echo "  2) Listar Todos os Produtos"
        echo "  3) Consultar Produto Específico"
        echo "  4) Remover Produto"
        echo "  5) Atualizar Stock"
        separador
        echo "  0) Voltar"
        separador
        read -rp "  Opção: " op
        case "$op" in
            1) cadastrar_produto ;;
            2) listar_produtos ;;
            3) consultar_produto ;;
            4) remover_produto ;;
            5) atualizar_stock ;;
            0) return ;;
            *) echo -e "  ${VERMELHO}Opção inválida.${RESET}"; sleep 1 ;;
        esac
    done
}

# ============================================================
# INICIALIZAÇÃO DO MÓDULO
# ============================================================
inicializar_modulo_produtos() {
    garantir_diretorios_produtos
}

# Executar inicialização se o script for chamado diretamente
if [[ "${BASH_SOURCE[0]}" == "${0}" ]]; then
    inicializar_modulo_produtos
    echo "Módulo de produtos inicializado com sucesso!"
fi
