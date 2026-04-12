with source as (
    select * from {{ source('financial_raw', 'users_data') }}
),

renamed as (
    select
        ID::integer                                         as client_id,
        CURRENT_AGE::integer                               as current_age,
        RETIREMENT_AGE::integer                            as retirement_age,
        BIRTH_YEAR::integer                                as birth_year,
        BIRTH_MONTH::integer                               as birth_month,
        GENDER                                             as gender,
        ADDRESS                                            as address,
        LATITUDE::float                                    as latitude,
        LONGITUDE::float                                   as longitude,
        replace(PER_CAPITA_INCOME, '$', '')::numeric(18,2) as per_capita_income,
        replace(YEARLY_INCOME, '$', '')::numeric(18,2)     as yearly_income,
        replace(TOTAL_DEBT, '$', '')::numeric(18,2)        as total_debt,
        CREDIT_SCORE::integer                              as credit_score,
        NUM_CREDIT_CARDS::integer                          as num_credit_cards
    from source
)

select * from renamed
