-- Location dimension shared by both data sources (conformed)
-- Grain: one row per distinct combination of borough and zip
WITH stg_311 AS (
    SELECT * FROM {{ ref('stg_nyc_311_dot') }}
),

stg_second AS (
    SELECT * FROM {{ ref('stg_nyc_vehicle_collisions') }}
),

-- Every borough + zip combination that shows up in either data source
all_locations AS (
    SELECT DISTINCT
        borough,
        zip
    FROM stg_311
    WHERE borough IS NOT NULL
       OR zip IS NOT NULL

    UNION DISTINCT

    SELECT DISTINCT
        borough,
        zip
    FROM stg_second
    WHERE borough IS NOT NULL
       OR zip IS NOT NULL
),

location_dimension AS (
    SELECT
        {{ dbt_utils.generate_surrogate_key([
            'borough', 'zip'
        ]) }} AS location_key,
        borough,
        zip,
        -- Easy filter for analysts: TRUE when we have an actual zip code.
        -- FALSE when there's no zip (or the 311 caller was anonymous),
        -- so only the borough (or nothing) is known, and for the -1 row
        (zip IS NOT NULL AND zip != 'Anonymous') AS is_known_location
    FROM all_locations
),

-- Null placeholder row to handle NULL values
-- Fact tables will use -1 when a record's location can't be matched
null_placeholder AS (
    SELECT
        '-1' AS location_key,
        CAST(NULL AS STRING) AS borough,
        CAST(NULL AS STRING) AS zip,
        FALSE AS is_known_location
)

SELECT * FROM location_dimension
UNION ALL
SELECT * FROM null_placeholder
