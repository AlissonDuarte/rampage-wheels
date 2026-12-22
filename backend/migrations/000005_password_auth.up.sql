-- Login por usuário e senha (provisório, até Google/Apple).
CREATE TABLE password_credentials (
    user_id       uuid PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    password_hash text NOT NULL
);
