CALL sp_create_tournament_for_players(
    1,
    JSON_ARRAY(15, 16, 17, 18, 19, 20, 21, 22),
    2,
    9
);

SELECT 
	pa.session_id,
    pa.player_user_id,
    s.stage_no
FROM participants pa
JOIN players pl ON 
	pl.user_id = pa.player_user_id
JOIN sessions s ON
	pa.session_id = s.session_id
WHERE tournament_id = 23;