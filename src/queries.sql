-- 1. Залы со средней заполняемостью выше 90% за последние 7 дней
WITH session_occupancy AS (
    SELECT
        s.session_id,
        h.hall_number,
        COUNT(t.ticket_id) * 100.0 / h.capacity AS occupancy
    FROM box_office.sessions AS s
    LEFT JOIN box_office.tickets AS t
        ON t.session_id = s.session_id
        AND t.status IN ('оплачен', 'использован')
    JOIN cinema.halls AS h
        ON h.hall_id = s.hall_id
    WHERE s.start_date >= CURRENT_DATE - INTERVAL '6 days'
      AND s.start_date < CURRENT_DATE + INTERVAL '1 day'
    GROUP BY s.session_id, h.hall_number, h.capacity
)
SELECT
    hall_number,
    ROUND(AVG(occupancy)) AS average_occupancy
FROM session_occupancy
GROUP BY hall_number
HAVING AVG(occupancy) > 90
ORDER BY hall_number;


-- 2. Фильмы с рейтингом ниже 5, шедшие в прокате больше одного дня
WITH movie_sessions AS (
    SELECT
        movie_id,
        MIN(start_date) AS first_session,
        MAX(start_date) AS last_session
    FROM box_office.sessions
    GROUP BY movie_id
),
movie_ratings AS (
    SELECT
        movie_id,
        AVG(rating) AS avg_rating
    FROM feedback.reviews
    GROUP BY movie_id
)
SELECT
    m.title,
    mr.avg_rating
FROM cinema.movies AS m
JOIN movie_sessions AS ms
    ON ms.movie_id = m.movie_id
JOIN movie_ratings AS mr
    ON mr.movie_id = m.movie_id
WHERE ms.last_session - ms.first_session > 1
  AND mr.avg_rating < 5
ORDER BY mr.avg_rating, m.title;


-- 3. Среднее число использованных билетов по дням недели
WITH daily_visitors AS (
    SELECT
        s.start_date,
        COUNT(t.ticket_id) AS visitors
    FROM box_office.sessions AS s
    JOIN box_office.tickets AS t
        ON t.session_id = s.session_id
    WHERE t.status = 'использован'
    GROUP BY s.start_date
)
SELECT
    CASE EXTRACT(DOW FROM start_date)
        WHEN 0 THEN 'Воскресенье'
        WHEN 1 THEN 'Понедельник'
        WHEN 2 THEN 'Вторник'
        WHEN 3 THEN 'Среда'
        WHEN 4 THEN 'Четверг'
        WHEN 5 THEN 'Пятница'
        WHEN 6 THEN 'Суббота'
    END AS weekday,
    ROUND(AVG(visitors)) AS avg_visitors
FROM daily_visitors
GROUP BY EXTRACT(DOW FROM start_date)
ORDER BY EXTRACT(DOW FROM start_date);


-- 4. Десять мест с наибольшим количеством билетов
SELECT
    s.seat_id,
    s.row_number,
    s.seat_number,
    COUNT(t.ticket_id) AS booking_count
FROM cinema.seats AS s
JOIN box_office.tickets AS t
    ON t.seat_id = s.seat_id
GROUP BY s.seat_id, s.row_number, s.seat_number
ORDER BY booking_count DESC, s.seat_id
LIMIT 10;
