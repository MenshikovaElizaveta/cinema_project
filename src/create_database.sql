CREATE TABLE IF NOT EXISTS genres (
    genre_id SERIAL PRIMARY KEY,
    name VARCHAR(50) NOT NULL UNIQUE
);

CREATE TABLE IF NOT EXISTS halls (
    hall_id SERIAL PRIMARY KEY,
    hall_number INTEGER NOT NULL UNIQUE,
    capacity INTEGER NOT NULL CHECK (capacity > 0),
    screen_type VARCHAR(10) NOT NULL CHECK (screen_type IN ('обычный', 'IMAX', '4DX')),
    sound_system VARCHAR(20) NOT NULL CHECK (sound_system IN ('Dolby Atmos', 'DTS:X', 'Dolby Digital'))
);

CREATE TABLE IF NOT EXISTS movies (
    movie_id SERIAL PRIMARY KEY,
    title VARCHAR(200) NOT NULL,
    duration_minutes INTEGER NOT NULL CHECK (duration_minutes > 0),
    age_rating VARCHAR(5) NOT NULL CHECK (age_rating IN ('0+', '6+', '12+', '16+', '18+')),
    premiere_date DATE NOT NULL
);

CREATE TABLE IF NOT EXISTS movie_genres (
    movie_id INTEGER NOT NULL REFERENCES movies(movie_id) ON DELETE CASCADE,
    genre_id INTEGER NOT NULL REFERENCES genres(genre_id) ON DELETE CASCADE,
    PRIMARY KEY (movie_id, genre_id)
);

CREATE TABLE IF NOT EXISTS sessions (
    session_id SERIAL PRIMARY KEY,
    movie_id INTEGER NOT NULL REFERENCES movies(movie_id),
    hall_id INTEGER NOT NULL REFERENCES halls(hall_id),
    start_date DATE NOT NULL,
    start_time TIME NOT NULL CHECK (start_time >= '11:00'),
    end_time TIME NOT NULL,
    tickets_sold INTEGER DEFAULT 0 CHECK (tickets_sold >= 0),
    base_price DECIMAL(10,2) NOT NULL CHECK (base_price > 0)
);

CREATE TABLE IF NOT EXISTS seats (
    seat_id SERIAL PRIMARY KEY,
    hall_id INTEGER NOT NULL REFERENCES halls(hall_id),
    row_number INTEGER NOT NULL CHECK (row_number > 0),
    seat_number INTEGER NOT NULL CHECK (seat_number > 0),
    UNIQUE(hall_id, row_number, seat_number)
);

CREATE TABLE IF NOT EXISTS viewers (
    viewer_id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    email VARCHAR(100) UNIQUE,
    birth_date DATE NOT NULL,
    loyalty_points INTEGER DEFAULT 0 CHECK (loyalty_points >= 0)
);

CREATE TABLE IF NOT EXISTS bookings (
    booking_id SERIAL PRIMARY KEY,
    viewer_id INTEGER NOT NULL REFERENCES viewers(viewer_id),
    session_id INTEGER NOT NULL REFERENCES sessions(session_id),
    seat_id INTEGER NOT NULL REFERENCES seats(seat_id),
    booking_status VARCHAR(20) NOT NULL CHECK (booking_status IN ('активно', 'отменено', 'превращено_в_билет')),
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    expires_at TIMESTAMP NOT NULL
);

CREATE TABLE IF NOT EXISTS ticket_purchases (
    purchase_id SERIAL PRIMARY KEY,
    viewer_id INTEGER NOT NULL REFERENCES viewers(viewer_id),
    payment_method VARCHAR(10) NOT NULL CHECK (payment_method IN ('онлайн', 'касса')),
    points_used BOOLEAN DEFAULT FALSE,
    total_amount DECIMAL(10,2) NOT NULL,
    purchase_date TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS tickets (
    ticket_id SERIAL PRIMARY KEY,
    purchase_id INTEGER NOT NULL REFERENCES ticket_purchases(purchase_id),
    session_id INTEGER NOT NULL REFERENCES sessions(session_id),
    seat_id INTEGER NOT NULL REFERENCES seats(seat_id),
    ticket_type VARCHAR(20) NOT NULL CHECK (ticket_type IN ('взрослый', 'детский', 'льготный')),
    status VARCHAR(20) NOT NULL CHECK (status IN ('забронирован', 'оплачен', 'использован')),
    final_price DECIMAL(10,2) NOT NULL
);

CREATE TABLE IF NOT EXISTS reviews (
    review_id SERIAL PRIMARY KEY,
    viewer_id INTEGER NOT NULL REFERENCES viewers(viewer_id),
    movie_id INTEGER NOT NULL REFERENCES movies(movie_id),
    rating INTEGER NOT NULL CHECK (rating BETWEEN 1 AND 10),
    comment TEXT,
    review_timestamp TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE TABLE IF NOT EXISTS popcorn_menu (
    product_id SERIAL PRIMARY KEY,
    name VARCHAR(100) NOT NULL,
    category VARCHAR(50) NOT NULL,
    price DECIMAL(10,2) NOT NULL CHECK (price > 0)
);
