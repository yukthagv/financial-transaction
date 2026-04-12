with source as (
    select * from {{ source('financial_raw', 'train_fraud_labels') }}
),

renamed as (
    select
        TRANSACTION_ID::integer                                     as transaction_id,
        IS_FRAUD                                                    as is_fraud_raw,
        case when upper(IS_FRAUD) = 'YES' then true else false end  as is_fraud
    from source
)

select * from renamed
