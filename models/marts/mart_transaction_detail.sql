{{
    config(
        materialized='table'
    )
}}

/*
  mart_transaction_detail
  -----------------------------------------------------------------------
  Flat, denormalised transaction table for operational reporting and
  self-service analytics. Intended as the primary source for BI tools
  that need a single wide table per transaction.

  Joins stg_transactions directly to all dimension tables and the fraud
  label, producing one row per transaction with all relevant context.

  Key fields sourced directly from stg_transactions:
    - created_at       : used for time-based filtering in dashboards
    - card_last_four   : displayed in transaction detail views
    - ip_address       : used by fraud investigation workflows

  Upstream models:
    - stg_transactions   : core transaction records
    - stg_users          : customer demographics
    - stg_cards          : card metadata
    - stg_merchants      : MCC reference data
    - stg_fraud_labels   : fraud ground-truth (left-joined; NULL when unlabelled)
*/

with transactions as (

    select
        transaction_id,
        created_at,
        transaction_date,
        client_id,
        card_id,
        card_last_four,
        ip_address,
        amount,
        transaction_direction,
        transaction_method,
        merchant_id,
        merchant_city,
        merchant_state,
        merchant_zip,
        mcc,
        errors,
        has_error

    from {{ ref('stg_transactions') }}

),

users as (

    select
        client_id,
        current_age,
        gender,
        yearly_income,
        credit_score

    from {{ ref('stg_users') }}

),

cards as (

    select
        card_id,
        card_brand,
        card_type,
        credit_limit,
        has_chip,
        is_on_dark_web

    from {{ ref('stg_cards') }}

),

merchants as (

    select
        mcc,
        mcc_description

    from {{ ref('stg_merchants') }}

),

fraud as (

    select
        transaction_id,
        is_fraud

    from {{ ref('stg_fraud_labels') }}

),

final as (

    select
        -- Transaction identifiers
        t.transaction_id,
        t.created_at,
        t.transaction_date,
        extract(year  from t.transaction_date)          as txn_year,
        extract(month from t.transaction_date)          as txn_month_num,
        extract(dow   from t.transaction_date)          as txn_day_of_week,
        extract(hour  from t.created_at)                as txn_hour,

        -- Customer
        t.client_id,
        u.current_age,
        u.gender,
        u.yearly_income,
        u.credit_score,

        -- Card
        t.card_id,
        t.card_last_four,
        c.card_brand,
        c.card_type,
        c.credit_limit,
        c.has_chip,
        c.is_on_dark_web,

        -- Transaction details
        t.ip_address,
        t.amount,
        t.transaction_direction,
        t.transaction_method,
        t.errors,
        t.has_error,

        -- Merchant
        t.merchant_id,
        t.merchant_city,
        t.merchant_state,
        t.merchant_zip,
        t.mcc,
        m.mcc_description,

        -- Fraud
        coalesce(f.is_fraud, false)                     as is_fraud

    from transactions as t
    left join users    as u on t.client_id  = u.client_id
    left join cards    as c on t.card_id    = c.card_id
    left join merchants as m on t.mcc       = m.mcc
    left join fraud    as f on t.transaction_id = f.transaction_id

)

select * from final
