#!/bin/bash
# Script autónomo de backup — gerado pelo fase07_backup.sh
# Chamado pelo cron; não depende do menu principal.
BASE="/opt/catolica_market"
LOG="$BASE/logs/sistema.log"
BACKUP_DIR="$BASE/backups"
BACKUP_MAX=7

mkdir -p "$BACKUP_DIR"
timestamp=$(date '+%Y%m%d_%H%M%S')
nome="backup_${timestamp}.tar.gz"
pastas=()
for p in produtos stock vendas clientes usuarios caixas logs; do
    [ -d "$BASE/$p" ] && pastas+=("$BASE/$p")
done
if tar -czf "$BACKUP_DIR/$nome" "${pastas[@]}" 2>/dev/null; then
    # [FIX-1] Usar ${nome} em vez de $\nome (bug original)
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USER:cron | ACAO:BACKUP_AUTO | INFO:${nome} OK" >> "$LOG"
    # Remover backups acima do máximo (sem pipe para evitar subshell)
    mapfile -t antigos < <(ls -1t "$BACKUP_DIR"/backup_*.tar.gz 2>/dev/null | tail -n +$(( BACKUP_MAX + 1 )))
    for f in "${antigos[@]}"; do
        rm -f "$f"
    done
else
    echo "$(date '+%Y-%m-%d %H:%M:%S') | USER:cron | ACAO:BACKUP_AUTO | INFO:ERRO ao criar ${nome}" >> "$LOG"
fi
