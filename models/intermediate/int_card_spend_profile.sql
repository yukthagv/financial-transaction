{{
    config(
        materialized='table'
    )
}}

/*
  int_card_spend_profile
  -----------------------------------------------------------------------
  Per-card monthly spend and usage profile used for card-level analytics
  and limit optimisation downstream.

  Captures:
    - monthly spend and debit/credit breakdown per card
    - last four digits of the card for display in dashboards
    - velocity signals: transactions per day, average gap between transactions
    - most active merchant city per card per month

  Upstream models:
    - stg_transactions : transaction records including created_at, card_last_four
    - stg_cards        : card metadata (brand, type, credit_limit)
*/

with transactions as (

    select
        transaction_id,
        created_at,
        transaction_date,
        card_id,
        card_last_four,
        client_id,
        amount,
        transaction_direction,
        merchant_id,
        merchant_city,
        mcc,
        has_error

    from {{ ref('stg_transactions') }}

),

cards as (

    select
        card_id,
        client_id,
        card_brand,
        card_type,
        credit_limit,
        has_chip,
        is_on_dark_web

    from {{ ref('stg_cards') }}

),

-- Monthly aggregates per card
monthly_card_agg as (

    select
        card_id,
        card_last_four,
        date_trunc('month', transaction_date)::date     as spend_month,
        count(transaction_id)                           as txn_count,
        sum(amount)                                     as net_spend,
        sum(case when transaction_direction = 'debit'
                 then abs(amount) else 0 end)           as total_debits,
        sum(case when transaction_direction = 'credit'
                 then amount else 0 end)                as total_credits,
        count(distinct merchant_id)                     as distinct_merchants,
        count(distinct merchant_city)                   as distinct_cities,
        sum(case when has_error then 1 else 0 end)      as error_count,
        min(created_at)                                 as first_txn_at,
        max(created_at)                                 as last_txn_at,
        -- Average hours between consecutive transactions (velocity proxy)
        datediff(
            'hour',
            min(created_at),
            max(created_at)
        ) / nullif(count(transaction_id) - 1, 0)       as avg_hours_between_txns

    from transactions
    group by card_id, card_last_four, date_trunc('month', transaction_date)::date

),

-- Most active merchant city per card per month
top_city as (

    select
        card_id,
        date_trunc('month', transaction_date)::date     as spend_month,
        merchant_city,
        count(transaction_id)                           as city_txn_count,
        row_number() over (
            partition by card_id, date_trunc('month', transaction_date)::date
            order by count(transaction_id) desc
        )                                               as city_rank

    from transactions
    group by card_id, date_trunc('month', transaction_date)::date, merchant_city

),

final as (

    select
        ma.card_id,
        ma.card_last_four,
        ma.spend_month,
        c.card_brand,
        c.card_type,
        c.credit_limit,
        c.has_chip,
        c.is_on_dark_web,
        ma.txn_count,
        ma.net_spend,
        ma.total_debits,
        ma.total_credits,
        ma.distinct_merchants,
        ma.distinct_cities,
        ma.error_count,
        ma.first_txn_at,
        ma.last_txn_at,
        ma.avg_hours_between_txns,
        tc.merchant_city                                as top_merchant_city,
        round(
            ma.net_spend / nullif(c.credit_limit, 0) * 100,
            2
        )                                               as utilisation_pct

    from monthly_card_agg as ma
    left join cards as c
        on ma.card_id = c.card_id
    left join top_city as tc
        on  ma.card_id     = tc.card_id
        and ma.spend_month = tc.spend_month
        and tc.city_rank   = 1

)

select * from final
