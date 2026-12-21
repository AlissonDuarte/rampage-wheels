#!/usr/bin/env bash
# Atualiza a API e o servidor de partida na VPS, sem passos manuais.
# Uso (na VPS, como root):  bash scripts/deploy.sh
# Pode ser chamado por SSH ou por um CI. Pode rodar quantas vezes quiser.
#
# Variáveis opcionais:
#   JOGO_REPO, JOGO_REF  repositório e branch/tag do jogo (padrão: rampage-wheels, main)
#   JOGO_DIR             cópia local do jogo (padrão: ../rampage-wheels-src)
#   NGINX_SITE           arquivo do site no Nginx
#   API_DOMINIO          domínio público da API
set -euo pipefail

main() {
    cd "$(dirname "${BASH_SOURCE[0]}")/.."

    if command -v flock >/dev/null; then
        exec 9>.deploy.lock
        flock -n 9 || erro "já existe um deploy em andamento"
    fi

    # Atualiza o backend e recomeça, para rodar a versão nova deste script.
    if [ -z "${DEPLOY_ATUALIZADO:-}" ]; then
        passo "Atualizando o backend"
        git pull --ff-only
        DEPLOY_ATUALIZADO=1 exec bash scripts/deploy.sh
    fi

    local repo="${JOGO_REPO:-https://github.com/AlissonDuarte/rampage-wheels.git}"
    local ref="${JOGO_REF:-main}"
    local jogo="${JOGO_DIR:-../rampage-wheels-src}"
    local site="${NGINX_SITE:-/etc/nginx/sites-enabled/rampage-api}"
    local dominio="${API_DOMINIO:-api.rampwheel.online}"
    [ -f .env ] || erro "não há .env nesta pasta (docs/DEPLOY.md, seção 5)"

    passo "Baixando o jogo ($ref)"
    [ -d "$jogo/.git" ] || git clone --depth 1 "$repo" "$jogo"
    git -C "$jogo" fetch --depth 1 origin "$ref"
    git -C "$jogo" checkout --quiet --force --detach FETCH_HEAD
    git -C "$jogo" -c core.autocrlf=false archive --format=tar.gz -o "$PWD/game.tar.gz.tmp" HEAD:jogo
    mv game.tar.gz.tmp game.tar.gz
    echo "jogo no commit $(git -C "$jogo" rev-parse --short HEAD)"

    passo "Conferindo o .env"
    configurar_env

    passo "Backup do banco"
    backup_banco

    passo "Construindo e subindo"
    docker compose up -d --build

    passo "Nginx"
    configurar_nginx "$site"

    passo "Conferindo"
    conferir "$dominio"
    echo
    echo "Pronto."
}

passo() { printf '\n== %s ==\n' "$1"; }
erro() { echo "ERRO: $1" >&2; exit 1; }
valor() { sed -n "s/^$1=//p" .env | tail -1; }

# Grava NOME=valor no .env (substitui a linha, sem mostrar nada).
definir() {
    sed -i "/^$1=/d" .env
    [ -z "$(tail -c1 .env)" ] || echo >>.env
    printf '%s=%s\n' "$1" "$2" >>.env
}

configurar_env() {
    local arquivos antigo
    antigo="$(cat .env)"
    arquivos="$(valor COMPOSE_FILE)"
    if [ -z "$arquivos" ]; then
        arquivos=docker-compose.yml
        local extra
        for extra in docker-compose.prod.yml docker-compose.override.yml; do
            [ -f "$extra" ] && arquivos="$arquivos:$extra"
        done
    fi
    case ":$arquivos:" in
        *:docker-compose.match.yml:*) ;;
        *) definir COMPOSE_FILE "$arquivos:docker-compose.match.yml" ;;
    esac
    [ -n "$(valor MATCH_SERVER_TOKEN)" ] || definir MATCH_SERVER_TOKEN "$(openssl rand -hex 32)"
    [ "$(valor MATCH_SERVER_PORT_MIN)" = 9100 ] || definir MATCH_SERVER_PORT_MIN 9100
    [ "$(valor MATCH_SERVER_PORT_MAX)" = 9105 ] || definir MATCH_SERVER_PORT_MAX 9105
    if [ "$antigo" != "$(cat .env)" ]; then
        (umask 077; printf '%s\n' "$antigo" >"$HOME/rampage.env.bak")
        echo ".env ajustado (cópia anterior em ~/rampage.env.bak)"
    else
        echo ".env sem mudanças"
    fi
}

backup_banco() {
    local usuario banco pasta="$HOME/rampage-backups" arquivo
    if [ -z "$(docker compose ps -q postgres 2>/dev/null)" ]; then
        echo "banco ainda não está no ar: sem backup"
        return 0
    fi
    usuario="$(valor POSTGRES_USER)"
    banco="$(valor POSTGRES_DB)"
    mkdir -p "$pasta" && chmod 700 "$pasta"
    arquivo="$pasta/rampage_$(date +%F_%H%M%S).sql.gz"
    docker compose exec -T postgres pg_dump -U "${usuario:-rampage}" "${banco:-rampage}" | gzip >"$arquivo"
    echo "$arquivo"
    # guarda os 10 mais novos
    ls -1t "$pasta"/rampage_*.sql.gz | tail -n +11 | xargs -r rm --
}

configurar_nginx() {
    local site="$1" trecho=/etc/nginx/snippets
    trecho="${NGINX_TRECHOS:-$trecho}"
    if [ ! -f "$site" ] || [ ! -w "$site" ] || [ ! -w "$trecho" ]; then
        echo "AVISO: sem acesso a $site (rode como root ou ajuste NGINX_SITE); Nginx não alterado"
        return 0
    fi
    local antes
    antes="$(mktemp -d)"
    cp "$site" "$antes/site"
    [ -f "$trecho/rampage-relay.conf" ] && cp "$trecho/rampage-relay.conf" "$antes/relay"
    [ -f "$trecho/rampage-partida.conf" ] && cp "$trecho/rampage-partida.conf" "$antes/partida"
    cp deploy/nginx-relay.conf "$trecho/rampage-relay.conf"
    cp deploy/nginx-partida.conf "$trecho/rampage-partida.conf"
    if ! grep -q 'snippets/rampage-partida.conf' "$site"; then
        grep -q 'include snippets/rampage-relay.conf;' "$site" ||
            erro "não achei o include do relay em $site (docs/DEPLOY.md, passo 8)"
        sed -i --follow-symlinks '/include snippets\/rampage-relay.conf;/a\    include snippets/rampage-partida.conf;' "$site"
    fi
    if nginx -t; then
        systemctl reload nginx
    else
        cp "$antes/site" "$site"
        [ -f "$antes/relay" ] && cp "$antes/relay" "$trecho/rampage-relay.conf"
        if [ -f "$antes/partida" ]; then cp "$antes/partida" "$trecho/rampage-partida.conf"
        else rm -f "$trecho/rampage-partida.conf"; fi
        rm -rf "$antes"
        erro "nginx -t falhou; configuração anterior restaurada"
    fi
    rm -rf "$antes"
}

conferir() {
    local porta codigo i
    porta="$(valor HTTP_PORT)"
    porta="${porta:-8081}"
    for i in $(seq 1 30); do
        curl -fsS --max-time 5 "http://127.0.0.1:$porta/readyz" >/dev/null 2>&1 && break
        [ "$i" = 30 ] && erro "a API não respondeu; veja: docker compose logs --tail 50 api"
        sleep "${ESPERA:-2}"
    done
    echo "API pronta"
    codigo="$(curl -s -o /dev/null --max-time 10 -w '%{http_code}' "https://$1/match/9100" || true)"
    case "$codigo" in
        404 | 000 | '') erro "a rota /match não responde (HTTP $codigo)" ;;
        *) echo "rota do servidor de partida: HTTP $codigo (502 = nenhuma partida rodando)" ;;
    esac
}

main "$@"
exit
