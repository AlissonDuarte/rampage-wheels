-- Salas personalizadas com código de convite. O dono escolhe só as opções da
-- sala (modo, arena, bots, dificuldade, mínimo de carros); regras de fim,
-- pontuação e recompensas continuam fixas no servidor.
CREATE TABLE rooms (
    id             uuid PRIMARY KEY DEFAULT gen_random_uuid(),
    code           text NOT NULL UNIQUE,
    host_id        uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    mode           text NOT NULL CHECK (mode IN ('solo','duo')),
    arena          text NOT NULL,
    fill_bots      boolean NOT NULL,
    bot_difficulty text NOT NULL CHECK (bot_difficulty IN ('easy','normal','hard')),
    min_cars       int NOT NULL CHECK (min_cars >= 1),
    state          text NOT NULL DEFAULT 'lobby' CHECK (state IN ('lobby','starting','started')),
    match_id       uuid REFERENCES matches(id) ON DELETE SET NULL,
    created_at     timestamptz NOT NULL DEFAULT now(),
    updated_at     timestamptz NOT NULL DEFAULT now(),
    expires_at     timestamptz NOT NULL
);
CREATE INDEX idx_rooms_state_expires ON rooms (state, expires_at);

CREATE TABLE room_players (
    room_id   uuid NOT NULL REFERENCES rooms(id) ON DELETE CASCADE,
    user_id   uuid NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    joined_at timestamptz NOT NULL DEFAULT clock_timestamp(),
    PRIMARY KEY (room_id, user_id)
);
CREATE INDEX idx_room_players_user ON room_players (user_id);

-- Arena e dificuldade dos bots da partida (nulos nas partidas da fila).
-- "custom" marca a partida de sala: nunca vale troféus.
ALTER TABLE matches ADD COLUMN arena text, ADD COLUMN bot_difficulty text,
    ADD COLUMN custom boolean NOT NULL DEFAULT false;
