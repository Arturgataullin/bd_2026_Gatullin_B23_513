select *
from sessions;

# берем сессию 1

select session_id, player_user_id, result
from participants
where result='win';

# победитель сессии с session_id=1 это player_user_id=25

UPDATE sessions
SET ends_at = NULL
WHERE session_id=1;

UPDATE participants
set local_balance = 10000.00
where session_id = 1 and player_user_id = 25;

SELECT session_id, ends_at
FROM sessions
WHERE session_id = 1;


# начало теста

START TRANSACTION;

SELECT participant_id, player_user_id, local_balance, result
FROM participants
WHERE session_id = 1;

SELECT user_id, global_balance
FROM players
WHERE user_id = 25;

SELECT *
FROM balance_movements
WHERE participant_id = 3
ORDER BY movement_id DESC;

# завершаем сессию
UPDATE sessions
SET ends_at = CURRENT_TIMESTAMP
WHERE session_id = 1;

# после срабатывания триггера
SELECT session_id, ends_at
FROM sessions
WHERE session_id = 1;

SELECT participant_id, player_user_id, local_balance, result
FROM participants
WHERE session_id = 1;

SELECT user_id, global_balance
FROM players
WHERE user_id = 25;

SELECT *
FROM balance_movements
WHERE participant_id = 3
ORDER BY movement_id DESC;

ROLLBACK;