-- Clean and standardize NYC Motor Vehicle Collisions (crashes) data
-- One row per crash (collision_id), crash_date 2020-01-01 and later
-- Column names for conformed dimensions match the 311 staging model: zip, borough

WITH source AS (
    SELECT * FROM {{ source('raw', 'source_motor_vehicle_collisions') }}
),

-- Public zip code boundaries (Census zip code tabulation areas) for NY,
-- used to fill in missing zip codes from the crash's latitude/longitude
zip_boundaries AS (
    SELECT
        zip_code AS boundary_zip,
        zip_code_geom
    FROM `bigquery-public-data.geo_us_boundaries.zip_codes`
    WHERE state_code = 'NY'
),

cleaned AS (
    SELECT
        -- Identifiers
        CAST(collision_id AS STRING) AS collision_id,

        -- Date/Time
        CAST(crash_date AS TIMESTAMP) AS crash_date,
        CAST(crash_time AS STRING) AS crash_time,
        -- crash_time is text like "14:35"; take the hour (0-23) for dim_time_of_day.
        -- Crashes at exactly 00:00 stay in hour 0 (about 1.7% of crashes; might mean
        -- the time wasn't recorded, so noted as a known limitation)
        SAFE_CAST(SPLIT(CAST(crash_time AS STRING), ':')[SAFE_OFFSET(0)] AS INT64) AS crash_hour,

        -- Location - same zip code cleaning as the 311 staging model
        CASE
            WHEN UPPER(TRIM(CAST(zip_code AS STRING))) IN ('N/A', 'NA') THEN NULL
            WHEN LENGTH(TRIM(CAST(zip_code AS STRING))) = 5 THEN TRIM(CAST(zip_code AS STRING))
            WHEN LENGTH(CAST(zip_code AS STRING)) = 9 THEN CAST(zip_code AS STRING)
            WHEN LENGTH(CAST(zip_code AS STRING)) = 10
                AND REGEXP_CONTAINS(CAST(zip_code AS STRING), r'^\d{5}-\d{4}')
            THEN CAST(zip_code AS STRING)
            ELSE NULL
        END AS zip,

        -- Location - same borough standardization as the 311 staging model
        CASE
            WHEN UPPER(TRIM(borough)) IN ('MANHATTAN', 'NEW YORK COUNTY') THEN 'Manhattan'
            WHEN UPPER(TRIM(borough)) IN ('BRONX', 'THE BRONX') THEN 'Bronx'
            WHEN UPPER(TRIM(borough)) IN ('BROOKLYN', 'KINGS COUNTY') THEN 'Brooklyn'
            WHEN UPPER(TRIM(borough)) IN ('QUEENS', 'QUEEN', 'QUEENS COUNTY') THEN 'Queens'
            WHEN UPPER(TRIM(borough)) IN ('STATEN ISLAND', 'RICHMOND COUNTY') THEN 'Staten Island'
            ELSE 'UNKNOWN or CITYWIDE'
        END AS borough,

        -- Coordinates of 0 are not real NYC locations, so treat them as missing
        NULLIF(CAST(latitude AS FLOAT64), 0) AS latitude,
        NULLIF(CAST(longitude AS FLOAT64), 0) AS longitude,

        -- Injury/fatality counts: blanks become 0
        COALESCE(SAFE_CAST(number_of_persons_injured AS INT64), 0) AS persons_injured,
        COALESCE(SAFE_CAST(number_of_persons_killed AS INT64), 0) AS persons_killed,
        COALESCE(SAFE_CAST(number_of_pedestrians_injured AS INT64), 0) AS pedestrians_injured,
        COALESCE(SAFE_CAST(number_of_pedestrians_killed AS INT64), 0) AS pedestrians_killed,
        COALESCE(SAFE_CAST(number_of_cyclist_injured AS INT64), 0) AS cyclists_injured,
        COALESCE(SAFE_CAST(number_of_cyclist_killed AS INT64), 0) AS cyclists_killed,
        COALESCE(SAFE_CAST(number_of_motorist_injured AS INT64), 0) AS motorists_injured,
        COALESCE(SAFE_CAST(number_of_motorist_killed AS INT64), 0) AS motorists_killed,

        -- Main contributing factor (vehicle 1). "Unspecified", "Does Not Apply" and
        -- blanks are grouped as "Unspecified" (about 32% of crashes - all kept)
        CASE
            WHEN contributing_factor_vehicle_1 IS NULL
                OR TRIM(contributing_factor_vehicle_1) IN ('', 'Unspecified', 'Does Not Apply')
            THEN 'Unspecified'
            ELSE TRIM(contributing_factor_vehicle_1)
        END AS contributing_factor,

        -- Metadata
        CURRENT_TIMESTAMP() AS _stg_loaded_at

    FROM source

    -- Filters
    WHERE collision_id IS NOT NULL
        AND crash_date IS NOT NULL
        AND CAST(crash_date AS DATE) >= DATE '2020-01-01'

    -- Deduplicate: one row per crash
    QUALIFY ROW_NUMBER() OVER (PARTITION BY collision_id ORDER BY crash_date DESC) = 1
),

-- Fill in missing zip codes: find the zip code boundary the crash point falls in
with_zip AS (
    SELECT
        cleaned.* EXCEPT (zip),
        COALESCE(cleaned.zip, zb.boundary_zip) AS zip,
        CASE
            WHEN cleaned.zip IS NOT NULL THEN 'source'
            WHEN zb.boundary_zip IS NOT NULL THEN 'from_coordinates'
            ELSE 'unknown'
        END AS zip_source
    FROM cleaned
    LEFT JOIN zip_boundaries AS zb
        ON cleaned.zip IS NULL
        AND cleaned.latitude IS NOT NULL
        AND cleaned.longitude IS NOT NULL
        AND ST_CONTAINS(zb.zip_code_geom, ST_GEOGPOINT(cleaned.longitude, cleaned.latitude))
)

SELECT
    *,
    -- At least one person injured or killed
    (persons_injured > 0 OR persons_killed > 0) AS is_injury_collision
FROM with_zip
-- All should be part of this table after running: stg_nyc_vehicle_collisions
