-- Time of day dimension shared by both data sources (conformed)
-- Grain: one row per hour of the day (0-23)
-- 311 requests use the hour they were created, collisions use the hour of the crash

WITH hours AS (
    SELECT hour_24
    FROM UNNEST(GENERATE_ARRAY(0, 23)) AS hour_24
),

time_dimension AS (
    SELECT
        -- The hour itself works fine as the key since there are only 24 of them
        hour_24 AS time_of_day_key,
        hour_24,
        -- Easier to read label for charts, like "12 AM", "1 PM"
        CONCAT(
            CAST(CASE WHEN MOD(hour_24, 12) = 0 THEN 12 ELSE MOD(hour_24, 12) END AS STRING),
            CASE WHEN hour_24 < 12 THEN ' AM' ELSE ' PM' END
        ) AS hour_label,
        -- Group hours into parts of the day
        CASE
            WHEN hour_24 BETWEEN 0 AND 5 THEN 'Overnight'
            WHEN hour_24 BETWEEN 6 AND 11 THEN 'Morning'
            WHEN hour_24 BETWEEN 12 AND 16 THEN 'Afternoon'
            WHEN hour_24 BETWEEN 17 AND 20 THEN 'Evening'
            ELSE 'Night'
        END AS day_part,
        -- Rush hours (7-9 AM and 4-7 PM), when most traffic is on the road
        (hour_24 BETWEEN 7 AND 9 OR hour_24 BETWEEN 16 AND 18) AS is_rush_hour,
        -- Dark hours, for comparing street lighting complaints to crashes
        (hour_24 >= 20 OR hour_24 < 6) AS is_nighttime
    FROM hours
),

-- Null placeholder row: for crashes with no usable crash_time
null_placeholder AS (
    SELECT
        -1 AS time_of_day_key,
        CAST(NULL AS INT64) AS hour_24,
        'Unknown' AS hour_label,
        'Unknown' AS day_part,
        FALSE AS is_rush_hour,
        FALSE AS is_nighttime
)

SELECT * FROM time_dimension
UNION ALL
SELECT * FROM null_placeholder
