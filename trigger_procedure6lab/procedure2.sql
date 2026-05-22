DELIMITER $$

DROP PROCEDURE IF EXISTS sp_create_next_tournament_stage $$

CREATE PROCEDURE sp_create_next_tournament_stage(
    IN p_tournament_id BIGINT
)
proc: BEGIN
    DECLARE v_game_type_id BIGINT;
    DECLARE v_current_stage_no INT;
    DECLARE v_next_stage_no INT;

    DECLARE v_winner_count INT;
    DECLARE v_players_per_session INT;
    DECLARE v_next_players_per_session INT;
    DECLARE v_next_session_count INT;

    DECLARE v_moderator_user_id BIGINT;
    DECLARE v_i INT DEFAULT 1;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION        # этот блок выполнится, если внутри процедуры будет ошибка
    BEGIN
        ROLLBACK;
        DROP TEMPORARY TABLE IF EXISTS tmp_current_sessions;
        DROP TEMPORARY TABLE IF EXISTS tmp_winners;
        DROP TEMPORARY TABLE IF EXISTS tmp_sessions;
        RESIGNAL;
    END;

    START TRANSACTION;

    DROP TEMPORARY TABLE IF EXISTS tmp_current_sessions;
    DROP TEMPORARY TABLE IF EXISTS tmp_winners;
    DROP TEMPORARY TABLE IF EXISTS tmp_sessions;

# проверка существования турнира
    IF p_tournament_id IS NULL OR NOT EXISTS (
        SELECT 1
        FROM tournaments t
        WHERE t.tournament_id = p_tournament_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'турнир не найден';
    END IF;

# получение игры турнира
    SELECT t.game_type_id
    INTO v_game_type_id
    FROM tournaments t
    WHERE t.tournament_id = p_tournament_id;

# определение текущего этапа турнира
    SELECT MAX(s.stage_no)
    INTO v_current_stage_no
    FROM sessions s
    WHERE s.tournament_id = p_tournament_id;

    IF v_current_stage_no IS NULL THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'у турнира нет сессий';
    END IF;

    SET v_next_stage_no = v_current_stage_no + 1;

# создание временной таблицы текущих сессий этапа
    CREATE TEMPORARY TABLE tmp_current_sessions (
        session_id BIGINT NOT NULL PRIMARY KEY
    );

# заполнение временной таблицы текущими сессиями этапа
    INSERT INTO tmp_current_sessions(session_id)
    SELECT s.session_id
    FROM sessions s
    WHERE s.tournament_id = p_tournament_id
      AND s.stage_no = v_current_stage_no;

# проверка, что все сессии предыдущего этапа завершены
    IF EXISTS (
        SELECT 1
        FROM tmp_current_sessions tcs
        JOIN sessions s
          ON s.session_id = tcs.session_id
        WHERE s.ends_at IS NULL
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'не все сессии предыдущего этапа завершены';
    END IF;

# проверка, что результаты всех участников определены
    IF EXISTS (
        SELECT 1
        FROM tmp_current_sessions tcs
        JOIN participants p
          ON p.session_id = tcs.session_id
        WHERE p.result = 'undefined'
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'не у всех участников предыдущего этапа определён результат';
    END IF;

# проверка, что в каждой сессии ровно один победитель
    IF EXISTS (
        SELECT 1
        FROM tmp_current_sessions tcs
        LEFT JOIN participants p
          ON p.session_id = tcs.session_id
         AND p.result = 'win'
        GROUP BY tcs.session_id
        HAVING COUNT(p.participant_id) <> 1
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'в одной или нескольких сессиях победитель не определён корректно';
    END IF;

# определение количества игроков в сессии текущего этапа
    SELECT COUNT(p.participant_id)
    INTO v_players_per_session
    FROM tmp_current_sessions tcs
    JOIN participants p
      ON p.session_id = tcs.session_id
    GROUP BY tcs.session_id
    LIMIT 1;

# получение модератора для новых сессий
    SELECT s.moderator_user_id
    INTO v_moderator_user_id
    FROM tmp_current_sessions tcs
    JOIN sessions s
      ON s.session_id = tcs.session_id
    LIMIT 1;

# создание временной таблицы победителей
    CREATE TEMPORARY TABLE tmp_winners (
        rn INT NOT NULL PRIMARY KEY,             # номер победителя
        player_user_id BIGINT NOT NULL
    );

# заполнение временной таблицы победителями предыдущего этапа
    INSERT INTO tmp_winners(rn, player_user_id)
    SELECT
        ROW_NUMBER() OVER (ORDER BY tcs.session_id) AS rn,
        p.player_user_id
    FROM tmp_current_sessions tcs
    JOIN participants p
      ON p.session_id = tcs.session_id
     AND p.result = 'win';

    SELECT COUNT(*)
    INTO v_winner_count
    FROM tmp_winners;

# если остался один победитель, следующий этап создавать не нужно
    IF v_winner_count = 1 THEN
        COMMIT;

        SELECT
            p_tournament_id AS tournament_id,
            v_current_stage_no AS finished_stage_no,
            0 AS created_sessions,
            player_user_id AS winner_user_id,
            'турнир завершён, следующий этап не требуется' AS message
        FROM tmp_winners;

        DROP TEMPORARY TABLE IF EXISTS tmp_current_sessions;
        DROP TEMPORARY TABLE IF EXISTS tmp_winners;
        DROP TEMPORARY TABLE IF EXISTS tmp_sessions;

        LEAVE proc;
    END IF;

# расчёт размера сессии следующего этапа
    IF v_winner_count <= v_players_per_session THEN
        SET v_next_players_per_session = v_winner_count;
    ELSEIF MOD(v_winner_count, v_players_per_session) = 0 THEN
        SET v_next_players_per_session = v_players_per_session;
    ELSE
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'количество победителей нельзя равномерно распределить по сессиям следующего этапа';
    END IF;

# расчёт количества сессий следующего этапа
    SET v_next_session_count = v_winner_count DIV v_next_players_per_session;

# cоздание временной таблицы сессий
    CREATE TEMPORARY TABLE tmp_sessions (
        session_no INT NOT NULL PRIMARY KEY,     # номер сессии внутри нового этапа
        session_id BIGINT NOT NULL
    );

# создание сессий следующего этапа
    WHILE v_i <= v_next_session_count DO
        INSERT INTO sessions(
            game_type_id,
            moderator_user_id,
            tournament_id,
            stage_no,
            parent_session_id,
            description,
            starts_at,
            ends_at,
            prize_fund
        )
        VALUES (
            v_game_type_id,
            v_moderator_user_id,
            p_tournament_id,
            v_next_stage_no,
            NULL,
            'cледующий этап турнира',
            NOW(),
            NULL,
            0.00
        );

        INSERT INTO tmp_sessions(session_no, session_id)
        VALUES (v_i, LAST_INSERT_ID());

        SET v_i = v_i + 1;
    END WHILE;

# добавление победителей в новые сессии
    INSERT INTO participants(session_id, player_user_id, result, entry_fee, local_balance)
    SELECT
        ts.session_id,
        tw.player_user_id,
        'undefined',
        0.00,
        0.00
    FROM tmp_winners tw
    JOIN tmp_sessions ts
      ON ts.session_no = FLOOR((tw.rn - 1) / v_next_players_per_session) + 1;

    COMMIT;

    SELECT
        p_tournament_id AS tournament_id,
        v_current_stage_no AS previous_stage_no,
        v_next_stage_no AS created_stage_no,
        v_winner_count AS winners_count,
        v_next_session_count AS created_sessions,
        'cледующий этап турнира создан' AS message;

    DROP TEMPORARY TABLE IF EXISTS tmp_current_sessions;
    DROP TEMPORARY TABLE IF EXISTS tmp_winners;
    DROP TEMPORARY TABLE IF EXISTS tmp_sessions;
END $$

DELIMITER ;