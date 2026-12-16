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
    viewer_id        INTEGER NOT NULL REFERENCES box_office.viewers(viewer_id) ON DELETE RESTRICT,
    movie_id         INTEGER NOT NULL REFERENCES cinema.movies(movie_id) ON DELETE RESTRICT,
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
