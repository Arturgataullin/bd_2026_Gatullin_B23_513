DELIMITER $$

DROP PROCEDURE IF EXISTS sp_create_tournament_for_players $$

CREATE PROCEDURE sp_create_tournament_for_players(
    IN p_game_type_id BIGINT,
    IN p_player_ids JSON,
    IN p_players_per_session INT,
    IN p_moderator_user_id BIGINT
)
BEGIN
    DECLARE v_tournament_id BIGINT;
    DECLARE v_player_count INT;
    DECLARE v_session_count INT;
    DECLARE v_i INT DEFAULT 1;

    DECLARE v_duplicate_count INT DEFAULT 0;
    DECLARE v_missing_count INT DEFAULT 0;
    DECLARE v_max_players INT;
    DECLARE v_can_have_tournament BOOLEAN;

    DECLARE EXIT HANDLER FOR SQLEXCEPTION        # этот блок выполнится, если внутри процедуры будет ошибка
    BEGIN
        ROLLBACK;
        DROP TEMPORARY TABLE IF EXISTS tmp_input_players;
        DROP TEMPORARY TABLE IF EXISTS tmp_players;
        DROP TEMPORARY TABLE IF EXISTS tmp_sessions;
        RESIGNAL;
    END;

    START TRANSACTION;

    DROP TEMPORARY TABLE IF EXISTS tmp_input_players;
    DROP TEMPORARY TABLE IF EXISTS tmp_players;
    DROP TEMPORARY TABLE IF EXISTS tmp_sessions;

    IF p_players_per_session IS NULL OR p_players_per_session < 2 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'количество игроков в сессии должно быть не меньше 2';
    END IF;

    IF p_player_ids IS NULL OR JSON_TYPE(p_player_ids) <> 'ARRAY' OR JSON_LENGTH(p_player_ids) = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'нужен непустой JSON-массив игроков';
    END IF;

# проверка существования игры
    IF NOT EXISTS (
        SELECT 1
        FROM game_types gt
        WHERE gt.game_type_id = p_game_type_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'игра не найдена';
    END IF;

    SELECT
        gt.max_players,
        gt.can_have_tournament
    INTO
        v_max_players,
        v_can_have_tournament
    FROM game_types gt
    WHERE gt.game_type_id = p_game_type_id;
    
# проверка, что игра поддерживает турниры
    IF v_can_have_tournament = FALSE THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'для этой игры нельзя создавать турниры';
    END IF;

# проверка, что размер сессии не превышает максимум для игры
    IF p_players_per_session > v_max_players THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'размер сессии превышает максимум игроков для этой игры';
    END IF;

# проверка существования модератора
    IF p_moderator_user_id IS NULL OR NOT EXISTS (
        SELECT 1
        FROM moderators m
        WHERE m.user_id = p_moderator_user_id
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'модератор не найден';
    END IF;

# создание временной таблицы игроков из входного JSON
    CREATE TEMPORARY TABLE tmp_input_players (
        pos INT NOT NULL PRIMARY KEY,            # номер элемента в JSON-массиве
        player_user_id BIGINT NULL
    );

# заполнение временной таблицы игроками из JSON
    INSERT INTO tmp_input_players(pos, player_user_id)
    SELECT
        jt.pos,
        jt.player_user_id
    FROM JSON_TABLE(        # превращает массив в таблицу
        p_player_ids,
        '$[*]' COLUMNS (
            pos FOR ORDINALITY,
            player_user_id BIGINT PATH '$' NULL ON EMPTY NULL ON ERROR
        )
    ) jt;

# проверка, что JSON-массив содержит только корректные id игроков
    IF EXISTS (
        SELECT 1
        FROM tmp_input_players tip
        WHERE tip.player_user_id IS NULL
           OR tip.player_user_id <= 0
    ) THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'JSON массив должен содержать только корректные id игроков';
    END IF;

# проверка, что один и тот же игрок не передан несколько раз
    SELECT COUNT(*) - COUNT(DISTINCT player_user_id)
    INTO v_duplicate_count
    FROM tmp_input_players;

    IF v_duplicate_count > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'список игроков содержит дубли';
    END IF;

# проверка, что все переданные игроки существуют
    SELECT COUNT(*)
    INTO v_missing_count
    FROM tmp_input_players tip
    LEFT JOIN players p
      ON p.user_id = tip.player_user_id
    WHERE p.user_id IS NULL;

    IF v_missing_count > 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'один или несколько игроков не найдены';
    END IF;

# создание временной таблицы игроков
    CREATE TEMPORARY TABLE tmp_players (
        rn INT NOT NULL PRIMARY KEY,             # номер игрока после случайного перемешивания
        player_user_id BIGINT NOT NULL UNIQUE
    );

# заполнение временной таблицы существующими игроками в случайном порядке
    INSERT INTO tmp_players(rn, player_user_id)
    SELECT
        ROW_NUMBER() OVER (ORDER BY RAND()) AS rn,
        tip.player_user_id
    FROM tmp_input_players tip;

    SELECT COUNT(*) INTO v_player_count
    FROM tmp_players;

# проверка, что хотя бы один игрок найден
    IF v_player_count = 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'не найдено ни одного корректного игрока';
    END IF;

# проверка, что размер сессии не больше количества игроков
    IF p_players_per_session > v_player_count THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'размер сессии не может быть больше количества игроков';
    END IF;

# проверка делимости игроков на размер сессии
    IF MOD(v_player_count, p_players_per_session) <> 0 THEN
        SIGNAL SQLSTATE '45000'
        SET MESSAGE_TEXT = 'количество игроков должно делиться на размер сессии';
    END IF;

# расчёт количества сессий
    SET v_session_count = v_player_count DIV p_players_per_session;

# создание турнира
    INSERT INTO tournaments(game_type_id, entry_fee, starts_at, prize_fund)
    VALUES (p_game_type_id, 0.00, NOW(), 0.00);

    SET v_tournament_id = LAST_INSERT_ID();

# cоздание временной таблицы сессий
    CREATE TEMPORARY TABLE tmp_sessions (
        session_no INT NOT NULL PRIMARY KEY,     # номер сессии внутри турнира
        session_id BIGINT NOT NULL
    );

# создание сессий 
    WHILE v_i <= v_session_count DO
        INSERT INTO sessions(
            game_type_id,
            moderator_user_id,
            tournament_id,
            parent_session_id,
            description,
            starts_at,
            ends_at,
            prize_fund
        )
        VALUES (
            p_game_type_id,
            p_moderator_user_id,
            v_tournament_id,
            NULL,
            'первый этап турнира',
            NOW(),
            NULL,
            0.00
        );

        INSERT INTO tmp_sessions(session_no, session_id)
        VALUES (v_i, LAST_INSERT_ID());

        SET v_i = v_i + 1;
    END WHILE;

# добавление игроков
    INSERT INTO participants(session_id, player_user_id, result, entry_fee, local_balance)
    SELECT
        ts.session_id,
        tp.player_user_id,
        'undefined',
        0.00,
        0.00
    FROM tmp_players tp
    JOIN tmp_sessions ts
      ON ts.session_no = FLOOR((tp.rn - 1) / p_players_per_session) + 1;

    COMMIT;

    SELECT
        v_tournament_id AS tournament_id,
        v_session_count AS created_sessions,
        'турнир создан' AS message;

    DROP TEMPORARY TABLE IF EXISTS tmp_input_players;
    DROP TEMPORARY TABLE IF EXISTS tmp_players;
    DROP TEMPORARY TABLE IF EXISTS tmp_sessions;
END $$

DELIMITER ;