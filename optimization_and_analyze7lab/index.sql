CREATE INDEX idx_rounds_starts_session_round
ON rounds (starts_at, session_id, round_number, round_id);

CREATE INDEX idx_participants_session_cover
ON participants (session_id, joined_round_id, left_round_id, player_user_id);

CREATE INDEX idx_sessions_ends_game_session
ON sessions (ends_at, game_type_id, session_id);

CREATE INDEX idx_rounds_session_cover
ON rounds (session_id, round_number, starts_at, ends_at);


DROP INDEX idx_rounds_starts_session_round ON rounds;

DROP INDEX idx_participants_session_cover ON participants;

DROP INDEX idx_sessions_ends_game_session ON sessions;

DROP INDEX idx_rounds_session_cover ON rounds;