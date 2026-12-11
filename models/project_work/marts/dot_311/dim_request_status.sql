-- Request status dimension for the DOT 311 data mart
-- Grain: one row per distinct status (Open, Closed, In Progress, etc.)

WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

distinct_statuses AS (
    SELECT DISTINCT status
    FROM stg_311
    WHERE status IS NOT NULL
),

status_dimension AS (
    SELECT
        {{ dbt_utils.generate_surrogate_key(['status']) }} AS request_status_key,
        status,
        -- Status is uppercased in staging, so this is just for nicer labels
        INITCAP(status) AS status_label,
        -- Closed is the only status where the request is finished
        (status = 'CLOSED') AS is_closed
    FROM distinct_statuses
),

-- Null placeholder row for requests with no status
null_placeholder AS (
    SELECT
        '-1' AS request_status_key,
        CAST(NULL AS STRING) AS status,
        'Unknown' AS status_label,
        FALSE AS is_closed
)

SELECT * FROM status_dimension
UNION ALL
SELECT * FROM null_placeholder
