
START TRANSACTION;

SELECT 'before insert' AS stage, global_balance
FROM players
WHERE user_id = 15;

INSERT INTO financial_documents (player_user_id, doc_type, amount)
VALUES (15, 'deposit', 500.00);

SELECT 'after insert' AS stage, global_balance
FROM players
WHERE user_id = 15;

ROLLBACK;

