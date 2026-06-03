# 🛒 Católica Market — Gestão de Supermercado em Shell Script

**Disciplina:** Sistemas Operativos I · Prof. Djamila Quipipa · 2026

---

## Estrutura do Projecto

```
scripts/
├── catolica_market.sh   ← ponto de entrada do sistema
├── fase01_setup.sh      ← cria as pastas e ficheiros CSV
├── fase02_usuarios.sh   ← biblioteca de utilizadores (carregada pelo main)
├── fase03_produtos.sh   ← Amarildo 🔄
├── fase04_stock.sh      ← Amarildo + Joyce 🔄
├── fase05_caixas.sh     ← Joyce 🔄
├── fase06_cartao.sh     ← Indira + Manuel 🔄
├── fase07_backup.sh     ← Joyce + Etiene 🔄
├── fase08_limpeza.sh    ← Joyce 🔄
├── fase09_ficheiros.sh  ← Amarildo 🔄
├── fase10_rede.sh       ← Manuel 🔄
└── fase11_auditoria.sh  ← Etiene + Indira 🔄
```

---

## Como Executar

**1. Primeira vez — criar a estrutura:**
```bash
sudo bash fase01_setup.sh
```

**2. Copiar os scripts para o sistema:**
```bash
sudo cp scripts/*.sh /opt/catolica_market/scripts/
```

**3. Iniciar o sistema:**
```bash
sudo bash /opt/catolica_market/scripts/catolica_market.sh
```

**Credenciais iniciais:**
| Utilizador | Password | Perfil |
|---|---|---|
| `admin` | `admin123` | Administrador |

> Cria os restantes utilizadores em **Gestão de Utilizadores** após o primeiro login.

---

## Perfis disponíveis

| Perfil | Acesso |
|---|---|
| `admin` | Utilizadores, logs, backup, rede, auditoria |
| `gerente` | Utilizadores, vendas, stock, cartão de cliente |
| `logistica` | Produtos, stock, cartão, ficheiros, rede |
| `atendente` | Vendas, caixas, produtos, cartão de cliente |

---

## Como contribuir (cada membro)

1. Cria o teu ficheiro `faseXX_nome.sh` na pasta `scripts/`
2. Dentro dele, define uma função `menu_nome()` — o main já a chama automaticamente quando o ficheiro existir
3. Faz commit apenas do teu ficheiro — não alteres o `catolica_market.sh` nem a `fase02`

---

✅ Fase 01 — Etiene &nbsp;|&nbsp; ✅ Fase 02 — Indira &nbsp;|&nbsp; ✅ Fase 06 — Indira + Manuel &nbsp;|&nbsp; 🔄 Outras fases — Em desenvolvimento

---

## Fase 06 — Cartão de Cliente & Saldo Centralizado

### O problema que resolve

A reitora Maria da Assunção foi à filial do Huambo e o seu cartão foi recusado porque o sistema da filial não tinha os dados da filial de Luanda. Esta fase resolve isso com uma base centralizada de clientes sincronizável entre filiais.

### Ficheiros criados automaticamente

```
/opt/catolica_market/clientes/
├── clientes.csv            ← base de dados de cartões
└── movimentos_cartao.csv   ← histórico completo de operações
```

**Formato `clientes.csv`:**
```
ID_CARTAO;NOME_CLIENTE;SALDO_KZ;DATA_REGISTO;FILIAL_ORIGEM
C001;Maria da Assuncao;10000.00;2024-01-10;Luanda
```

**Formato `movimentos_cartao.csv`:**
```
ID_MOV;DATA;HORA;ID_CARTAO;TIPO;VALOR;SALDO_ANTERIOR;SALDO_NOVO;ID_VENDA;FILIAL;OPERADOR
```

### O que o módulo faz (menu_cartao)

| Opção | Função |
|---|---|
| 1 | Aderir cliente — cria cartão com ID automático e saldo inicial |
| 2 | Listar todos os clientes registados |
| 3 | Consultar saldo e dados de um cartão |
| 4 | Carregar saldo (recarregar cartão) |
| 5 | Simular compra — demo independente da Fase 05 |
| 6 | Histórico de movimentos (por cartão ou todos) |
| 7 | Estado da sincronização entre filiais |

### Integração com a Fase 05 (Caixas)

Ao registar uma venda, se o cliente usar cartão, o sistema agora:
1. Pede o **ID do cartão**
2. Verifica se o cartão **existe** em `clientes.csv`
3. Verifica se tem **saldo suficiente**
4. Mostra nome do cliente + saldo actual + desconto aplicado
5. Após confirmação, **debita o saldo** e regista o movimento no histórico
6. Liga o movimento à venda pelo `ID_VENDA`

Se o cartão não existir: mensagem clara — *"Cartão não registado — possível causa: base não sincronizada com esta filial."*

### Sincronização entre filiais (preparada para a Fase 10)

A função de sincronização via `rsync` já existe mas fica **desactivada** até a Fase 10 configurar a rede e SSH sem senha.

Para activar na Fase 10:
```bash
# 1. Criar ficheiro de filiais:
mkdir -p /opt/catolica_market/rede
cat > /opt/catolica_market/rede/filiais_cartao.conf << 'EOF'
Huambo;user@192.168.1.10;/opt/catolica_market/clientes/
Benguela;user@192.168.1.11;/opt/catolica_market/clientes/
EOF

# 2. Activar sincronização automática:
export CARTAO_SYNC_ATIVA=1
```

---

## Como executar no Ubuntu (passo a passo)

### 1. Clonar o repositório (se ainda não tiveres)
```bash
git clone https://github.com/<teu-utilizador>/Catolica-Market.git
cd Catolica-Market
```

### 2. Mudar para a branch da Fase 06
```bash
git checkout codex/fase06-cartao-cliente
```

### 3. Criar a estrutura de diretórios
```bash
sudo bash scripts/fase01_setup.sh
```

### 4. Copiar os scripts para o sistema
```bash
sudo cp scripts/*.sh /opt/catolica_market/scripts/
sudo chmod +x /opt/catolica_market/scripts/*.sh
```

### 5. Iniciar o sistema
```bash
sudo bash /opt/catolica_market/scripts/catolica_market.sh
```

### Primeiro login
| Utilizador | Password | Perfil |
|---|---|---|
| `admin` | `admin123` | Administrador |

### Demonstrar o caso da Reitora Maria da Assunção
1. Login como `admin`
2. **Cartão de Cliente → 3) Consultar cartão** → escreve `C001`
   - Verás: Maria da Assunção, saldo KZ 10000.00, filial Luanda
3. **Cartão de Cliente → 5) Simular compra** → cartão `C001`, valor `3000`, desconto `5`
   - O sistema valida, aplica desconto e debita o saldo
4. **Cartão de Cliente → 6) Histórico** → cartão `C001`
   - Verás o movimento COMPRA com data, hora, filial e operador registados

---

## Trabalho com Git (por terminal)

### Ver em que branch estás
```bash
git branch
git status
```

### Guardar o teu trabalho
```bash
git add scripts/fase06_cartao.sh
git commit -m "Fase 06: funcionalidade X implementada"
```

### Enviar para o GitHub
```bash
git push origin codex/fase06-cartao-cliente
```

### Abrir Pull Request (para juntar ao main depois)
Vai ao GitHub → o teu repositório → verás o botão "Compare & pull request" para a tua branch.

---
