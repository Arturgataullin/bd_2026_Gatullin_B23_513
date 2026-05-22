SET @tournament_id = 23;

UPDATE participants p
JOIN sessions s
	ON s.session_id = p.session_id
SET p.result = 'lose'
WHERE s.tournament_id = @tournament_id
	AND s.stage_no = 1;
    
    
SELECT 
	s.session_id,
    s.ends_at,
	pa.player_user_id,
    pa.result
FROM participants pa
JOIN sessions s
	ON s.session_id = pa.session_id
WHERE s.tournament_id = @tournament_id
	AND s.stage_no = 1;
    
    
UPDATE participants p
JOIN (
    SELECT MIN(p2.participant_id) AS winner_participant_id
    FROM participants p2
    JOIN sessions s2
      ON s2.session_id = p2.session_id
    WHERE s2.tournament_id = @tournament_id
      AND s2.stage_no = 1
    GROUP BY s2.session_id
) winners
  ON winners.winner_participant_id = p.participant_id
SET p.result = 'win';


UPDATE sessions
SET ends_at = NOW()
WHERE tournament_id = @tournament_id
  AND stage_no = 1;
  

CALL sp_create_next_tournament_stage(@tournament_id);


SELECT
    s.stage_no,
    s.session_id,
    s.starts_at,
    s.ends_at,
    p.player_user_id,
    p.result
FROM sessions s
JOIN participants p
  ON p.session_id = s.session_id
JOIN users u
  ON u.user_id = p.player_user_id
WHERE s.tournament_id = @tournament_id
ORDER BY s.stage_no, s.session_id, p.participant_id;
