CREATE OR REPLACE PROCEDURE box_office.check_ticket_sale(
    p_viewer_id INTEGER,
    p_session_id INTEGER,
    p_seat_id INTEGER
)
LANGUAGE plpgsql
AS $$
 
DECLARE
    v_birth_date DATE;
    v_age_rating VARCHAR(5);
    v_age INTEGER;
    v_session_hall_id INTEGER;
    v_seat_hall_id INTEGER;
BEGIN
    SELECT birth_date
    INTO v_birth_date
    FROM box_office.viewers
    WHERE viewer_id = p_viewer_id;
    
    IF NOT FOUND THEN
    RAISE NOTICE 'Зритель не найден';
    RETURN;
    END IF;

    v_age := EXTRACT(YEAR FROM AGE(CURRENT_DATE, v_birth_date));
    
    SELECT m.age_rating
    INTO v_age_rating
    FROM box_office.sessions s
    JOIN cinema.movies m ON m.movie_id = s.movie_id
    WHERE s.session_id = p_session_id;

    SELECT s.hall_id, st.hall_id
    INTO v_session_hall_id, v_seat_hall_id
    FROM box_office.sessions s
    JOIN cinema.seats st ON st.seat_id = p_seat_id
    WHERE s.session_id = p_session_id;

	IF EXISTS (
	    SELECT 1
	    FROM box_office.tickets
	    WHERE viewer_id = p_viewer_id
	      AND session_id = p_session_id
	      AND status = 'забронирован'
	) THEN
	    RAISE NOTICE 'У зрителя уже есть активная бронь на этот сеанс';
	    RETURN;
	END IF;

    
    IF v_age < regexp_replace(v_age_rating, '\D', '', 'g')::INTEGER THEN
    RAISE NOTICE 'Продажа запрещена: возрастное ограничение';
    RETURN;
    ELSE
    RAISE NOTICE 'Возраст подходит';
    END IF;


    IF v_session_hall_id <> v_seat_hall_id THEN
    RAISE NOTICE 'Место не принадлежит залу данного сеанса';
    RETURN;
    END IF;

    IF EXISTS (
    SELECT 1
    FROM box_office.tickets
    WHERE session_id = p_session_id
      AND seat_id = p_seat_id
    ) THEN
        RAISE NOTICE 'Место уже занято или забронировано';
        RETURN;
    END IF;

    RAISE NOTICE 'Можно продать билет';

    END;
$$;