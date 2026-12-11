-- Fact table for the DOT 311 data mart
-- Grain: one row per NYC 311 service request routed to DOT, created Jan 1, 2020 or later
-- Every dimension is LEFT JOINed and missing matches go to the '-1' placeholder row,
-- so no requests get dropped and every key always matches a dimension row

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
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

dim_complaint_type AS (
    SELECT * FROM {{ ref('dim_complaint_type') }}
),

dim_request_status AS (
    SELECT * FROM {{ ref('dim_request_status') }}
),

-- Build the same surrogate keys the dimensions use, from the staging columns
requests AS (
    SELECT
        request_id,
        CAST(created_date AS DATE) AS created_day,
        CAST(closed_date AS DATE) AS closed_day,
        created_hour,
        {{ dbt_utils.generate_surrogate_key(['borough', 'zip']) }} AS location_key_calc,
        {{ dbt_utils.generate_surrogate_key(['complaint_type', 'descriptor']) }} AS complaint_type_key_calc,
        {{ dbt_utils.generate_surrogate_key(['status']) }} AS request_status_key_calc,
        days_to_close
    FROM stg_311
)

SELECT
    -- Degenerate dimension: the 311 request number
    r.request_id AS service_request_id,

    -- Foreign keys
    COALESCE(created.date_key, '-1') AS created_date_key,
    -- Requests that are not closed yet get the -1 date
    COALESCE(closed.date_key, '-1') AS closed_date_key,
    COALESCE(t.time_of_day_key, -1) AS created_time_key,
    COALESCE(l.location_key, '-1') AS location_key,
    COALESCE(c.complaint_type_key, '-1') AS complaint_type_key,
    COALESCE(s.request_status_key, '-1') AS request_status_key,

    -- Measures
    r.days_to_close,
    1 AS request_count

FROM requests AS r
LEFT JOIN dim_date AS created
    ON r.created_day = created.full_date
LEFT JOIN dim_date AS closed
    ON r.closed_day = closed.full_date
LEFT JOIN dim_time_of_day AS t
    ON r.created_hour = t.hour_24
LEFT JOIN dim_location AS l
    ON r.location_key_calc = l.location_key
LEFT JOIN dim_complaint_type AS c
    ON r.complaint_type_key_calc = c.complaint_type_key
LEFT JOIN dim_request_status AS s
    ON r.request_status_key_calc = s.request_status_key
