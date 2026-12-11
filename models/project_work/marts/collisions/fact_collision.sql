-- Fact table for the motor vehicle collisions data mart
-- Grain: one row per NYPD-reported motor vehicle crash (collision_id), crash date Jan 1, 2020 or later
-- Same approach as the 311 fact: LEFT JOIN each dimension, '-1' when there's no match

WITH stg_second AS (
    SELECT * FROM {{ ref('stg_nyc_vehicle_collisions') }}
),

dim_date AS (
    SELECT * FROM {{ ref('dim_date') }}
),

dim_time_of_day AS (
    SELECT * FROM {{ ref('dim_time_of_day') }}
),

dim_location AS (
    SELECT * FROM {{ ref('dim_location') }}
),

dim_contributing_factor AS (
    SELECT * FROM {{ ref('dim_contributing_factor') }}
),

crashes AS (
    SELECT
        *,
        CAST(crash_date AS DATE) AS crash_day,
        {{ dbt_utils.generate_surrogate_key(['borough', 'zip']) }} AS location_key_calc,
        {{ dbt_utils.generate_surrogate_key(['contributing_factor']) }} AS contributing_factor_key_calc
    FROM stg_second
)

SELECT
    -- Degenerate dimension: the NYPD crash number
    cr.collision_id,

    -- Foreign keys
    COALESCE(d.date_key, '-1') AS crash_date_key,
    -- Crashes with an unreadable crash_time get the -1 time
    COALESCE(t.time_of_day_key, -1) AS crash_time_key,
    COALESCE(l.location_key, '-1') AS location_key,
    COALESCE(f.contributing_factor_key, '-1') AS contributing_factor_key,

    -- Measures
    cr.persons_injured,
    cr.persons_killed,
    cr.pedestrians_injured,
    cr.pedestrians_killed,
    cr.cyclists_injured,
    cr.cyclists_killed,
    cr.motorists_injured,
    cr.motorists_killed,
    cr.is_injury_collision,
    1 AS collision_count

FROM crashes AS cr
LEFT JOIN dim_date AS d
    ON cr.crash_day = d.full_date
LEFT JOIN dim_time_of_day AS t
    ON cr.crash_hour = t.hour_24
LEFT JOIN dim_location AS l
    ON cr.location_key_calc = l.location_key
LEFT JOIN dim_contributing_factor AS f
    ON cr.contributing_factor_key_calc = f.contributing_factor_key
