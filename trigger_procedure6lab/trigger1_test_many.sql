
    

START TRANSACTION;

SELECT 'before insert' AS stage, global_balance
FROM players
WHERE user_id = 17;

INSERT INTO financial_documents (player_user_id, doc_type, amount)
VALUES
    (17, 'deposit', 100.00),
    (17, 'withdraw', 20000.00),
    (17, 'deposit', 40000.00);
    
INSERT INTO financial_documents (player_user_id, doc_type, amount)
VALUES
    (17, 'deposit', 100.00),
    (17, 'withdraw', 200.00),
    (17, 'deposit', 400.00);

SELECT 'after insert' AS stage, global_balance
FROM players
WHERE user_id = 17;

ROLLBACK;