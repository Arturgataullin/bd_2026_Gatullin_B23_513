# При добавлении финансовых документов на ввод и вывод денег с общего баланса осуществлять коррекцию глобального баланса игрока.

DELIMITER $$

CREATE TRIGGER trg_financial_documents_apply_to_global_balance
BEFORE INSERT ON financial_documents
FOR EACH ROW
BEGIN
    DECLARE current_balance DECIMAL(14,2);

    SELECT global_balance
    INTO current_balance
    FROM players
    WHERE user_id = NEW.player_user_id;

    IF current_balance IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'игрок для финансового документа не найден';
    END IF;

    IF NEW.doc_type = 'withdraw' AND current_balance < NEW.amount THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'недостаточно средств на глобальном балансе';
    END IF;

    UPDATE players
    SET global_balance = global_balance +
        CASE
            WHEN NEW.doc_type = 'deposit' THEN NEW.amount
            WHEN NEW.doc_type = 'withdraw' THEN -NEW.amount
            ELSE 0
        END
    WHERE user_id = NEW.player_user_id;
END$$

DELIMITER ;