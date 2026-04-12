with source as (
    select * from {{ source('financial_raw', 'mcc_codes') }}
),

renamed as (
    select
        MCC_CODE::integer   as mcc,
        DESCRIPTION         as mcc_description
    from source
)

select * from renamed
