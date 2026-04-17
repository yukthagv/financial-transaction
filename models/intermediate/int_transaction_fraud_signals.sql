{{
    config(
        materialized='table'
    )
}}

/*
  int_transaction_fraud_signals
  -----------------------------------------------------------------------
  Enriches each labeled transaction with fraud-relevant signals derived
  from transaction metadata.

  Signals computed:
    - is_late_night      : transaction occurred between 00:00 and 05:00
    - hours_since_prev   : hours elapsed since the same card's last transaction

  Note: is_high_frequency_ip and ip_daily_txn_count signals have been
  removed following the drop of ip_address from stg_transactions.

  Upstream models:
    - stg_transactions   : transaction records including transaction_at
    - stg_fraud_labels   : ground-truth fraud flags per transaction_id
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

fraud_labels as (

    select
        transaction_id,
        is_fraud

    from {{ ref('stg_fraud_labels') }}

),

-- Flag transactions that occurred in the late-night window (midnight–5 am)
with_time_signals as (

    select
        t.*,
        case
            when extract(hour from t.transaction_at) between 0 and 4 then true
            else false
        end                                                     as is_late_night,

        -- Hours since the previous transaction on the same card
        coalesce(
            datediff(
                'hour',
                lag(t.transaction_at) over (
                    partition by t.card_id
                    order by t.transaction_at
                ),
                t.transaction_at
            ),
            -1
        )                                                       as hours_since_prev_txn

    from transactions as t

),

-- Join everything together
final as (

    select
        t.transaction_id,
        t.transaction_at,
        t.transaction_date,
        t.client_id,
        t.card_id,
        t.amount,
        t.transaction_direction,
        t.merchant_id,
        t.has_error,
        t.is_late_night,
        t.hours_since_prev_txn,
        coalesce(fl.is_fraud, false)                            as is_fraud

    from with_time_signals as t
    left join fraud_labels as fl
        on t.transaction_id = fl.transaction_id

)

select * from final
