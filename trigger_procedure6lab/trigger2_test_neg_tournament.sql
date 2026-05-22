select *
from sessions;

# берем сессию 4, она родительская для сессии 7

select session_id, player_user_id, result
from participants
where session_id=4;

# сессия 4 - не финальный рауд турнира, поэтому перевода с локального на глобальный баланс не будет

UPDATE sessions
SET ends_at = NULL
WHERE session_id=4;

SELECT session_id, ends_at
FROM sessions
WHERE session_id = 4;

START TRANSACTION;

UPDATE sessions
SET ends_at = CURRENT_TIMESTAMP
WHERE session_id = 4;

SELECT session_id, ends_at
FROM sessions
WHERE session_id = 4;

SELECT participant_id, player_user_id, local_balance, result
FROM participants
WHERE session_id = 4;

SELECT *
FROM balance_movements
WHERE participant_id = 20
ORDER BY movement_id DESC;

ROLLBACK;



# проверяем сессию 7, она финальная в турнире

select session_id, player_user_id, result
from participants
where session_id=7;

UPDATE sessions
SET ends_at = NULL
WHERE session_id=7;

START TRANSACTION;

UPDATE sessions
SET ends_at = CURRENT_TIMESTAMP
WHERE session_id = 7;

SELECT session_id, ends_at
FROM sessions
WHERE session_id = 7;

SELECT participant_id, player_user_id, local_balance, result
FROM participants
WHERE session_id = 7;

SELECT *
FROM balance_movements
WHERE participant_id = 39
ORDER BY movement_id DESC;

SELECT user_id, global_balance
FROM players
WHERE user_id = 70;

ROLLBACK;