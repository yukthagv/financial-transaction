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
    - is_repeat_ip       : same ip_address appears on 3+ transactions
                           within a 24-hour window (self-join approximation)
    - hours_since_prev   : hours elapsed since the same card's last transaction

  Upstream models:
    - stg_transactions   : transaction records including created_at, ip_address, card_last_four
    - stg_fraud_labels   : ground-truth fraud flags per transaction_id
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
            when extract(hour from t.created_at) between 0 and 4 then true
            else false
        end                                                     as is_late_night,

        -- Hours since the previous transaction on the same card
        coalesce(
            datediff(
                'hour',
                lag(t.created_at) over (
                    partition by t.card_id
                    order by t.created_at
                ),
                t.created_at
            ),
            -1
        )                                                       as hours_since_prev_txn

    from transactions as t

),

-- Count how many times each ip_address appears on the same calendar day
ip_daily_counts as (

    select
        ip_address,
        transaction_date,
        count(transaction_id)                                   as ip_daily_txn_count

    from transactions
    group by ip_address, transaction_date

),

-- Join everything together
final as (

    select
        t.transaction_id,
        t.created_at,
        t.transaction_date,
        t.client_id,
        t.card_id,
        t.card_last_four,
        t.ip_address,
        t.amount,
        t.transaction_direction,
        t.merchant_id,
        t.has_error,
        t.is_late_night,
        t.hours_since_prev_txn,
        ipc.ip_daily_txn_count,
        case
            when ipc.ip_daily_txn_count >= 3 then true
            else false
        end                                                     as is_high_frequency_ip,
        coalesce(fl.is_fraud, false)                            as is_fraud

    from with_time_signals as t
    left join ip_daily_counts as ipc
        on  t.ip_address      = ipc.ip_address
        and t.transaction_date = ipc.transaction_date
    left join fraud_labels as fl
        on t.transaction_id = fl.transaction_id

)

select * from final
