# Deploy do backend (Rampage Wheels) em um servidor

Passo a passo para colocar a API (Go) + PostgreSQL no ar com Docker Compose, Nginx e HTTPS.
Feito para um VPS Linux (Ubuntu 22.04/24.04). Troque `api.seudominio.com` pelo seu domínio e `SEU_IP` pelo IP do servidor.

Como funciona no final:

```
celular/PC --HTTPS/WSS--> Nginx (80/443) --127.0.0.1:8081--> container api (:8080) --> container postgres (rede interna)
                              └── /match/<porta> (opcional) --> Godot headless, dentro do container api
```

Só o Nginx fica aberto para a internet (portas 80 e 443, mais a 22 do SSH). A API e o Postgres ficam fechados.

---

**Já tem a API no ar e só quer atualizar?** Vá direto para o roteiro abaixo. As seções 0 a 14 são a instalação do zero.

## Roteiro: atualizar a VPS que já está no ar

Partes: **A** (seu PC), **B** (VPS, atualização com partida pelo relay), **C** (teste com 2 aparelhos), **D** (opcional: servidor de partida) e **E** (voltar atrás). Faça A, B e C primeiro.

**Relay** = o backend só repassa a posição de cada carro entre os aparelhos. **Servidor de partida** = um Godot sem tela, na VPS, que calcula o movimento.

### A. No seu computador: enviar ao GitHub

Na pasta do repositório do jogo, com tudo já commitado no `master`:

1. Envie o jogo: `git push origin master`
2. Separe só o backend: `git subtree split --prefix=backend -b backend-split`
3. Envie o backend: `git push https://github.com/AlissonDuarte/rampage-backend.git backend-split:main`

O push do passo 3 não precisa de `--force`. Se o Git recusar, pare e confira antes: alguém mudou o `rampage-backend` por fora.

### B. Na VPS: atualizar

4. Entre por SSH e descubra a pasta e os arquivos Compose em uso: `docker compose ls`. Entre na pasta que aparecer (todos os comandos abaixo são dentro dela).
5. Anote como está agora, para poder voltar:

```bash
git log -1 --oneline
docker compose exec -T postgres psql -U rampage rampage -c "SELECT version, dirty FROM schema_migrations"
docker compose exec -T postgres pg_dump -U rampage rampage | gzip > ~/rampage_antes.sql.gz
docker tag "$(docker compose images -q api)" rampage-api:anterior
```

Se o usuário ou o banco do seu `.env` não forem `rampage`, troque nos comandos.

6. Confira o `.env` (abra com `nano .env`; não copie o conteúdo para lugar nenhum):
   - `FILL_WITH_BOTS=true` (senão a partida só forma com 5 jogadores);
   - `MATCH_SERVER_TOKEN` preenchido e diferente do `JWT_SECRET`;
   - `MATCH_SERVER_ADDR=ws://match.local:9100` (ou sem essa linha);
   - **sem** `MATCH_SERVER_BIN` e `MATCH_SERVER_PROJECT`;
   - `HTTP_PORT` é `8081`; se não for, troque a porta nos comandos e no arquivo do Nginx.
7. Baixe e **reconstrua** (sem o `--build` o container continua com o código antigo). Se o `git pull` recusar por mudanças locais, veja `git status` antes de descartar qualquer coisa:

```bash
git pull --ff-only
docker compose up -d --build
docker compose logs --tail 30 api     # procure "migrações aplicadas" e "servidor iniciado"
curl -s http://127.0.0.1:8081/readyz
```

8. Nginx, rota do relay (sem isto o WebSocket da partida não abre):

```bash
sudo cp deploy/nginx-relay.conf /etc/nginx/snippets/rampage-relay.conf
sudo nano /etc/nginx/sites-available/rampage-api
```

O arquivo pode ter outro nome (`sudo grep -rl api.rampwheel.online /etc/nginx`). Dentro do bloco `server` que tem `listen 443`, acrescente `include snippets/rampage-relay.conf;`. No bloco `location /v1/ws` que já existe, acrescente `access_log off;` (o token vai na URL). Se o arquivo já tiver `location = /v1/match/ws` ou o antigo `location ~ ^/match/([0-9]+)`, **apague** os dois (o segundo é inseguro, ver seção 15). Depois:

```bash
sudo nginx -t && sudo systemctl reload nginx
```

9. Confira de fora:

```bash
curl -s -w ' %{http_code}\n' "https://api.rampwheel.online/v1/match/ws?match_id=x&token=y"
```

Certo: `não autorizado 401`. Se vier `404 page not found 404`, o container ainda é o antigo: confira o passo 7 (`git log -1` e `docker compose images`).

### C. Teste com 2 aparelhos

10. Os dois aparelhos precisam do jogo do `master` atual. No iPhone: GitHub > Actions > "iOS - build e TestFlight" > Run workflow, e instale pelo TestFlight. Como segundo aparelho vale outro celular ou o PC (`Jogar.bat`).
11. Nos dois, abra **PARTIDA ONLINE** e toque em **BUSCAR PARTIDA** com menos de 30 s de diferença (`MATCH_TIMEOUT`).
12. Toque em **ENTRAR NA ARENA** nos dois. No canto superior esquerdo deve aparecer `ONLINE · 2 jogador(es) na arena`, e cada um deve ver o carro do outro se mexer.

Se não aparecer: `docker compose logs --tail 100 api` e `sudo tail -20 /var/log/nginx/error.log`.

### D. Opcional: ligar o servidor de partida

Leia a seção 15 antes. Com o servidor atual, a partida online tem **só movimento**: sem dano, sem bots e sem pontuação. Faça esta parte só se for isso que quer testar.

13. Na VPS, confira que a faixa de portas está livre (o comando não deve listar nada) e que há uns 3 GB de disco: `ss -tlnp | grep -E ':910[0-5]\b'` e `df -h /`.
14. No **seu computador**, na pasta do repositório do jogo, empacote e envie o jogo (o `rampage-backend` não o contém). `<PASTA>` é a do passo 4:

```bash
git -c core.autocrlf=false archive --format=tar.gz "--add-virtual-file=GAME_COMMIT:$(git rev-parse --short master)" -o game.tar.gz master:jogo
scp game.tar.gz usuario@SEU_IP:<PASTA>/game.tar.gz
```

15. Na VPS, ligue o arquivo extra. Veja com `ls docker-compose*` se existe o `docker-compose.prod.yml` (seção 5.2; se não existir, crie antes). No `.env`:

```ini
COMPOSE_FILE=docker-compose.yml:docker-compose.prod.yml:docker-compose.match.yml
MATCH_SERVER_PORT_MIN=9100
MATCH_SERVER_PORT_MAX=9105
```

(se o `.env` antigo tiver `MATCH_SERVER_PORT_MAX=9299`, troque para `9105`)

16. Construa e suba. A primeira vez baixa o Godot (~70 MB) e importa o jogo. Se o pacote do jogo estiver quebrado, o build falha e a versão anterior continua no ar.

```bash
docker compose up -d --build
docker compose logs --tail 30 api
```

17. Nginx, rota do servidor de partida:

```bash
sudo cp deploy/nginx-partida.conf /etc/nginx/snippets/rampage-partida.conf
sudo nano /etc/nginx/sites-available/rampage-api     # include snippets/rampage-partida.conf; no mesmo bloco server 443
sudo nginx -t && sudo systemctl reload nginx
```

18. Repita a parte C. Em `docker compose logs -f api` devem aparecer `servidor de partida iniciado` e `SERVIDOR_PRONTO`. Se o servidor falhar, a partida cai no relay sozinha e o log mostra `alocador falhou`.

Para atualizar o jogo no servidor depois, repita os passos 14 e 16. O app e o `game.tar.gz` devem sair do **mesmo commit**.

### E. Voltar atrás

**Só desligar o servidor de partida:** tire `:docker-compose.match.yml` do `COMPOSE_FILE`, apague o `include snippets/rampage-partida.conf;` do Nginx e rode:

```bash
docker compose up -d --build
sudo nginx -t && sudo systemctl reload nginx
```

**Voltar à versão anterior inteira.** A versão nova acrescenta a migração 000003 (coluna `token`). A versão antiga **não sobe** enquanto ela existir (`no migration found for version 3`), então desfaça primeiro. Use o número anotado no passo 5 (normalmente `2`):

```bash
docker compose stop api
docker compose exec -T postgres psql -U rampage rampage -v ON_ERROR_STOP=1 -c "ALTER TABLE match_participants DROP COLUMN IF EXISTS token; UPDATE schema_migrations SET version = 2, dirty = false;"
# tire docker-compose.match.yml do COMPOSE_FILE, se tiver colocado
docker tag rampage-api:anterior "$(docker compose config --images | grep -v postgres | head -1)"
docker compose up -d --no-build api
```

Se o passo 5 mostrou `2` e a versão nova já estava com `3`, o comando acima é o suficiente. Se o passo 5 mostrou `3`, não mexa no banco. Se mostrou `1`, rode também `migrations/000002_match_scoring.down.sql` (apaga colunas de pontuação) e use `version = 1`.

O backup `~/rampage_antes.sql.gz` é o último recurso: restaurá-lo perde o que entrou depois dele.

**Regra de saldo (etapa 3):** não tem migração nova. Para voltar ao ranking antigo, use a versão anterior do código; as variáveis `MATCH_TARGET_SCORE`, `MATCH_DURATION`, `SCORE_KILL_POINTS` e `SCORE_DEATH_POINTS` são ignoradas por ela (`KILL_TARGET` também saiu; se estiver no `.env`, não faz efeito). Para só mudar os números, edite o `.env` e rode `docker compose up -d --no-build api`.

### F. Salas personalizadas (migração 000006)

A versão com salas acrescenta a migração **000006** (tabelas `rooms` e `room_players` e três colunas em
`matches`: `arena`, `bot_difficulty`, `custom`). Ela roda sozinha quando a API sobe; as linhas antigas não
mudam. Não precisa de Nginx novo (as rotas `/v1/rooms` são HTTP comum) nem de variável nova (opcionais:
`ROOM_LOBBY_TTL=30m`, `ROOM_ARENAS=deserto,neo_shangai`).

### G. Várias arenas (Neo Shangai)

Sem migração (a coluna `matches.arena` já existe). Variáveis novas, todas opcionais: `ROOM_ARENAS` agora
vale também para a fila e o padrão é `deserto,neo_shangai` (o id antigo `parque_do_deserto` é aceito e vira
`deserto`); `NEO_SHANGAI_MATCH_SIZE` (padrão 8, de 6 a 10) é o alvo de carros da fila da Neo Shangai.
**Se o `.env` da VPS já define `ROOM_ARENAS` (ex.: `parque_do_deserto`), inclua `neo_shangai`**, senão a arena
nova continua desligada em salas e na fila. Cliente antigo, que não manda `arena`, segue no `deserto`.

**Atualizar:** é o roteiro B de sempre (passos 5 a 7), com backup antes. Depois confira:

```bash
docker compose exec -T postgres psql -U rampage rampage -c "SELECT version, dirty FROM schema_migrations"   # 6 e false
curl -s -o /dev/null -w '%{http_code}\n' https://api.rampwheel.online/v1/rooms/current                       # 401 (sem login)
```

**Voltar atrás.** A versão anterior **não sobe** com a migração 6 aplicada (`no migration found for version 6`).
Desfaça a 6 antes de subir o código antigo (apaga as salas e as três colunas; as partidas continuam):

```bash
docker compose stop api
docker compose exec -T postgres psql -U rampage rampage -v ON_ERROR_STOP=1 < migrations/000006_rooms.down.sql
docker compose exec -T postgres psql -U rampage rampage -v ON_ERROR_STOP=1 -c "UPDATE schema_migrations SET version = 5, dirty = false"
# volte o código: git checkout <commit-anterior>  (ou a imagem rampage-api:anterior, passo 5)
docker compose up -d --build api
```

Use `version = 5` só se o passo 5 mostrou `5` antes da atualização; se mostrou outro número, use esse (e,
se for menor que 5, rode também os `.down.sql` das migrações entre os dois, do maior para o menor).
Rodar o `down` duas vezes não dá erro. O backup `~/rampage_antes.sql.gz` é o último recurso.

**Cuidados.** Salas vivem no banco, então reiniciar a API não derruba lobbies. O limite de tentativas do
`join` fica na memória (zera ao reiniciar). Uma partida de sala em andamento não é afetada pelo `down`.

---

### G. Só online com conta (sem migração)

Esta versão não tem migração nova nem variável nova. Fila, salas, party e WebSockets passam a recusar token de
convidado (`403`, `code: conta_necessaria`). Antes de atualizar, confira que `AUTH_GUEST_ENABLED=false` no `.env`
(é o padrão). Reverter é voltar o código/imagem anterior; não há `down`. Quem estava logado como convidado deixa
de conseguir renovar a sessão (`401`) e precisa entrar ou criar conta para jogar online.

### H. Perfil do jogador (migração 000007)

A versão com o perfil acrescenta a migração **000007**: duas colunas em `match_participants` (`car_model`,
`skin`, nulas nas partidas antigas) e um índice em `currency_transactions`. Roda sozinha quando a API sobe; as
linhas antigas não mudam e não há variável nova. Rotas novas: `GET /v1/profile/history` e `POST /v1/profile/avatar`
(HTTP comum, sem Nginx novo); `GET /v1/profile` passa a trazer os agregados. É o roteiro B de sempre (passos 5 a 7),
com backup antes. A maestria dos carros só aparece para partidas encerradas **depois** da atualização, com o
servidor de partida novo (ele precisa mandar `car_model` e `skin` no encerramento).

```bash
docker compose exec -T postgres psql -U rampage rampage -c "SELECT version, dirty FROM schema_migrations"   # 7 e false
```

**Voltar atrás.** A versão anterior **não sobe** com a migração 7 aplicada. Desfaça a 7 antes de subir o código antigo
(só apaga as duas colunas e o índice; partidas e carteiras ficam):

```bash
docker compose stop api
docker compose exec -T postgres psql -U rampage rampage -v ON_ERROR_STOP=1 < migrations/000007_profile_cars.down.sql
docker compose exec -T postgres psql -U rampage rampage -v ON_ERROR_STOP=1 -c "UPDATE schema_migrations SET version = 6, dirty = false"
# volte o código/imagem anterior e: docker compose up -d --build api
```

Use `version = 6` só se antes da atualização o número era 6 (senão o anterior a 7 no seu histórico).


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
MATCH_SERVER_ADDR=ws://match.local:9100        # valor neutro: o jogo usa o relay. O servidor de partida é a seção 15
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

    # relay da partida (arquivo do repositório: deploy/nginx-relay.conf)
    include snippets/rampage-relay.conf;

    # WebSocket do lobby
    location /v1/ws {
        access_log off;   # o token vai na URL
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
    # (o servidor de partida roda dentro do container e chama a API por dentro)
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
- **`/v1/service/` bloqueado**: o encerramento de partida (`/v1/service/matches/{id}/finish`) já exige `MATCH_SERVER_TOKEN` e nunca precisa estar visível na internet.

Copie o arquivo incluído e ative:

```bash
sudo cp /opt/rampage-wheels/backend/deploy/nginx-relay.conf /etc/nginx/snippets/rampage-relay.conf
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

# criar uma conta de teste (depois use /v1/auth/login). O convidado fica desligado (AUTH_GUEST_ENABLED=false):
# publique o jogo com a tela de login junto, senão a versão antiga perde o online
curl -s -X POST https://api.seudominio.com/v1/auth/register \
  -H 'Content-Type: application/json' -d '{"username":"teste_1","password":"troque-esta-senha","device_id":"teste-1"}'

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

O passo a passo completo, com como voltar, está no roteiro do início deste guia.

Faça um backup antes de atualizar quando houver migração nova. As migrações têm arquivos `.down.sql`, mas voltar atrás é manual.

Se a atualização falhar, siga a parte E do roteiro (só `git checkout` não basta quando houve migração).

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

## 15. Servidor de partida headless (opcional, desligado por padrão)

O backend sobe **um processo Godot sem tela por partida** (`internal/matchalloc`). Só liga quando o `docker-compose.match.yml` entra no `COMPOSE_FILE` (parte D do roteiro). Sem ele, a imagem é a mesma de sempre e a partida usa o relay.

| Arquivo | Papel |
| --- | --- |
| `Dockerfile.match` | API + Godot 4.6.1 oficial (hash conferido) + o jogo de `game.tar.gz`; o build sobe o servidor uma vez como teste |
| `docker-compose.match.yml` | repassa as `MATCH_SERVER_*`, publica `9100-9105` só em `127.0.0.1`, limita CPU e memória |
| `deploy/nginx-partida.conf` | rota `/match/<porta>` |

**O que o servidor atual (fase 2) faz:** movimento autoritativo com predição no cliente. **Não faz:** dano, bots e `/finish`; por isso a partida termina como `cancelled`, sem estatísticas. O combate no servidor é a fase 3.

**Nginx: atenção à segurança.** Uma versão anterior deste guia tinha `location ~ ^/match/([0-9]+)`, que encaminhava para **qualquer porta local** da VPS (inclusive outras aplicações). Se aplicou, apague e use `deploy/nginx-partida.conf`, que aceita só `9100-9105`. Se mudar a faixa no `.env`, mude também a expressão do Nginx. O `include` só deve ser feito com essas portas livres para o servidor de partida.

Variáveis (no `.env`; os padrões servem):

| Variável | Padrão no Docker | Descrição |
| --- | --- | --- |
| `MATCH_SERVER_TOKEN` | *(obrigatório)* | credencial do `/finish`, diferente do `JWT_SECRET` |
| `MATCH_SERVER_PORT_MIN` / `MAX` | `9100` / `9105` | uma porta por partida: é o máximo de partidas ao mesmo tempo |
| `MATCH_SERVER_PUBLIC_BASE` | `wss://api.rampwheel.online/match` | base do `server_addr` |
| `MATCH_SERVER_START_TIMEOUT` | `45s` | tempo para o servidor ficar pronto antes de cair no relay |
| `MATCH_CPUS` / `MATCH_MEMORY` | `3` / `3g` | limites do container (a VPS é compartilhada) |
| `MATCH_SWEEP_INTERVAL` / `MATCH_STALE_AFTER` | `1m` / `30m` | cancelamento de partidas órfãs |
| `MATCH_TARGET_SCORE` | `20` | saldo que encerra a partida (+2 por abate, -1 por morte); vai no campo `regras` ao servidor |
| `MATCH_DURATION` | `12m` | tempo máximo da partida (720 s); o que vier primeiro entre saldo e tempo encerra |
| `SCORE_KILL_POINTS` / `SCORE_DEATH_POINTS` | `2` / `1` | pesos do saldo, usados no ranking e nas regras enviadas |

Capacidade e limites (quantas partidas a VPS aguenta, como medir): `docs/CAPACIDADE.md`.
Antes de ligar, confirme que o `.env` tem `MATCH_SERVER_TOKEN` (obrigatório com este arquivo)
e que `MATCH_SERVER_PUBLIC_BASE` bate com a rota do Nginx (`wss://api.rampwheel.online/match`).

`MATCH_SERVER_BIN`, `PROJECT` e `BIND` são fixados pelo arquivo Compose.

Comportamento:

- O jogador só recebe o endereço depois que o processo imprime `SERVIDOR_PRONTO`. Se falhar ou não houver porta livre, recebe `server_addr` vazio e o jogo usa o relay.
- Cada jogador humano recebe um token próprio.
- O processo sai sozinho (ninguém entrou, todos saíram ou tempo máximo); sem `/finish`, a partida é cancelada sem pontuar.
- Consumo medido no PC com o servidor atual (fase 2, `SERVIDOR_PARTIDA.md` §9.3): ~330 MB de memória por processo e 17 a 42% de um núcleo, conforme o número de carros. A VPS não foi medida: rode a medição da `docs/CAPACIDADE.md` (seção 4) e acompanhe com `docker stats` antes de aumentar a faixa.

## Pendências do projeto que afetam a produção

- **Combate no servidor (fase 3):** dano, bots, placar e `/finish` pelo Godot ainda não existem. O backend já tem a regra de saldo (20 pontos ou 12 min) e o ranking por saldo, mas só se aplicam quando o servidor de partida passar a encerrar e chamar `/finish`.
- **WebSocket aceita qualquer origem** (`CheckOrigin` retorna `true` no código). Para app nativo isso é aceitável, mas vale restringir se algum dia houver cliente web.
- **Sign in with Apple** está pendente; exigência da Apple se houver login social no iOS.
- **Rate limit** é em memória e por IP: com mais de uma instância da API ele não é compartilhado.
- Não há monitoramento externo. Um serviço gratuito (UptimeRobot etc.) apontando para `/healthz` já avisa se cair.
- **Telemetria mobile (R2):** opcional. Defina `R2_ACCOUNT_ID`, `R2_BUCKET`, `R2_ACCESS_KEY_ID` e `R2_SECRET_ACCESS_KEY` apenas no `.env` da VPS (opcionais: `R2_PREFIX`, `R2_MAX_UPLOAD_BYTES`, `R2_PRESIGN_TTL_SECONDS`). Sem essas 4 variáveis o servidor sobe normalmente e `/v1/telemetry/upload-url` retorna `503 telemetry_disabled`.
