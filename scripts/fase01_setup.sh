#!/bin/bash
# fase01_setup.sh — executar como root ou com sudo

# Criar todas as pastas do sistema (incluindo usuarios/)
mkdir -p /opt/catolica_market/{produtos,stock,clientes,vendas,caixas,logs,backups,rede,usuarios}

# Criar os ficheiros CSV com os cabeçalhos corretos
echo "CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO" \
  > /opt/catolica_market/produtos/produtos.csv

echo "ID_CARTAO;NOME;SALDO;FILIAL_ORIGEM" \
  > /opt/catolica_market/clientes/clientes.csv

echo "DATA;HORA;CAIXA;OPERADOR;ID_CARTAO;TOTAL;DESCONTO" \
  > /opt/catolica_market/vendas/vendas.csv

echo "CODIGO_PRODUTO;QUANTIDADE;LOCALIZACAO" \
  > /opt/catolica_market/stock/stock.csv

echo "Estrutura criada com sucesso!"
ls /opt/catolica_market/
