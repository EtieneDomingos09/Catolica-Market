# 🛒 Católica Market — Sistema de Gestão em Shell Script

Projecto desenvolvido para a disciplina de **Sistemas Operativos I**  
Docente: Prof. Djamila Quipipa · Universidade Católica de Angola

---

## 📋 Descrição

Sistema de gestão de supermercado desenvolvido inteiramente em **Bash Shell Script**, executado directamente no terminal Linux. Permite gerir utilizadores, grupos, permissões, produtos, stock, vendas e clientes sem depender de interfaces gráficas ou bases de dados externas.

Os dados são armazenados em ficheiros **CSV** e as passwords são protegidas com **hash SHA-256 + salt**.

---

## 📁 Estrutura do Repositório

```
catolica-market/
├── fase01_setup.sh       # Fase 1 — Estrutura de directorias e ficheiros
├── fase02_usuarios.sh    # Fase 2 — Sistema de login e gestão de utilizadores
└── README.md
```

### Estrutura criada em disco após execução

```
/opt/catolica_market/
├── produtos/         → produtos.csv
├── stock/            → stock.csv
├── clientes/         → clientes.csv
├── vendas/           → vendas.csv
├── caixas/
├── logs/             → sistema.log, logins.csv
├── backups/
├── rede/
├── usuarios/         → usuarios.csv
└── .senhas_seguras/  → ficheiros .hash (apenas root)
```

---

## ⚙️ Pré-requisitos

- Sistema operativo **Linux** (Ubuntu, Debian ou derivados)
- Terminal com suporte a cores ANSI
- Permissões de **root** ou **sudo**
- Utilitários: `bash`, `openssl`, `sha256sum`, `sed`, `grep` (presentes por omissão na maioria das distribuições)

---

## 🚀 Como Executar

### Fase 1 — Setup da Estrutura

Cria todas as directorias e ficheiros CSV com os cabeçalhos correctos.  
**Deve ser executado primeiro, uma única vez.**

```bash
sudo bash fase01_setup.sh
```

O que faz:
- Cria `/opt/catolica_market/` com todas as subpastas
- Cria os ficheiros `produtos.csv`, `clientes.csv`, `vendas.csv` e `stock.csv` com os cabeçalhos

---

### Fase 2 — Sistema de Login e Utilizadores

Inicia o sistema interactivo de gestão.

```bash
sudo bash fase02_usuarios.sh
```

O que faz ao arrancar:
- Cria as pastas de utilizadores e logs (se não existirem)
- Regista automaticamente o utilizador inicial **`gerente`** com password **`gerente123`**
- Abre o ecrã de login

> ⚠️ **Nota:** O `sudo` é necessário apenas para escrever em `/opt/` e proteger a pasta de senhas. O sistema **não cria utilizadores Linux** — os utilizadores existem apenas internamente no CSV.

---

## 🔐 Primeiro Acesso

Após executar a Fase 2, entra com as credenciais iniciais:

| Campo | Valor |
|---|---|
| Utilizador | `gerente` |
| Password | `gerente123` |

> 🔑 Recomenda-se alterar a password do `gerente` após o primeiro login.

---

## 👥 Grupos e Menus

O sistema tem **5 grupos**. O menu apresentado após login depende do grupo do utilizador:

| Grupo | Acesso |
|---|---|
| `gerentes` | Produtos, Stock, Vendas, Clientes, Relatórios, Gestão de Utilizadores |
| `admin_market` | Gestão de Utilizadores, Grupos, Backup, Rede, Logs, Sistema de Ficheiros |
| `stock` | Consultar/actualizar stock, alertas, entradas de mercadoria |
| `logistica` | Sincronização entre filiais, rede, transferências |
| `atendentes` | Registar vendas, consultar produtos, cartão de cliente |

### Como criar utilizadores para os outros grupos

O `gerente` já é criado automaticamente. Para aceder aos restantes menus:

1. Entra com `gerente` / `gerente123`
2. Vai a **Gestão de Utilizadores → Criar Utilizador**
3. Preenche username, nome completo, grupo e password
4. Faz logout
5. Entra com o novo utilizador — o menu do grupo correspondente abre automaticamente

---

## 🛡️ Segurança

- Passwords armazenadas com **SHA-256 + salt aleatório** (nunca em texto simples)
- Pasta `.senhas_seguras/` com permissão `700` (apenas root)
- Bloqueio automático após **3 tentativas falhadas** (60 segundos)
- Contas removidas ficam marcadas como `inativo` no CSV (auditoria preservada)
- Todos os logins, logouts e acções administrativas são registados em `logs/sistema.log` e `logs/logins.csv`

---

## 📌 Estado Actual do Projecto

| Funcionalidade | Estado |
|---|---|
| Estrutura de directorias | ✅ Fase 1 — Concluído |
| Sistema de login com hash | ✅ Fase 2 — Concluído |
| Gestão de utilizadores (CRUD) | ✅ Fase 2 — Concluído |
| Menus por grupo | ✅ Fase 2 — Concluído |
| Gestão de Produtos | 🔄 A implementar |
| Controlo de Stock | 🔄 A implementar |
| Registo de Vendas | 🔄 A implementar |
| Cartão de Cliente | 🔄 A implementar |
| Backup automático | 🔄 A implementar |
| Configuração de Rede / Filiais | 🔄 A implementar |
| Logs e Auditoria completa | 🔄 A implementar |

---

## 🗂️ Formato dos Ficheiros CSV

**`usuarios.csv`**
```
ID;USERNAME;NOME_COMPLETO;GRUPO;DATA_CRIACAO;ESTADO
U001;gerente;Gerente Principal;gerentes;2026-05-26;ativo
```

**`produtos.csv`**
```
CODIGO;NOME;CATEGORIA;PRECO;DESCONTO_CARTAO
```

**`clientes.csv`**
```
ID_CARTAO;NOME;SALDO;FILIAL_ORIGEM
```

**`vendas.csv`**
```
DATA;HORA;CAIXA;OPERADOR;ID_CARTAO;TOTAL;DESCONTO
```

**`stock.csv`**
```
CODIGO_PRODUTO;QUANTIDADE;LOCALIZACAO
```

**`logins.csv`**
```
DATA;HORA;USERNAME;GRUPO;ACAO;RESULTADO
```

---

## 👨‍💻 Contribuição

Para dar continuidade ao projecto, cada membro da equipa deve:

1. Clonar o repositório
2. Executar as fases 1 e 2 localmente para testar
3. Implementar as funcionalidades marcadas como 🔄 nos submenus correspondentes
4. As funções que mostram `em_desenvolvimento` estão prontas para receber o código — basta substituir a chamada `em_desenvolvimento` pela lógica real

---

*Projecto académico — Sistemas Operativos I · 2026*
