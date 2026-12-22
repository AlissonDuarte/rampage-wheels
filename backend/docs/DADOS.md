# Modelo de dados — Rampage Wheels Backend

Banco: PostgreSQL. Migrações em `migrations/` (golang-migrate). Seed: 4 carros
(Buggy, Tank, Phantom, Razor), uma temporada ativa e 30 níveis do passe.

```mermaid
erDiagram
    users ||--|| profiles : "1:1 perfil"
    users ||--o{ refresh_tokens : "sessões"
    users ||--|| player_stats : "1:1 stats"
    users ||--o{ player_cars : "garagem"
    cars ||--o{ player_cars : ""
    users ||--o{ wallets : "carteiras"
    users ||--o{ currency_transactions : "ledger"
    users ||--o{ friend_requests : "envia/recebe"
    users ||--o{ friends : "amizades"
    users ||--o{ party_members : ""
    parties ||--o{ party_members : ""
    users ||--o{ matchmaking_tickets : "fila"
    parties ||--o{ matchmaking_tickets : ""
    matches ||--o{ match_participants : ""
    users ||--o{ match_participants : ""
    seasons ||--o{ battle_pass_levels : "níveis"
    seasons ||--o{ player_battle_pass_progress : ""
    users ||--o{ player_battle_pass_progress : ""
    users ||--o{ reports : "denúncias"
    users ||--o{ bans : "bans"

    users {
        uuid id PK
        text provider "guest|apple"
        text external_id "device_id|subject"
        timestamptz banned_until
        text ban_reason
    }
    profiles {
        uuid user_id PK,FK
        text nickname UK
        int level
        bigint xp
        text avatar
        text country
    }
    refresh_tokens {
        uuid id PK
        uuid user_id FK
        text token_hash UK
        text device_id
        timestamptz expires_at
        timestamptz revoked_at
    }
    player_stats {
        uuid user_id PK,FK
        int matches
        int wins
        int kills
        int deaths
        bigint damage
        jsonb time_per_car
        jsonb time_per_role
    }
    cars {
        text id PK
        text name
        jsonb stats
    }
    player_cars {
        uuid user_id PK,FK
        text car_id PK,FK
        bool equipped
    }
    wallets {
        uuid user_id PK,FK
        text currency PK "coins|gems|trophies"
        bigint balance
    }
    currency_transactions {
        uuid id PK
        uuid user_id FK
        text currency
        bigint amount
        text reason
        bigint balance_after
    }
    friend_requests {
        uuid id PK
        uuid sender_id FK
        uuid receiver_id FK
        text status
    }
    friends {
        uuid user_id PK,FK
        uuid friend_id PK,FK
    }
    parties {
        uuid id PK
        text code UK
        uuid leader_id FK
        text status
        int max_size
    }
    party_members {
        uuid party_id PK,FK
        uuid user_id PK,FK
        text role
        bool ready
    }
    matchmaking_tickets {
        uuid id PK
        uuid user_id FK
        text mode "solo|duo"
        uuid party_id FK
        text preferred_role
        text status
        uuid match_id
    }
    matches {
        uuid id PK
        text mode
        text status
        int match_size
        text server_addr
        text server_token
    }
    match_participants {
        uuid id PK
        uuid match_id FK
        int car_index
        uuid user_id FK
        bool is_bot
        text role "driver|gunner"
        text result
        jsonb stats
    }
    seasons {
        uuid id PK
        text name
        timestamptz start_at
        timestamptz end_at
        bool active
    }
    battle_pass_levels {
        uuid season_id PK,FK
        int level PK
        int xp_required
        jsonb free_reward
        jsonb premium_reward
    }
    player_battle_pass_progress {
        uuid user_id PK,FK
        uuid season_id PK,FK
        int current_level
        int xp
        bool premium
        jsonb claimed
    }
    reports {
        uuid id PK
        uuid reporter_id FK
        uuid reported_id FK
        text reason
        text status
    }
    bans {
        uuid id PK
        uuid user_id FK
        text reason
        timestamptz banned_until
    }
```

## Notas de modelagem

- **Duo**: um "carro" = até 2 jogadores. `match_participants` registra cada
  assento (`role` = `driver`/`gunner`) por `car_index`; bots têm `user_id NULL`
  e `is_bot=true`. Em solo, só `driver`.
- **Party de 2** entra na fila como um único ticket (`party_id`) e nunca é
  separada; solitários de duo são pareados dois a dois.
- **Carteiras**: saldo em `wallets`, histórico imutável em
  `currency_transactions` (`balance_after` fecha o ledger).
- **Diárias**: `daily_logins` (um por jogador: data do último resgate e dia 1..7 da
  sequência) e `daily_missions` (progresso e resgate por jogador, dia e missão). A data é a
  de Brasília (UTC-3). Migração `000004`; o `down` apaga só essas duas tabelas e mantém
  carteiras e ledger.
- **Amizades**: `friend_requests` guarda o ciclo do pedido; `friends` é
  materializada nas duas direções ao aceitar (consulta simples de "meus amigos").
- **Passe (deserto)**: `battle_pass_levels` é o catálogo (30 níveis) por
  temporada; `player_battle_pass_progress` é o progresso por jogador.


`match_participants` armazena kills, deaths, distance_m, damage_dealt, damage_healed, orbs_collected, placement e points. `player_stats` acumula dist?ncia, dano curado e esferas, al?m das estat?sticas existentes. `currency_transactions.ref_type/ref_id` relaciona cada recompensa ? partida. O status da partida bloqueado em transa??o garante idempot?ncia.
