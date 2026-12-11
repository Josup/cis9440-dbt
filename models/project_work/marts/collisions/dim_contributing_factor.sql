-- Contributing factor dimension for the motor vehicle collisions data mart
-- Grain: one row per distinct contributing factor (vehicle 1's main factor)
-- Blanks, "Unspecified" and "Does Not Apply" were already grouped as "Unspecified" in staging

WITH stg_second AS (
    SELECT * FROM {{ ref('stg_nyc_vehicle_collisions') }}
),

distinct_factors AS (
    SELECT DISTINCT contributing_factor
    FROM stg_second
    WHERE contributing_factor IS NOT NULL
),

factor_dimension AS (
    SELECT
        {{ dbt_utils.generate_surrogate_key(['contributing_factor']) }} AS contributing_factor_key,
        contributing_factor,
        -- Group the ~60 NYPD factors into a few categories for analysis
        CASE
            WHEN contributing_factor = 'Unspecified' THEN 'Unspecified'
            -- Problems with the road itself: these are the ones DOT is responsible for,
            -- and they line up with the 311 street condition / lighting / signal complaints
            WHEN contributing_factor IN (
                'Pavement Defective', 'Pavement Slippery',
                'Traffic Control Device Improper/Non-Working',
                'Lane Marking Improper/Inadequate', 'Shoulders Defective/Improper',
                'Obstruction/Debris',
                'View Obstructed/Limited'
            ) THEN 'Road / Infrastructure'
            WHEN contributing_factor IN ('Glare', 'Animals Action') THEN 'Environment'
            WHEN contributing_factor IN (
                'Driver Inattention/Distraction', 'Passenger Distraction',
                'Outside Car Distraction', 'Cell Phone (hand-Held)', 'Cell Phone (hand-held)',
                'Cell Phone (hands-free)', 'Texting', 'Using On Board Navigation Device',
                'Other Electronic Device', 'Listening/Using Headphones', 'Eating or Drinking'
            ) THEN 'Distraction'
            WHEN contributing_factor IN (
                'Alcohol Involvement', 'Drugs (illegal)', 'Drugs (Illegal)',
                'Prescription Medication', 'Fatigued/Drowsy', 'Fell Asleep',
                'Lost Consciousness', 'Illnes', 'Illness', 'Physical Disability'
            ) THEN 'Impairment'
            WHEN contributing_factor IN (
                'Brakes Defective', 'Steering Failure', 'Tire Failure/Inadequate',
                'Accelerator Defective', 'Headlights Defective', 'Tow Hitch Defective',
                'Windshield Inadequate', 'Other Vehicular', 'Vehicle Vandalism',
                'Oversized Vehicle', 'Tinted Windows', 'Other Lighting Defects'
            ) THEN 'Vehicle'
            WHEN contributing_factor IN (
                'Pedestrian/Bicyclist/Other Pedestrian Error/Confusion'
            ) THEN 'Pedestrian / Cyclist'
            -- Codes that are just numbers are data entry mistakes
            WHEN REGEXP_CONTAINS(contributing_factor, r'^\d+$') THEN 'Unspecified'
            -- Everything else is driver behavior (speeding, failure to yield, etc.)
            ELSE 'Driver Behavior'
        END AS factor_category
    FROM distinct_factors
),

with_flag AS (
    SELECT
        *,
        (factor_category = 'Road / Infrastructure') AS is_road_or_infrastructure
    FROM factor_dimension
),

-- Null placeholder row
null_placeholder AS (
    SELECT
        '-1' AS contributing_factor_key,
        CAST(NULL AS STRING) AS contributing_factor,
        'Unknown' AS factor_category,
        FALSE AS is_road_or_infrastructure
)

SELECT * FROM with_flag
UNION ALL
SELECT * FROM null_placeholder
