with source as (
    select * from {{ source('financial_raw', 'cards_data') }}
),

renamed as (
    select
        ID                                                          as card_id,
        CLIENT_ID                                                   as client_id,
        CARD_BRAND                                                  as card_brand,
        CARD_TYPE                                                   as card_type,
        CARD_NUMBER                                                 as card_number,
        TO_DATE(EXPIRES, 'MM/YYYY')                                 as expires_date,
        CVV                                                         as cvv,
        case when upper(HAS_CHIP) = 'YES' then true else false end  as has_chip,
        NUM_CARDS_ISSUED::integer                                   as num_cards_issued,
        replace(CREDIT_LIMIT, '$', '')::numeric(18, 2)             as credit_limit,
        TO_DATE(ACCT_OPEN_DATE, 'MM/YYYY')                         as acct_open_date,
        YEAR_PIN_LAST_CHANGED::integer                              as year_pin_last_changed,
        case when upper(CARD_ON_DARK_WEB) = 'YES' then true
             else false end                                         as is_on_dark_web
    from source
)

select * from renamed
