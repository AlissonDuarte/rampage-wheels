-- Bônus de login (sequência) e progresso das missões diárias.
CREATE TABLE daily_logins (
    user_id         uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    last_claim_date date NOT NULL,
    last_day        int  NOT NULL CHECK (last_day BETWEEN 1 AND 7)
);

CREATE TABLE daily_missions (
    user_id    uuid   NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    day        date   NOT NULL,
    mission_id text   NOT NULL,
    progress   bigint NOT NULL DEFAULT 0 CHECK (progress >= 0),
    claimed_at timestamptz,
    PRIMARY KEY (user_id, day, mission_id)
);

INSERT INTO wallets (user_id, currency, balance)
SELECT id, 'gems', 0 FROM users
ON CONFLICT (user_id, currency) DO NOTHING;
