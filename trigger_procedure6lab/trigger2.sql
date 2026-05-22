# При завершении игровой сессии добавить операцию на вывод денег с локального баланса 
# на глобальный баланс игрока победителя и произвести коррекцию локального и глобального балансов. 
# Осуществлять это для всех игровых сессий, кроме промежуточных этапов турнира. 

DELIMITER $$

CREATE TRIGGER trg_session_finish_transfer_winner_balance
AFTER UPDATE ON sessions
FOR EACH ROW
BEGIN
    DECLARE winner_participant_id BIGINT;
    DECLARE winner_user_id BIGINT;
    DECLARE winner_local_balance DECIMAL(14,2);
    DECLARE child_count INT DEFAULT 0;

    # условие завершения сессии
    IF OLD.ends_at IS NULL AND NEW.ends_at IS NOT NULL THEN

        # является ли турнирная сессия промежуточным этапом
        IF NEW.tournament_id IS NOT NULL THEN
            SELECT COUNT(*)
            INTO child_count
            FROM sessions s
            WHERE s.parent_session_id = NEW.session_id;
        END IF;

        # делаем выплату для обычной сессии или для турнирной финальной сессии (если нет дочерних сессий)
        IF NEW.tournament_id IS NULL OR child_count = 0 THEN

            SELECT
                p.participant_id,
                p.player_user_id,
                p.local_balance
            INTO
                winner_participant_id,
                winner_user_id,
                winner_local_balance
            FROM participants p
            WHERE p.session_id = NEW.session_id
              AND p.result = 'win'
            LIMIT 1;

            IF winner_participant_id IS NULL THEN
                SIGNAL SQLSTATE '45000'
                SET MESSAGE_TEXT = 'невозможно завершить сессию: победитель не найден';
            END IF;

            IF winner_local_balance > 0 THEN
                INSERT INTO balance_movements (
                    participant_id,
                    movement_type,
                    amount,
                    created_at
                )
                VALUES (
                    winner_participant_id,
                    'local_to_global',
                    winner_local_balance,
                    CURRENT_TIMESTAMP
                );

                UPDATE players
                SET global_balance = global_balance + winner_local_balance
                WHERE user_id = winner_user_id;

                UPDATE participants
                SET local_balance = 0
                WHERE participant_id = winner_participant_id;
            END IF;

        END IF;
    END IF;
END$$

DELIMITER ;