select *
from sessions;

# берем сессию 2

select session_id, player_user_id, result
from participants
where session_id=2;

# победителя в сессии с session_id=2 нет 

UPDATE sessions
SET ends_at = NULL
WHERE session_id=2;

SELECT session_id, ends_at
FROM sessions
WHERE session_id = 2;

START TRANSACTION;

UPDATE sessions
SET ends_at = CURRENT_TIMESTAMP
WHERE session_id = 2;


SELECT session_id, ends_at
FROM sessions
WHERE session_id = 2;

SELECT participant_id, player_user_id, local_balance, result
FROM participants
WHERE session_id = 2;

ROLLBACK;