{{
    config(
        materialized='table'
    )
}}

/*
  mart_customer_360
  -----------------------------------------------------------------------
  Customer-level rolling summary for the most recent 3 completed months.

  Provides a single row per customer with:
    - lifetime and recent spend / transaction counts
    - most recently used card's last four digits
    - recency: days since last transaction
    - risk indicators: error rate, late-night share (via fraud signals)
    - demographic context from stg_users

  Upstream models:
    - int_user_transaction_summary  : monthly per-user aggregates,
                                      includes last_card_last_four, last_txn_at
    - int_transaction_fraud_signals : fraud signal enrichment per transaction,
                                      includes card_last_four, created_at, is_fraud
*/

with user_monthly as (

    select
        client_id,
        txn_month,
        txn_count,
        total_spend,
        total_debits,
        total_credits,
        distinct_cards_used,
        distinct_merchants,
        error_txn_count,
        last_txn_at,
        last_card_last_four,
        current_age,
        gender,
        yearly_income,
        credit_score,
        num_credit_cards

    from {{ ref('int_user_transaction_summary') }}

),

fraud_signals as (

    select
        client_id,
        transaction_date,
        is_fraud,
        is_late_night,
        created_at

    from {{ ref('int_transaction_fraud_signals') }}

),

-- Lifetime totals per customer
lifetime as (

    select
        client_id,
        sum(txn_count)                                      as lifetime_txn_count,
        sum(total_spend)                                    as lifetime_spend,
        sum(error_txn_count)                                as lifetime_error_count,
        max(last_txn_at)                                    as latest_txn_at,
        min(txn_month)                                      as first_txn_month,
        count(distinct txn_month)                           as active_months

    from user_monthly
    group by client_id

),

-- Most recent 3 months of activity
recent_3m as (

    select
        client_id,
        sum(txn_count)                                      as recent_3m_txn_count,
        sum(total_spend)                                    as recent_3m_spend,
        sum(total_debits)                                   as recent_3m_debits,
        sum(total_credits)                                  as recent_3m_credits,
        max(last_card_last_four)                            as recent_card_last_four

    from user_monthly
    where txn_month >= date_trunc('month', current_date) - interval '3 months'
    group by client_id

),

-- Fraud signal aggregates per customer
customer_fraud_agg as (

    select
        client_id,
        count(*)                                            as total_flagged_txns,
        sum(case when is_fraud then 1 else 0 end)           as confirmed_fraud_count,
        sum(case when is_late_night then 1 else 0 end)      as late_night_count

    from fraud_signals
    group by client_id

),

-- Combine everything
final as (

    select
        l.client_id,
        um.current_age,
        um.gender,
        um.yearly_income,
        um.credit_score,
        um.num_credit_cards,

        -- Lifetime metrics
        l.lifetime_txn_count,
        l.lifetime_spend,
        l.lifetime_error_count,
        l.latest_txn_at,
        l.first_txn_month,
        l.active_months,
        datediff('day', l.latest_txn_at, current_timestamp)
                                                            as days_since_last_txn,

        -- Recent 3-month metrics
        r.recent_3m_txn_count,
        r.recent_3m_spend,
        r.recent_3m_debits,
        r.recent_3m_credits,
        r.recent_card_last_four,

        -- Fraud / risk indicators
        cfa.confirmed_fraud_count,
        cfa.late_night_count,
        round(
            cfa.confirmed_fraud_count::numeric
            / nullif(l.lifetime_txn_count, 0) * 100,
            4
        )                                                   as fraud_rate_pct

    from lifetime as l
    left join recent_3m as r
        on l.client_id = r.client_id
    left join customer_fraud_agg as cfa
        on l.client_id = cfa.client_id
    left join (
        select distinct on (client_id)
            client_id, current_age, gender, yearly_income,
            credit_score, num_credit_cards
        from user_monthly
        order by client_id, txn_month desc
    ) as um
        on l.client_id = um.client_id

)

select * from final
