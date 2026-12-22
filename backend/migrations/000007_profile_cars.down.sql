DROP INDEX IF EXISTS idx_currency_tx_ref;
ALTER TABLE match_participants
    DROP COLUMN IF EXISTS skin,
    DROP COLUMN IF EXISTS car_model;
