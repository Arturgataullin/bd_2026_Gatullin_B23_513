START TRANSACTION;

SELECT 'before insert' AS stage, global_balance
FROM players
WHERE user_id = 16;

INSERT INTO financial_documents (player_user_id, doc_type, amount)
VALUES (16, 'withdraw', 10000.00);

SELECT 'after insert' AS stage, global_balance
FROM players
WHERE user_id = 16;

ROLLBACK;