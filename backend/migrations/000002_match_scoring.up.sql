ALTER TABLE match_participants
 ADD COLUMN kills bigint NOT NULL DEFAULT 0 CHECK (kills >= 0),
 ADD COLUMN deaths bigint NOT NULL DEFAULT 0 CHECK (deaths >= 0),
 ADD COLUMN distance_m bigint NOT NULL DEFAULT 0 CHECK (distance_m >= 0),
 ADD COLUMN damage_dealt bigint NOT NULL DEFAULT 0 CHECK (damage_dealt >= 0),
 ADD COLUMN damage_healed bigint NOT NULL DEFAULT 0 CHECK (damage_healed >= 0),
 ADD COLUMN orbs_collected bigint NOT NULL DEFAULT 0 CHECK (orbs_collected >= 0),
 ADD COLUMN placement integer CHECK (placement > 0),
 ADD COLUMN points bigint NOT NULL DEFAULT 0 CHECK (points >= 0);
ALTER TABLE player_stats
 ADD COLUMN distance_m bigint NOT NULL DEFAULT 0 CHECK (distance_m >= 0),
 ADD COLUMN damage_healed bigint NOT NULL DEFAULT 0 CHECK (damage_healed >= 0),
 ADD COLUMN orbs_collected bigint NOT NULL DEFAULT 0 CHECK (orbs_collected >= 0);
