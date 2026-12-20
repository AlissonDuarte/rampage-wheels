# Deploy do backend (Rampage Wheels) em um servidor

Passo a passo para colocar a API (Go) + PostgreSQL no ar com Docker Compose, Nginx e HTTPS.
Feito para um VPS Linux (Ubuntu 22.04/24.04). Troque `api.seudominio.com` pelo seu domínio e `SEU_IP` pelo IP do servidor.

Como funciona no final:

```
celular/PC --HTTPS/WSS--> Nginx (80/443) --127.0.0.1:8081--> container api (:8080) --> container postgres (rede interna)
```

Só o Nginx fica aberto para a internet (portas 80 e 443, mais a 22 do SSH). A API e o Postgres ficam fechados.

---

## 0. O que você precisa antes

- Um VPS com Ubuntu, 1 vCPU / 1–2 GB de RAM já serve para começar.
- Um domínio (ou subdomínio) cujo DNS você controla.
- Acesso ao repositório (`rampage-wheels`). Se for privado, uma chave de deploy ou token.

## 1. DNS

No painel do seu domínio, crie:

| Tipo | Nome | Valor |
| --- | --- | --- |
| A | `api` | `SEU_IP` |
| AAAA | `api` | IPv6 do servidor (só se existir; senão não crie) |

Confira (pode levar de minutos a horas): `dig +short api.seudominio.com` deve devolver `SEU_IP`.
O HTTPS (passo 8) só funciona depois que o DNS estiver resolvendo.

## 2. Preparar o servidor

Entre como root pela primeira vez e crie um usuário comum:

```bash
adduser deploy
usermod -aG sudo deploy
mkdir -p /home/deploy/.ssh && cp ~/.ssh/authorized_keys /home/deploy/.ssh/
chown -R deploy:deploy /home/deploy/.ssh && chmod 700 /home/deploy/.ssh && chmod 600 /home/deploy/.ssh/authorized_keys
```

Abra **outro terminal** e teste `ssh deploy@SEU_IP` antes de fechar o de root. Depois, em `/etc/ssh/sshd_config`, deixe:

```
PermitRootLogin no
PasswordAuthentication no
```

e rode `sudo systemctl restart ssh`.

Atualizações e firewall:

```bash
sudo apt update && sudo apt upgrade -y
sudo apt install -y ufw fail2ban unattended-upgrades ca-certificates curl git
sudo ufw default deny incoming && sudo ufw default allow outgoing
sudo ufw allow OpenSSH
sudo ufw allow 80/tcp
sudo ufw allow 443/tcp
sudo ufw enable
sudo systemctl enable --now fail2ban
```

> Atenção: o Docker **ignora o ufw** para portas publicadas. Por isso, no passo 5, a API e o Postgres são publicados só em `127.0.0.1`.
> Se o seu provedor tem firewall de painel (security group), libere lá também apenas 22, 80 e 443.

## 3. Instalar Docker e Compose

Pelo repositório oficial do Docker:

```bash
sudo install -m 0755 -d /etc/apt/keyrings
sudo curl -fsSL https://download.docker.com/linux/ubuntu/gpg -o /etc/apt/keyrings/docker.asc
sudo chmod a+r /etc/apt/keyrings/docker.asc
echo "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.asc] https://download.docker.com/linux/ubuntu $(. /etc/os-release && echo $VERSION_CODENAME) stable" | sudo tee /etc/apt/sources.list.d/docker.list
sudo apt update
sudo apt install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
sudo usermod -aG docker deploy   # saia e entre de novo no SSH para valer
docker compose version            # precisa ser 2.24 ou mais novo (usado no passo 5)
```

## 4. Baixar o código

```bash
sudo mkdir -p /opt/rampage-wheels && sudo chown deploy:deploy /opt/rampage-wheels
cd /opt/rampage-wheels
git clone <URL-do-repositorio> .
cd backend
```

Repositório privado: gere uma chave no servidor (`ssh-keygen -t ed25519`), cadastre a `.pub` como **Deploy key** (somente leitura) no GitHub e clone por SSH.

## 5. Configurar o ambiente (produção)

### 5.1 O `.env`

```bash
cp .env.example .env
nano .env
chmod 600 .env
```

Valores que **precisam** mudar:

```ini
# senha do banco: use só letras e números (hex), para não quebrar a URL de conexão
POSTGRES_PASSWORD=<openssl rand -hex 24>

# assina os tokens de login; nunca reutilize e nunca comite
JWT_SECRET=<openssl rand -hex 32>

# protege o encerramento de partidas; precisa ser DIFERENTE do JWT_SECRET
MATCH_SERVER_TOKEN=<openssl rand -hex 32>

HTTP_PORT=8081
FILL_WITH_BOTS=true           # com poucos jogadores, completa a partida com bots
MATCH_SERVER_ADDR=wss://match.seudominio.com   # o servidor de partida ainda é um stub: ajuste quando existir
CORS_ALLOWED_ORIGINS=*        # o app nativo não usa CORS; restrinja só se houver cliente web
LOG_LEVEL=info
```

Gere cada segredo com `openssl rand -hex 32` e cole no arquivo. Guarde uma cópia no seu gerenciador de senhas: se perder o `POSTGRES_PASSWORD` depois que o volume existir, o banco não abre.

### 5.2 Fechar as portas e limitar logs

O `docker-compose.yml` do repositório publica o Postgres em todas as interfaces (`5432`) e a API em `8081`. No servidor, fecha-se isso com um arquivo de sobreposição. Crie `docker-compose.prod.yml` ao lado do compose:

```yaml
services:
  postgres:
    ports: !reset []
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }
  api:
    ports: !override
      - "127.0.0.1:${HTTP_PORT:-8081}:8080"
    logging:
      driver: json-file
      options: { max-size: "10m", max-file: "3" }
```

Se o seu Compose for anterior ao 2.24 e `!reset`/`!override` derem erro, edite direto o `docker-compose.yml`: apague o bloco `ports` do `postgres` e troque o do `api` por `"127.0.0.1:${HTTP_PORT:-8081}:8080"`.

## 6. Subir e conferir

```bash
cd /opt/rampage-wheels/backend
docker compose -f docker-compose.yml -f docker-compose.prod.yml up -d --build
docker compose ps                      # postgres e api como "healthy"
docker compose logs -f api             # as migrações rodam sozinhas no start
curl -s http://127.0.0.1:8081/healthz  # ok
curl -s http://127.0.0.1:8081/readyz   # ok quando o banco responde
```

Confirme que o Postgres não está exposto: `ss -tlnp | grep -E '5432|8081'` deve mostrar `8081` só em `127.0.0.1` e nada em `5432`.

Para não digitar os dois `-f` toda vez, crie um atalho no `.env`: `COMPOSE_FILE=docker-compose.yml:docker-compose.prod.yml`. Depois basta `docker compose up -d --build`.

## 7. Nginx

```bash
sudo apt install -y nginx
```

Crie `/etc/nginx/sites-available/rampage-api` (por enquanto só HTTP; o Certbot completa o HTTPS no passo 8):

```nginx
# aceita o upgrade para WebSocket
map $http_upgrade $connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen 80;
    listen [::]:80;
    server_name api.seudominio.com;

    client_max_body_size 1m;

    # WebSocket do lobby
    location /v1/ws {
        proxy_pass http://127.0.0.1:8081;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
    }

    # rotas internas do servidor de partida: bloqueadas para a internet
    # (quando o servidor de partida existir, troque por: allow IP_DELE; deny all;)
    location /v1/service/ {
        return 404;
    }

    location / {
        proxy_pass http://127.0.0.1:8081;
        proxy_http_version 1.1;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_set_header X-Forwarded-For $remote_addr;
        proxy_set_header X-Forwarded-Proto $scheme;
        proxy_read_timeout 30s;
    }
}
```

Dois pontos importantes nessa configuração:

- **`X-Forwarded-For $remote_addr`** (e não `$proxy_add_x_forwarded_for`): o limite de requisições da API usa o primeiro IP desse cabeçalho. Se o Nginx repassasse o que o cliente mandou, qualquer um poderia fingir ser outro IP e fugir do limite.
- **`/v1/service/` bloqueado**: o encerramento de partida (`/v1/service/matches/{id}/finish`) já exige `MATCH_SERVER_TOKEN`, mas não precisa estar visível na internet enquanto o servidor de partida não existir.

Ative e teste:

```bash
sudo ln -s /etc/nginx/sites-available/rampage-api /etc/nginx/sites-enabled/
sudo rm -f /etc/nginx/sites-enabled/default
sudo nginx -t && sudo systemctl reload nginx
curl -s http://api.seudominio.com/healthz
```

## 8. HTTPS com Let's Encrypt

```bash
sudo apt install -y certbot python3-certbot-nginx
sudo certbot --nginx -d api.seudominio.com --redirect -m seu@email.com --agree-tos
sudo certbot renew --dry-run     # confirma que a renovação automática funciona
```

O Certbot edita o arquivo do passo 7, adiciona o bloco `443 ssl` e o redirecionamento de 80 para 443. A renovação roda sozinha por um timer do sistema (`systemctl list-timers | grep certbot`).

Depois que tudo estiver funcionando, dentro do bloco `server { listen 443 ... }` você pode adicionar HSTS:

```nginx
add_header Strict-Transport-Security "max-age=31536000" always;
```

## 9. Teste de fora do servidor

No seu computador:

```bash
curl -s https://api.seudominio.com/healthz

# login de convidado
curl -s -X POST https://api.seudominio.com/v1/auth/guest \
  -H 'Content-Type: application/json' -d '{"device_id":"teste-1"}'

# WebSocket (precisa do access_token da resposta acima; ferramenta: npm i -g wscat)
wscat -c "wss://api.seudominio.com/v1/ws?token=<access_token>"
```

Esperado: `healthz` responde, o login devolve tokens e o `wscat` conecta e fica aberto. Se o `wscat` cair logo, revise os cabeçalhos `Upgrade`/`Connection` do passo 7.

## 10. Apontar o jogo (Godot) para o servidor

- API: `https://api.seudominio.com`
- WebSocket: `wss://api.seudominio.com/v1/ws?token=...`

No iPhone, o HTTPS é obrigatório (App Transport Security), então não use `http://` nem `ws://` fora do desenvolvimento.

## 11. Backup do banco

```bash
sudo mkdir -p /opt/backups && sudo chown deploy:deploy /opt/backups
```

Script `/opt/rampage-wheels/backup.sh`:

```bash
#!/bin/bash
set -e
cd /opt/rampage-wheels/backend
set -a; . ./.env; set +a
docker compose exec -T postgres pg_dump -U "${POSTGRES_USER:-rampage}" "${POSTGRES_DB:-rampage}" | gzip > /opt/backups/rampage_$(date +%F).sql.gz
find /opt/backups -name 'rampage_*.sql.gz' -mtime +14 -delete
```

```bash
chmod +x /opt/rampage-wheels/backup.sh
crontab -e   # adicione:  0 4 * * * /opt/rampage-wheels/backup.sh
```

Restaurar (em um banco vazio): `gunzip -c rampage_AAAA-MM-DD.sql.gz | docker compose exec -T postgres psql -U rampage rampage`.
Copie os backups também para fora do servidor (outro provedor, bucket, seu computador). Backup só no mesmo disco não protege de perda do servidor. Teste a restauração pelo menos uma vez.

## 12. Atualizar a versão

```bash
cd /opt/rampage-wheels && git pull
cd backend
docker compose up -d --build     # migrações novas rodam sozinhas ao subir
docker compose logs --tail 50 api
curl -s https://api.seudominio.com/healthz
```

Faça um backup antes de atualizar quando houver migração nova. As migrações têm arquivos `.down.sql`, mas voltar atrás é manual.

Se a atualização falhar: `git checkout <commit-anterior>` e `docker compose up -d --build` de novo.

## 13. Comandos do dia a dia

```bash
docker compose ps                    # estado
docker compose logs -f api           # logs da API
docker compose restart api           # reiniciar só a API
docker compose down                  # derruba (mantém os dados no volume pgdata)
docker system df                     # espaço usado pelo Docker
sudo nginx -t && sudo systemctl reload nginx
sudo tail -f /var/log/nginx/error.log
```

**Nunca** use `docker compose down -v` em produção: o `-v` apaga o volume do banco.

## 14. Checklist final

- [ ] DNS resolve para o IP do servidor
- [ ] SSH só por chave, sem login de root
- [ ] `ufw` ativo com 22, 80 e 443
- [ ] `.env` com `chmod 600`, sem senhas padrão (`POSTGRES_PASSWORD`, `JWT_SECRET` e `MATCH_SERVER_TOKEN` gerados)
- [ ] Postgres sem porta publicada; API só em `127.0.0.1`
- [ ] HTTPS válido e renovação testada (`certbot renew --dry-run`)
- [ ] `X-Forwarded-For $remote_addr` no Nginx
- [ ] `wscat` conectando em `wss://`
- [ ] Backup diário rodando e restauração testada
- [ ] Segredos guardados fora do repositório

## 15. Servidor de partida headless (Fase 2)

O backend sobe **um processo Godot headless por partida** (alocador em
`internal/matchalloc`). O binário e o projeto vêm do `.env`; se `MATCH_SERVER_BIN`
ou `MATCH_SERVER_PROJECT` estiverem vazios, o alocador fica **desligado** e o
fluxo do stub (`MATCH_SERVER_ADDR`) continua.

Variáveis (todas em `.env.example`):

| Variável | Padrão | Descrição |
| --- | --- | --- |
| `MATCH_SERVER_BIN` | *(vazio)* | caminho do binário `godot` |
| `MATCH_SERVER_PROJECT` | *(vazio)* | diretório do projeto Godot (passado em `--path`) |
| `MATCH_SERVER_SCENE` | `res://servidor/partida.tscn` | cena do servidor |
| `MATCH_SERVER_PORT_MIN` / `MAX` | `9100` / `9299` | faixa de portas (uma por partida) |
| `MATCH_SERVER_PUBLIC_BASE` | `wss://api.rampwheel.online/match` | base pública do `server_addr` |
| `MATCH_SERVER_TOKEN` | *(vazio)* | token do `/finish` (distinto de `JWT_SECRET`) |
| `MATCH_SWEEP_INTERVAL` | `1m` | frequência do sweeper de partidas órfãs |
| `MATCH_STALE_AFTER` | `30m` | idade em que uma partida ativa vira órfã |

Comportamento:

- Ao formar a partida, o alocador escolhe uma porta livre, escreve um arquivo de
  configuração JSON (com `porta`, `bind=127.0.0.1`, `match_id`, `assentos` e os
  tempos `espera_s`/`vazio_s`/`max_s`), lança o processo e entrega
  `server_addr = MATCH_SERVER_PUBLIC_BASE/<porta>`.
- O token de assento é **por participante humano** (coluna
  `match_participants.token`); cada jogador recebe só o seu em `room_ready` e em
  `/v1/matchmaking/status` (o campo continua `server_token`).
- Quando o processo sai (qualquer código), o backend marca a partida como
  `cancelled` **sem pontuar**, se o `/finish` ainda não a encerrou. Um sweeper
  periódico cobre partidas órfãs deixadas por um restart do backend.

### Nginx (bloco para o dono aplicar na VPS)

O servidor Godot escuta em `127.0.0.1:<porta>` (sem TLS). O Nginx termina o TLS e
rota `/match/<porta>` para o processo certo. **O token vai na query string, então
o access_log dessa rota é desligado** para não gravar segredos:

```nginx
map $http_upgrade $connection_upgrade {
    default upgrade;
    ''      close;
}

server {
    listen 443 ssl;
    server_name api.rampwheel.online;
    # ... blocos ssl existentes (certbot) ...

    location ~ ^/match/([0-9]+) {
        set $match_port $1;
        proxy_pass http://127.0.0.1:$match_port$request_uri;
        proxy_http_version 1.1;
        proxy_set_header Upgrade $http_upgrade;
        proxy_set_header Connection $connection_upgrade;
        proxy_set_header Host $host;
        proxy_set_header X-Real-IP $remote_addr;
        proxy_read_timeout 3600s;
        proxy_send_timeout 3600s;
        access_log off; # token na query: não registrar
    }
}
```

O servidor Godot ignora o caminho e lê só a query (`?match_id=...&token=...`),
então o `$request_uri` com `/match/<porta>?...` não atrapalha.

Atenção: as portas `9100–9299` ficam em `127.0.0.1` (o Godot binda loopback),
então **não** abra essa faixa no `ufw` nem no security group do provedor.

## Pendências do projeto que afetam a produção

- **Servidor de partida:** o alocador (Fase 2) já sobe o processo headless e
  entrega o `server_addr` real; o próprio servidor Godot (simulação da arena) é
  trabalho do GODOT ENGINEER no branch `servidor-partida`.
- **WebSocket aceita qualquer origem** (`CheckOrigin` retorna `true` no código). Para app nativo isso é aceitável, mas vale restringir se algum dia houver cliente web.
- **Sign in with Apple** está pendente; exigência da Apple se houver login social no iOS.
- **Rate limit** é em memória e por IP: com mais de uma instância da API ele não é compartilhado.
- Não há monitoramento externo. Um serviço gratuito (UptimeRobot etc.) apontando para `/healthz` já avisa se cair.
