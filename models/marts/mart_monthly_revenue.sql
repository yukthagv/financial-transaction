{{
    config(
        materialized='table'
    )
}}

/*
  mart_monthly_revenue
  -----------------------------------------------------------------------
  Monthly revenue breakdown by merchant risk tier.

  Risk tier is derived from the MCC (Merchant Category Code) description
  using keyword classification, which is a standard approach in financial
  data modelling when an explicit risk taxonomy is not present in source:

    high   — gambling, crypto, money-service, cash-advance, adult content
    medium — travel, airlines, lodging, autos, fuel, electronics
    low    — grocery, pharmacy, healthcare, utilities, education

  Upstream models:
    - stg_transactions : one row per transaction, includes amount, mcc,
                         merchant_id, transaction_date
    - stg_merchants    : MCC code reference with mcc_description
*/

with transactions as (

    select
        transaction_id,
        transaction_date,
        merchant_id,
        mcc,
        amount

    from {{ ref('stg_transactions') }}

),

merchants as (

    select
        mcc,
        mcc_description

    from {{ ref('stg_merchants') }}

),

-- Join transactions to MCC descriptions and classify merchant risk tier
transactions_with_risk as (

    select
        t.transaction_id,
        t.transaction_date,
        t.merchant_id,
        t.mcc,
        t.amount,
        m.mcc_description,

        case
            when lower(m.mcc_description) like any (
                '%gambling%', '%casino%', '%betting%', '%lottery%',
                '%crypto%', '%cryptocurrency%', '%digital currency%',
                '%money transfer%', '%wire transfer%', '%money service%',
                '%cash advance%', '%payday%', '%pawn%',
                '%adult%', '%escort%', '%massage%'
            ) then 'high'

            when lower(m.mcc_description) like any (
                '%airline%', '%air carrier%', '%travel%', '%hotel%',
                '%lodging%', '%car rental%', '%auto%', '%automobile%',
                '%fuel%', '%gas station%', '%petroleum%',
                '%electronics%', '%computer%', '%telecom%'
            ) then 'medium'

            else 'low'
        end                                         as merchant_risk_tier

    from transactions as t
    left join merchants as m
        on t.mcc = m.mcc

),

-- Aggregate to month + risk tier grain
monthly_revenue as (

    select
        date_trunc('month', transaction_date)::date as revenue_month,
        merchant_risk_tier,
        sum(amount)                                 as total_revenue,
        count(transaction_id)                       as transaction_count,
        count(distinct merchant_id)                 as unique_merchants,
        avg(amount)                                 as avg_transaction_value

    from transactions_with_risk
    group by 1, 2

)

select
    revenue_month,
    merchant_risk_tier,
    total_revenue,
    transaction_count,
    unique_merchants,
    round(avg_transaction_value, 2)                 as avg_transaction_value

from monthly_revenue
order by revenue_month, merchant_risk_tier
