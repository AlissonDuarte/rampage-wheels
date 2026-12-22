-- Perfil: carro (modelo e skin) usado por participante, gravado pelo servidor de
-- partida no encerramento. Partidas antigas ficam com NULL e não entram na maestria.
ALTER TABLE match_participants
    ADD COLUMN car_model integer CHECK (car_model >= 0 AND car_model < 64),
    ADD COLUMN skin text CHECK (skin IS NULL OR (length(skin) BETWEEN 1 AND 40));

-- Histórico: achar o ganho/perda de troféus de uma partida.
CREATE INDEX IF NOT EXISTS idx_currency_tx_ref ON currency_transactions (ref_id) WHERE ref_id IS NOT NULL;
