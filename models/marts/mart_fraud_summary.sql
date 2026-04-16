{{
    config(
        materialized='table'
    )
}}

/*
  mart_fraud_summary
  -----------------------------------------------------------------------
  Daily fraud signal summary for operational monitoring dashboards.

  Aggregates fraud-labelled transactions with risk signals:
    - volume and share of high-frequency IP transactions
    - late-night transaction rates
    - fraud rate by card-last-four suffix bucket
    - error co-occurrence with fraud

  Upstream models:
    - int_transaction_fraud_signals : enriched transaction + fraud flags,
                                      includes created_at, ip_address, card_last_four
*/

with fraud_signals as (

    select
        transaction_id,
        created_at,
        transaction_date,
        client_id,
        card_last_four,
        ip_address,
        amount,
        has_error,
        is_late_night,
        hours_since_prev_txn,
        ip_daily_txn_count,
        is_high_frequency_ip,
        is_fraud

    from {{ ref('int_transaction_fraud_signals') }}

),

daily_summary as (

    select
        transaction_date,
        count(transaction_id)                                   as total_transactions,
        sum(case when is_fraud then 1 else 0 end)               as fraud_count,
        round(
            sum(case when is_fraud then 1 else 0 end)::numeric
            / nullif(count(transaction_id), 0) * 100,
            2
        )                                                       as fraud_rate_pct,

        sum(case when is_high_frequency_ip then 1 else 0 end)   as high_freq_ip_txn_count,
        round(
            sum(case when is_high_frequency_ip then 1 else 0 end)::numeric
            / nullif(count(transaction_id), 0) * 100,
            2
        )                                                       as high_freq_ip_rate_pct,

        sum(case when is_late_night then 1 else 0 end)          as late_night_txn_count,
        round(
            sum(case when is_late_night then 1 else 0 end)::numeric
            / nullif(count(transaction_id), 0) * 100,
            2
        )                                                       as late_night_rate_pct,

        sum(case when is_fraud and is_late_night then 1 else 0 end)
                                                                as fraud_and_late_night_count,

        sum(case when is_fraud and is_high_frequency_ip then 1 else 0 end)
                                                                as fraud_and_high_freq_ip_count,

        sum(case when is_fraud and has_error then 1 else 0 end) as fraud_with_error_count,

        count(distinct ip_address)                              as distinct_ips,
        count(distinct client_id)                               as distinct_clients,

        -- Earliest and latest fraud transaction timestamps on the day
        min(case when is_fraud then created_at end)             as first_fraud_at,
        max(case when is_fraud then created_at end)             as last_fraud_at

    from fraud_signals
    group by transaction_date

)

select
    transaction_date,
    total_transactions,
    fraud_count,
    fraud_rate_pct,
    high_freq_ip_txn_count,
    high_freq_ip_rate_pct,
    late_night_txn_count,
    late_night_rate_pct,
    fraud_and_late_night_count,
    fraud_and_high_freq_ip_count,
    fraud_with_error_count,
    distinct_ips,
    distinct_clients,
    first_fraud_at,
    last_fraud_at

from daily_summary
order by transaction_date
