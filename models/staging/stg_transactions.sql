with source as (
    select * from {{ source('financial_raw', 'transactions_data') }}
),

renamed as (
    select
        ID::integer                                         as transaction_id,
        try_to_timestamp(DATE, 'YYYY-MM-DD HH24:MI:SS')    as transaction_at,
        date(try_to_timestamp(DATE, 'YYYY-MM-DD HH24:MI:SS')) as transaction_date,
        CLIENT_ID::integer                                  as client_id,
        CARD_ID::integer                                    as card_id,
        replace(AMOUNT, '$', '')::numeric(18, 2)           as amount,
        case
            when replace(AMOUNT, '$', '')::numeric(18, 2) < 0 then 'debit'
            else 'credit'
        end                                                 as transaction_direction,
        USE_CHIP                                            as transaction_method,
        MERCHANT_ID::integer                               as merchant_id,
        MERCHANT_CITY                                       as merchant_city,
        MERCHANT_STATE                                      as merchant_state,
        nullif(ZIP, '')                                     as merchant_zip,
        MCC::integer                                        as mcc,
        nullif(trim(ERRORS), '')                            as errors,
        case when nullif(trim(ERRORS), '') is not null
             then true else false end                       as has_error
    from source
)

select * from renamed
