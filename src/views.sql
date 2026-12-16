-----1-----инамика продаж. Показать, как меняется цена билета в зависимости от времени сеанса (утро, день, вечер, ночь) и дня недели.

DROP VIEW IF EXISTS sales_dynamics;

CREATE VIEW sales_dynamics AS
WITH ticket_data AS (
    SELECT
        CASE EXTRACT(DOW FROM s.start_date)
            WHEN 0 THEN 'Воскресенье'
            WHEN 1 THEN 'Понедельник'
            WHEN 2 THEN 'Вторник'
            WHEN 3 THEN 'Среда'
            WHEN 4 THEN 'Четверг'
            WHEN 5 THEN 'Пятница'
            WHEN 6 THEN 'Суббота'
        END AS weekday,
        CASE
            WHEN EXTRACT(HOUR FROM s.start_time) >= 6
                 AND EXTRACT(HOUR FROM s.start_time) < 12 THEN 'утро'
            WHEN EXTRACT(HOUR FROM s.start_time) >= 12
                 AND EXTRACT(HOUR FROM s.start_time) < 18 THEN 'день'
            WHEN EXTRACT(HOUR FROM s.start_time) >= 18
                 AND EXTRACT(HOUR FROM s.start_time) < 21 THEN 'вечер'
            ELSE 'ночь'
        END AS time_of_day,
        t.final_price
    FROM box_office.tickets AS t
    JOIN box_office.sessions AS s
        ON t.session_id = s.session_id
)
SELECT
    weekday,
    time_of_day,
    ROUND(AVG(final_price)) AS average_price
FROM ticket_data
GROUP BY weekday, time_of_day;

-----2----- Популярность жанров. Определить, какие жанры наиболее популярны для каждого возрастного рейтинга.
CREATE OR REPLACE VIEW popular_genres AS

WITH genre_stats AS (
    SELECT
        m.age_rating,
        g.name AS genre_name,
        COUNT(t.ticket_id) AS tickets_sold
    FROM box_office.tickets t
    JOIN box_office.sessions s
        ON t.session_id = s.session_id
    JOIN cinema.movies m
        ON s.movie_id = m.movie_id
    JOIN cinema.movie_genres mg
        ON m.movie_id = mg.movie_id
    JOIN cinema.genres g
        ON mg.genre_id = g.genre_id
    WHERE t.status = 'использован'
    GROUP BY m.age_rating, g.name
),

ranked_genres AS (
    SELECT
        *,
        RANK() OVER (
            PARTITION BY age_rating
            ORDER BY tickets_sold DESC
        ) AS genre_rank
    FROM genre_stats
)

SELECT
    age_rating,
    genre_name,
    tickets_sold
FROM ranked_genres
WHERE genre_rank = 1;


-----3----- Определить оптимальное расписание сеансов: какие фильмы показывать в какое время и в каких залах, чтобы максимизировать выручку с учётом популярности фильмов и заполняемости залов.
DROP VIEW IF EXISTS optimal_schedule;
CREATE OR REPLACE VIEW optimal_schedule AS

WITH ticket_data AS (
    SELECT
		CASE EXTRACT(DOW FROM s.start_date)
		    WHEN 0 THEN 'Воскресенье'
		    WHEN 1 THEN 'Понедельник'
		    WHEN 2 THEN 'Вторник'
		    WHEN 3 THEN 'Среда'
		    WHEN 4 THEN 'Четверг'
		    WHEN 5 THEN 'Пятница'
		    WHEN 6 THEN 'Суббота'
		END AS weekday,
		
        CASE
            WHEN EXTRACT(HOUR FROM s.start_time) >= 6
                 AND EXTRACT(HOUR FROM s.start_time) < 12 THEN 'утро'
            WHEN EXTRACT(HOUR FROM s.start_time) >= 12
                 AND EXTRACT(HOUR FROM s.start_time) < 18 THEN 'день'
            WHEN EXTRACT(HOUR FROM s.start_time) >= 18
                 AND EXTRACT(HOUR FROM s.start_time) < 21 THEN 'вечер'
            ELSE 'ночь'
        END AS time_of_day,
        COUNT(t.ticket_id) AS ticket_count,
        ROUND (AVG(t.final_price)) AS average_price
    FROM box_office.tickets t
    JOIN box_office.sessions s
        ON t.session_id = s.session_id
    WHERE t.status = 'использован'
    GROUP BY weekday, time_of_day
),

movie_popularity AS (
    SELECT
        m.movie_id,
        m.title,
        COUNT(t.ticket_id) AS tickets_sold
    FROM box_office.tickets t
    JOIN box_office.sessions s
        ON t.session_id = s.session_id
    JOIN cinema.movies m
        ON s.movie_id = m.movie_id
    WHERE t.status = 'использован'
    GROUP BY m.movie_id, m.title
),

movie_popularity_ratio AS (
    SELECT
        *,
        tickets_sold::DECIMAL / SUM(tickets_sold) OVER () AS popularity
    FROM movie_popularity
),

schedule_candidates AS (
    SELECT
        td.weekday,
        td.time_of_day,
        h.hall_id,
        h.hall_number,
        h.capacity,
        mp.movie_id,
        mp.title,
        mp.popularity,
        td.ticket_count,
        td.average_price,

        ROUND (LEAST(
            mp.popularity * td.ticket_count,
            h.capacity
        ))   AS expected_visitors

    FROM ticket_data td
    CROSS JOIN movie_popularity_ratio mp
    CROSS JOIN cinema.halls h
),

revenue_estimates AS (
    SELECT
        *,
        expected_visitors * average_price AS expected_revenue
    FROM schedule_candidates
),

ranked_schedule AS (
    SELECT
        *,
        ROW_NUMBER() OVER (
            PARTITION BY weekday, time_of_day, hall_id
            ORDER BY expected_revenue DESC
        ) AS rn
    FROM revenue_estimates
)

SELECT
    weekday,
    time_of_day,
    hall_number,
    movie_id,
    title,
    expected_visitors,
    average_price,
    expected_revenue
FROM ranked_schedule
WHERE rn = 1;