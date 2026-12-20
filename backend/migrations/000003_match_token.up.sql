-- Token por participante humano: cada assento (carro/papel) recebe um token
-- aleatório usado pelo cliente para se autenticar no servidor de partida
-- headless. Bots não têm token.
ALTER TABLE match_participants ADD COLUMN token text;
