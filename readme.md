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


## Geração de faturas pdf

1. As faturas são guardadas em uyma pasta com nome de faturas.
2. Ao se criar uma fatura, o sistema verifica se há uma pasta chamda fatura, senão haver ela cria
3. use "sudo apt install wkhtmltopdf -y" para permitir geração de pdf

---

sudo apt install zbar-tools qrencode


✅ Fase 01 — Etiene &nbsp;|&nbsp; ✅ Fase 02 — Indira &nbsp;|&nbsp; 🔄 Fases 03–11 — Em desenvolvimento
