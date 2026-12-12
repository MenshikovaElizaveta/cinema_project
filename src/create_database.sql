CREATE SCHEMA IF NOT EXISTS cinema;
CREATE SCHEMA IF NOT EXISTS box_office;
CREATE SCHEMA IF NOT EXISTS feedback;
CREATE SCHEMA IF NOT EXISTS cafe;

CREATE TABLE IF NOT EXISTS cinema.genres (
    genre_id SERIAL PRIMARY KEY,
    name     VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS cinema.halls (
    hall_id      SERIAL PRIMARY KEY,
    hall_number  INTEGER NOT NULL UNIQUE,
    capacity     INTEGER NOT NULL CHECK (capacity > 0),
    screen_type  VARCHAR(10) NOT NULL CHECK (screen_type IN ('обычный', 'IMAX', '4DX')),
    sound_system VARCHAR(20) NOT NULL CHECK (sound_system IN ('Dolby Atmos', 'DTS:X', 'Dolby Digital'))
);

CREATE TABLE IF NOT EXISTS cinema.movies (
    movie_id         SERIAL PRIMARY KEY,
    title            VARCHAR(200) NOT NULL,
    duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
    age_rating       VARCHAR(5) NOT NULL CHECK (age_rating IN ('0+', '6+', '12+', '16+', '18+')),
    premiere_date    DATE NOT NULL
);

CREATE TABLE IF NOT EXISTS cinema.movie_genres (
    movie_id INTEGER NOT NULL REFERENCES cinema.movies(movie_id) ON DELETE CASCADE,
    genre_id INTEGER NOT NULL REFERENCES cinema.genres(genre_id) ON DELETE CASCADE,
    PRIMARY KEY (movie_id, genre_id)
);

CREATE TABLE IF NOT EXISTS cinema.seats (
    seat_id     SERIAL PRIMARY KEY,
    hall_id     INTEGER NOT NULL REFERENCES cinema.halls(hall_id) ON DELETE RESTRICT,
    row_number  INTEGER NOT NULL CHECK (row_number > 0),
    seat_number INTEGER NOT NULL CHECK (seat_number > 0),
    UNIQUE (hall_id, row_number, seat_number)
);

CREATE TABLE IF NOT EXISTS box_office.viewers (
    viewer_id      SERIAL PRIMARY KEY,
    name           VARCHAR(100) NOT NULL,
    email          VARCHAR(100) UNIQUE,
    birth_date     DATE NOT NULL
                   CHECK (birth_date BETWEEN DATE '1900-01-01' AND CURRENT_DATE),
    loyalty_points INTEGER DEFAULT 0 CHECK (loyalty_points >= 0)
);

CREATE TABLE IF NOT EXISTS box_office.sessions (
    session_id SERIAL PRIMARY KEY,
    movie_id   INTEGER NOT NULL REFERENCES cinema.movies(movie_id) ON DELETE RESTRICT,
    hall_id    INTEGER NOT NULL REFERENCES cinema.halls(hall_id) ON DELETE RESTRICT,
    start_date DATE NOT NULL,
    start_time TIME NOT NULL CHECK (start_time >= TIME '06:00'),
    base_price DECIMAL(10,2) NOT NULL CHECK (base_price > 0),
    period     VARCHAR(6) GENERATED ALWAYS AS (
        CASE WHEN start_time < TIME '12:00' THEN 'утро'
             WHEN start_time < TIME '18:00' THEN 'день'
             WHEN start_time < TIME '21:00' THEN 'вечер'
             ELSE 'ночные' END
    ) STORED,
    UNIQUE (hall_id, start_date, start_time)
);

CREATE TABLE IF NOT EXISTS box_office.ticket_purchases (
    purchase_id    SERIAL PRIMARY KEY,
    viewer_id      INTEGER REFERENCES box_office.viewers(viewer_id) ON DELETE RESTRICT,
    payment_method VARCHAR(10) NOT NULL CHECK (payment_method IN ('онлайн', 'касса')),
    points_spent   INTEGER NOT NULL DEFAULT 0 CHECK (points_spent >= 0),
    total_amount   DECIMAL(10,2) NOT NULL CHECK (total_amount >= 0),
    purchase_date  TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS box_office.tickets (
    ticket_id   SERIAL PRIMARY KEY,
    purchase_id INTEGER REFERENCES box_office.ticket_purchases(purchase_id) ON DELETE RESTRICT,
    viewer_id   INTEGER REFERENCES box_office.viewers(viewer_id) ON DELETE RESTRICT,
    session_id  INTEGER NOT NULL REFERENCES box_office.sessions(session_id) ON DELETE RESTRICT,
    seat_id     INTEGER NOT NULL REFERENCES cinema.seats(seat_id) ON DELETE RESTRICT,
    ticket_type VARCHAR(20) NOT NULL CHECK (ticket_type IN ('взрослый', 'детский', 'льготный')),
    status      VARCHAR(20) NOT NULL CHECK (status IN ('забронирован', 'оплачен', 'использован')),
    final_price DECIMAL(10,2) NOT NULL,
    CHECK ((purchase_id IS NULL) = (status = 'забронирован')),
    UNIQUE (session_id, seat_id)
);

CREATE TABLE IF NOT EXISTS feedback.reviews (
    review_id        SERIAL PRIMARY KEY,
    viewer_id        INTEGER NOT NULL REFERENCES box_office.viewers(viewer_id),
    movie_id         INTEGER NOT NULL REFERENCES cinema.movies(movie_id),
    rating           INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 10),
    comment          TEXT,
    review_timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS cafe.popcorn_menu (
    product_id SERIAL PRIMARY KEY,
    name       VARCHAR(100) NOT NULL,
    category   VARCHAR(50) NOT NULL,
    price      DECIMAL(10,2) NOT NULL CHECK (price > 0)
);

CREATE OR REPLACE FUNCTION box_office.check_session_window_and_gap() RETURNS trigger AS $$
DECLARE
    v_duration INTEGER;
    v_end      TIME;
BEGIN
    SELECT duration_minutes INTO v_duration
    FROM cinema.movies WHERE movie_id = NEW.movie_id;

    v_end := NEW.start_time + make_interval(mins => v_duration);

    IF NEW.start_time < TIME '06:00' OR v_end > TIME '23:00' OR v_end < NEW.start_time THEN
        RAISE EXCEPTION 'Сеанс должен начинаться не раньше 06:00 и заканчиваться не позже 23:00 (начало %, конец %)',
            NEW.start_time, v_end;
    END IF;

    IF EXISTS (
        SELECT 1
        FROM box_office.sessions s
        JOIN cinema.movies m ON m.movie_id = s.movie_id
        WHERE s.hall_id    = NEW.hall_id
          AND s.start_date = NEW.start_date
          AND s.session_id IS DISTINCT FROM NEW.session_id
          AND NEW.start_time < (s.start_time + make_interval(mins => m.duration_minutes)) + INTERVAL '15 minutes'
          AND s.start_time   < (v_end + INTERVAL '15 minutes')
    ) THEN
        RAISE EXCEPTION 'Зазор между сеансами в зале % на % меньше 15 минут', NEW.hall_id, NEW.start_date;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_session_window_gap
BEFORE INSERT OR UPDATE ON box_office.sessions
FOR EACH ROW EXECUTE FUNCTION box_office.check_session_window_and_gap();

CREATE OR REPLACE FUNCTION cinema.sync_hall_capacity() RETURNS trigger AS $$
DECLARE
    v_hall_id  INTEGER := COALESCE(NEW.hall_id, OLD.hall_id);
    v_capacity INTEGER;
    v_count    INTEGER;
BEGIN
    SELECT capacity INTO v_capacity FROM cinema.halls WHERE hall_id = v_hall_id;
    SELECT count(*)  INTO v_count    FROM cinema.seats WHERE hall_id = v_hall_id;

    IF v_count > v_capacity THEN
        RAISE EXCEPTION 'В зале % мест %, а вместимость только %', v_hall_id, v_count, v_capacity;
    END IF;

    RETURN NULL;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_seats_capacity
AFTER INSERT OR DELETE OR UPDATE OF hall_id ON cinema.seats
FOR EACH ROW EXECUTE FUNCTION cinema.sync_hall_capacity();

CREATE OR REPLACE FUNCTION box_office.check_seat_hall() RETURNS trigger AS $$
DECLARE
    v_seat_hall INTEGER;
    v_sess_hall INTEGER;
BEGIN
    SELECT hall_id INTO v_seat_hall FROM cinema.seats    WHERE seat_id    = NEW.seat_id;
    SELECT hall_id INTO v_sess_hall FROM box_office.sessions WHERE session_id = NEW.session_id;

    IF v_seat_hall IS DISTINCT FROM v_sess_hall THEN
        RAISE EXCEPTION 'Место % находится в зале %, а сеанс % — в зале %',
            NEW.seat_id, v_seat_hall, NEW.session_id, v_sess_hall;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_ticket_seat_hall
BEFORE INSERT OR UPDATE OF seat_id, session_id ON box_office.tickets
FOR EACH ROW EXECUTE FUNCTION box_office.check_seat_hall();

CREATE OR REPLACE FUNCTION box_office.calc_final_price() RETURNS trigger AS $$
DECLARE
    v_base DECIMAL(10,2);
BEGIN
    SELECT base_price INTO v_base FROM box_office.sessions WHERE session_id = NEW.session_id;

    IF NEW.ticket_type = 'взрослый' THEN
        NEW.final_price := v_base;
    ELSE
        NEW.final_price := round(v_base * 0.8, 2);
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_ticket_final_price
BEFORE INSERT OR UPDATE OF session_id, ticket_type ON box_office.tickets
FOR EACH ROW EXECUTE FUNCTION box_office.calc_final_price();

CREATE OR REPLACE FUNCTION box_office.check_child_on_18() RETURNS trigger AS $$
DECLARE
    v_rating VARCHAR(5);
BEGIN
    IF NEW.ticket_type = 'детский' THEN
        SELECT m.age_rating INTO v_rating
        FROM box_office.sessions s
        JOIN cinema.movies m ON m.movie_id = s.movie_id
        WHERE s.session_id = NEW.session_id;

        IF v_rating = '18+' THEN
            RAISE EXCEPTION 'Детский билет нельзя купить на фильм с рейтингом 18+';
        END IF;
    END IF;

    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER trg_ticket_child_18
BEFORE INSERT OR UPDATE OF session_id, ticket_type ON box_office.tickets
FOR EACH ROW EXECUTE FUNCTION box_office.check_child_on_18();

CREATE OR REPLACE FUNCTION box_office.make_purchase(
    p_ticket_ids     INTEGER[],
    p_points         INTEGER DEFAULT 0,
    p_purchase_ts    TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    p_payment_method VARCHAR(10) DEFAULT 'касса'
) RETURNS INTEGER AS $$
DECLARE
    v_cnt       INTEGER;
    v_min_v     INTEGER;
    v_max_v     INTEGER;
    v_viewer    INTEGER;
    v_points    INTEGER := COALESCE(p_points, 0);
    v_total     DECIMAL(10,2);
    v_loyalty   INTEGER;
    v_purchase  INTEGER;
    v_n_tickets INTEGER;
BEGIN
    SELECT count(*) INTO v_cnt
    FROM box_office.tickets
    WHERE ticket_id = ANY(p_ticket_ids);

    IF v_cnt <> COALESCE(array_length(p_ticket_ids, 1), 0) THEN
        RAISE EXCEPTION 'Не все переданные билеты существуют';
    END IF;

    IF EXISTS (
        SELECT 1 FROM box_office.tickets
        WHERE ticket_id = ANY(p_ticket_ids)
          AND (status <> 'забронирован' OR purchase_id IS NOT NULL)
    ) THEN
        RAISE EXCEPTION 'Все билеты должны быть забронированы и не оплачены';
    END IF;

    SELECT min(viewer_id), max(viewer_id) INTO v_min_v, v_max_v
    FROM box_office.tickets WHERE ticket_id = ANY(p_ticket_ids);

    IF v_min_v IS DISTINCT FROM v_max_v THEN
        RAISE EXCEPTION 'Все билеты покупки должны принадлежать одному зрителю';
    END IF;
    v_viewer := v_min_v;

    IF v_points <> 0 AND v_viewer IS NULL THEN
        RAISE EXCEPTION 'Списывать баллы можно только у покупателя-зрителя';
    END IF;

    SELECT sum(final_price), count(*) INTO v_total, v_n_tickets
    FROM box_office.tickets WHERE ticket_id = ANY(p_ticket_ids);

    IF v_viewer IS NOT NULL THEN
        SELECT loyalty_points INTO v_loyalty FROM box_office.viewers WHERE viewer_id = v_viewer;
        IF v_loyalty < v_points THEN
            RAISE EXCEPTION 'У зрителя % баллов %, а списать он хочет %', v_viewer, v_loyalty, v_points;
        END IF;
        IF v_points > v_total THEN
            RAISE EXCEPTION 'Стоимость покупки % меньше списываемых баллов %', v_total, v_points;
        END IF;
    END IF;

    INSERT INTO box_office.ticket_purchases
        (viewer_id, payment_method, points_spent, total_amount, purchase_date)
    VALUES
        (v_viewer, p_payment_method, v_points, v_total - v_points, p_purchase_ts)
    RETURNING purchase_id INTO v_purchase;

    UPDATE box_office.tickets
    SET purchase_id = v_purchase, status = 'оплачен'
    WHERE ticket_id = ANY(p_ticket_ids);

    IF v_viewer IS NOT NULL THEN
        UPDATE box_office.viewers
        SET loyalty_points = loyalty_points - v_points + v_n_tickets
        WHERE viewer_id = v_viewer;
    END IF;

    RETURN v_purchase;
END;
$$ LANGUAGE plpgsql;

CREATE OR REPLACE VIEW box_office.v_session_load AS
SELECT s.session_id,
       m.title,
       s.start_date,
       s.start_time,
       s.period,
       h.hall_number,
       h.capacity,
       count(t.ticket_id)              AS tickets_sold,
       h.capacity - count(t.ticket_id) AS free_seats
FROM box_office.sessions s
JOIN cinema.movies     m ON m.movie_id  = s.movie_id
JOIN cinema.halls      h ON h.hall_id   = s.hall_id
LEFT JOIN box_office.tickets t ON t.session_id = s.session_id
GROUP BY s.session_id, m.title, s.start_date, s.start_time, s.period, h.hall_number, h.capacity;
