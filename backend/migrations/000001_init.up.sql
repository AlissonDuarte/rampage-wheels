-- 000001_init.up.sql
-- Esquema inicial do backend Rampage Wheels.

-- gen_random_uuid() é nativo no Postgres 13+; garante compatibilidade em versões antigas.
CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- ---------------------------------------------------------------------------
-- Conta (usuário). Para convidado, external_id = device_id; para Apple, = subject.
-- ---------------------------------------------------------------------------
CREATE TABLE users (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    provider      text NOT NULL,
    external_id   text NOT NULL,
    banned_until  timestamptz,
    ban_reason    text,
    created_at    timestamptz NOT NULL DEFAULT now(),
    last_login_at timestamptz NOT NULL DEFAULT now(),
    CONSTRAINT users_provider_external_uniq UNIQUE (provider, external_id)
);

-- ---------------------------------------------------------------------------
-- Perfil (apelido único, nível, xp, avatar/capacete, país).
-- ---------------------------------------------------------------------------
CREATE TABLE profiles (
    user_id    uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    nickname   text NOT NULL,
    level      int  NOT NULL DEFAULT 1,
    xp         bigint NOT NULL DEFAULT 0,
    avatar     text NOT NULL DEFAULT '',
    country    text NOT NULL DEFAULT '',
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE UNIQUE INDEX idx_profiles_nickname ON profiles (nickname);

-- ---------------------------------------------------------------------------
-- Sessões/dispositivos: refresh tokens (armazenados como hash).
-- ---------------------------------------------------------------------------
CREATE TABLE refresh_tokens (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash text NOT NULL UNIQUE,
    device_id  text NOT NULL,
    expires_at timestamptz NOT NULL,
    revoked_at timestamptz,
    created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_refresh_tokens_user ON refresh_tokens (user_id);

-- ---------------------------------------------------------------------------
-- Estatísticas do jogador.
-- ---------------------------------------------------------------------------
CREATE TABLE player_stats (
    user_id       uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    matches       int  NOT NULL DEFAULT 0,
    wins          int  NOT NULL DEFAULT 0,
    kills         int  NOT NULL DEFAULT 0,
    deaths        int  NOT NULL DEFAULT 0,
    damage        bigint NOT NULL DEFAULT 0,
    time_per_car  jsonb NOT NULL DEFAULT '{}'::jsonb,
    time_per_role jsonb NOT NULL DEFAULT '{}'::jsonb
);

-- ---------------------------------------------------------------------------
-- Catálogo de carros.
-- ---------------------------------------------------------------------------
CREATE TABLE cars (
    id          text PRIMARY KEY,
    name        text NOT NULL,
    description text NOT NULL DEFAULT '',
    stats       jsonb NOT NULL DEFAULT '{}'::jsonb,
    sort_order  int  NOT NULL DEFAULT 0
);

-- ---------------------------------------------------------------------------
-- Carros do jogador (desbloqueados/equipado).
-- ---------------------------------------------------------------------------
CREATE TABLE player_cars (
    user_id     uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    car_id      text NOT NULL REFERENCES cars(id) ON DELETE CASCADE,
    unlocked_at timestamptz NOT NULL DEFAULT now(),
    equipped    boolean NOT NULL DEFAULT false,
    PRIMARY KEY (user_id, car_id)
);

-- ---------------------------------------------------------------------------
-- Carteiras (moedas e troféus) + ledger de transações.
-- ---------------------------------------------------------------------------
CREATE TABLE wallets (
    user_id  uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    currency text NOT NULL DEFAULT 'coins',
    balance  bigint NOT NULL DEFAULT 0,
    PRIMARY KEY (user_id, currency)
);

CREATE TABLE currency_transactions (
    id            uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id       uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    currency      text NOT NULL,
    amount        bigint NOT NULL,
    reason        text NOT NULL,
    ref_type      text,
    ref_id        uuid,
    balance_after bigint NOT NULL,
    created_at    timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_currency_tx_user ON currency_transactions (user_id, created_at DESC);

-- ---------------------------------------------------------------------------
-- Amigos: pedidos + amizades (uma linha por direção).
-- ---------------------------------------------------------------------------
CREATE TABLE friend_requests (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    sender_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    receiver_id  uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status       text NOT NULL DEFAULT 'pending',
    created_at   timestamptz NOT NULL DEFAULT now(),
    responded_at timestamptz,
    CONSTRAINT friend_requests_pair_uniq UNIQUE (sender_id, receiver_id)
);
CREATE INDEX idx_friend_requests_receiver ON friend_requests (receiver_id, status);

CREATE TABLE friends (
    user_id    uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    friend_id  uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    created_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (user_id, friend_id)
);

-- ---------------------------------------------------------------------------
-- Parties (grupo de 2 para duo fechado) e membros.
-- ---------------------------------------------------------------------------
CREATE TABLE parties (
    id         uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    code       text NOT NULL UNIQUE,
    leader_id  uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    status     text NOT NULL DEFAULT 'open',
    max_size   int  NOT NULL DEFAULT 2,
    created_at timestamptz NOT NULL DEFAULT now(),
    closed_at  timestamptz
);
CREATE INDEX idx_parties_leader ON parties (leader_id);

CREATE TABLE party_members (
    party_id  uuid NOT NULL REFERENCES parties(id) ON DELETE CASCADE,
    user_id   uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    role      text NOT NULL DEFAULT 'member',
    ready     boolean NOT NULL DEFAULT false,
    joined_at timestamptz NOT NULL DEFAULT now(),
    PRIMARY KEY (party_id, user_id)
);
CREATE INDEX idx_party_members_user ON party_members (user_id);

-- ---------------------------------------------------------------------------
-- Tickets de matchmaking.
-- ---------------------------------------------------------------------------
CREATE TABLE matchmaking_tickets (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mode           text NOT NULL,
    party_id       uuid REFERENCES parties(id) ON DELETE SET NULL,
    preferred_role text,
    status         text NOT NULL DEFAULT 'queued',
    match_id       uuid,
    created_at     timestamptz NOT NULL DEFAULT now(),
    matched_at     timestamptz,
    expires_at     timestamptz
);
CREATE INDEX idx_tickets_queue ON matchmaking_tickets (mode, status, created_at);
CREATE INDEX idx_tickets_user ON matchmaking_tickets (user_id);

-- ---------------------------------------------------------------------------
-- Partidas e participantes (carro, papel, time/dupla, resultado, stats).
-- ---------------------------------------------------------------------------
CREATE TABLE matches (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    mode         text NOT NULL,
    status       text NOT NULL DEFAULT 'waiting',
    match_size   int  NOT NULL,
    server_addr  text,
    server_token text,
    created_at   timestamptz NOT NULL DEFAULT now(),
    started_at   timestamptz,
    finished_at  timestamptz
);
CREATE INDEX idx_matches_status ON matches (status, created_at);

CREATE TABLE match_participants (
    id        uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    match_id  uuid NOT NULL REFERENCES matches(id) ON DELETE CASCADE,
    car_index int  NOT NULL,
    user_id   uuid REFERENCES users(id) ON DELETE SET NULL,
    is_bot    boolean NOT NULL DEFAULT false,
    role      text NOT NULL,
    result    text,
    stats     jsonb NOT NULL DEFAULT '{}'::jsonb
);
CREATE INDEX idx_match_participants_match ON match_participants (match_id, car_index);
CREATE INDEX idx_match_participants_user ON match_participants (user_id);
-- Papéis dentro de um carro são garantidos pela lógica da aplicação (engine
-- na formação e troca de papel no lobby); a simulação em si é do servidor de
-- partida, fora desta entrega.

-- ---------------------------------------------------------------------------
-- Seasons e Battle Pass ("passe do deserto", 30 níveis).
-- ---------------------------------------------------------------------------
CREATE TABLE seasons (
    id       uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    name     text NOT NULL,
    start_at timestamptz NOT NULL,
    end_at   timestamptz NOT NULL,
    active   boolean NOT NULL DEFAULT false
);

CREATE TABLE battle_pass_levels (
    season_id      uuid NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
    level          int  NOT NULL,
    xp_required    int  NOT NULL DEFAULT 1000,
    free_reward    jsonb NOT NULL DEFAULT '{}'::jsonb,
    premium_reward jsonb NOT NULL DEFAULT '{}'::jsonb,
    PRIMARY KEY (season_id, level)
);

CREATE TABLE player_battle_pass_progress (
    user_id       uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    season_id     uuid NOT NULL REFERENCES seasons(id) ON DELETE CASCADE,
    current_level int  NOT NULL DEFAULT 1,
    xp            int  NOT NULL DEFAULT 0,
    premium       boolean NOT NULL DEFAULT false,
    claimed       jsonb NOT NULL DEFAULT '[]'::jsonb,
    PRIMARY KEY (user_id, season_id)
);

-- ---------------------------------------------------------------------------
-- Reports e bans básicos.
-- ---------------------------------------------------------------------------
CREATE TABLE reports (
    id          uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    reporter_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reported_id uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reason      text NOT NULL,
    details     text NOT NULL DEFAULT '',
    status      text NOT NULL DEFAULT 'open',
    created_at  timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX idx_reports_reported ON reports (reported_id, status);

CREATE TABLE bans (
    id           uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    user_id      uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    reason       text NOT NULL DEFAULT '',
    banned_until timestamptz NOT NULL,
    created_at   timestamptz NOT NULL DEFAULT now(),
    created_by   uuid REFERENCES users(id) ON DELETE SET NULL
);
CREATE INDEX idx_bans_user ON bans (user_id, banned_until);

-- ---------------------------------------------------------------------------
-- Seed: 4 carros + temporada ativa + 30 níveis do passe.
-- ---------------------------------------------------------------------------
INSERT INTO cars (id, name, description, stats, sort_order) VALUES
    ('buggy',   'Buggy',   'Leve e rápido, pouca blindagem.', '{"speed": 80, "armor": 30, "damage": 40}'::jsonb, 1),
    ('tank',    'Tank',    'Blindagem pesada, movimento lento.', '{"speed": 40, "armor": 90, "damage": 60}'::jsonb, 2),
    ('phantom', 'Phantom', 'Equilibrado e difícil de detectar.', '{"speed": 65, "armor": 55, "damage": 50}'::jsonb, 3),
    ('razor',   'Razor',   'Dano alto, blindagem média.', '{"speed": 55, "armor": 45, "damage": 85}'::jsonb, 4);

INSERT INTO seasons (id, name, start_at, end_at, active) VALUES
    ('00000000-0000-0000-0000-000000000001', 'Deserto - Temporada 1', now(), now() + interval '90 days', true);

INSERT INTO battle_pass_levels (season_id, level, xp_required, free_reward, premium_reward)
SELECT
    '00000000-0000-0000-0000-000000000001',
    gs,
    1000,
    jsonb_build_object('coins', 50 * gs),
    jsonb_build_object('trophies', 10 * gs)
FROM generate_series(1, 30) AS gs;
