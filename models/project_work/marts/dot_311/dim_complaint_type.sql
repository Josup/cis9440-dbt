-- Complaint type dimension for DOT 311 service requests (dot_311 mart only)
-- Grain: one row per distinct (complaint_type, descriptor) combination
WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

distinct_complaint_types AS (
    SELECT DISTINCT
        complaint_type,
        descriptor
    FROM stg_311
    WHERE complaint_type IS NOT NULL
),

enriched AS (
    SELECT
        complaint_type,
        descriptor,
        -- Derived category (from my ELT plan), based on the complaint type.
        -- Street and highway conditions are grouped together since both are
        -- road surface problems, which is what our questions focus on
        CASE
            WHEN complaint_type IN ('Street Condition', 'Highway Condition') THEN 'Street Condition'
            WHEN complaint_type = 'Street Light Condition' THEN 'Street Lighting'
            WHEN complaint_type = 'Traffic Signal Condition' THEN 'Traffic Signal'
            ELSE 'Other'
        END AS complaint_category,
        -- Flags so analysts can filter quickly
        complaint_type IN ('Street Condition', 'Highway Condition') AS is_street_condition,
        complaint_type IN ('Street Light Condition', 'Traffic Signal Condition') AS is_lighting_or_signal
    FROM distinct_complaint_types
),

dim_complaint_type AS (
    SELECT
        {{ dbt_utils.generate_surrogate_key([
            'complaint_type', 'descriptor'
        ]) }} AS complaint_type_key,
        complaint_type,
        descriptor,
        complaint_category,
        is_street_condition,
        is_lighting_or_signal
    FROM enriched
),

-- Unknown row, so every fact row can still join to this dimension
-- (staging already drops requests without a complaint type, so this
-- should rarely or never be used)
null_placeholder AS (
    SELECT
        '-1' AS complaint_type_key,
        CAST(NULL AS STRING) AS complaint_type,
        CAST(NULL AS STRING) AS descriptor,
        'Unknown' AS complaint_category,
        FALSE AS is_street_condition,
        FALSE AS is_lighting_or_signal
)

SELECT * FROM dim_complaint_type
UNION ALL
SELECT * FROM null_placeholder
