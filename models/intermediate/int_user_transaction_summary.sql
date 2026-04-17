{{
    config(
        materialized='table'
    )
}}

/*
  int_user_transaction_summary
  -----------------------------------------------------------------------
  Monthly per-user transaction summary enriched with customer demographics.

  Captures:
    - spend and transaction volume per calendar month
    - days since the user's most recent transaction (recency signal)
    - count of distinct cards and merchants used in the period

  Upstream models:
    - stg_transactions : raw transaction records, including transaction_at
    - stg_users        : customer demographics (credit_score, yearly_income, etc.)
*/

with transactions as (

    select
        transaction_id,
        transaction_at,
        transaction_date,
        client_id,
        card_id,
        amount,
        transaction_direction,
        merchant_id,
        has_error

    from {{ ref('stg_transactions') }}

),

users as (

    select
        client_id,
        current_age,
        gender,
        yearly_income,
        credit_score,
        num_credit_cards

    from {{ ref('stg_users') }}

),

-- Monthly aggregates per user
monthly_agg as (

    select
        client_id,
        date_trunc('month', transaction_date)::date         as txn_month,
        count(transaction_id)                               as txn_count,
        sum(amount)                                         as total_spend,
        sum(case when transaction_direction = 'debit'
                 then abs(amount) else 0 end)               as total_debits,
        sum(case when transaction_direction = 'credit'
                 then amount else 0 end)                    as total_credits,
        count(distinct card_id)                             as distinct_cards_used,
        count(distinct merchant_id)                         as distinct_merchants,
        sum(case when has_error then 1 else 0 end)          as error_txn_count,
        max(transaction_at)                                 as last_txn_at

    from transactions
    group by client_id, date_trunc('month', transaction_date)::date

),

final as (

    select
        ma.client_id,
        ma.txn_month,
        ma.txn_count,
        ma.total_spend,
        ma.total_debits,
        ma.total_credits,
        ma.distinct_cards_used,
        ma.distinct_merchants,
        ma.error_txn_count,
        ma.last_txn_at,
        u.current_age,
        u.gender,
        u.yearly_income,
        u.credit_score,
        u.num_credit_cards

    from monthly_agg as ma
    left join users as u
        on ma.client_id = u.client_id

)

select * from final
