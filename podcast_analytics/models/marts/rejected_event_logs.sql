-- Deliberately a pure filter: every flag, count, and summary column here was already
-- computed once in stg_event_logs (see that file for the reasoning behind each one).
-- This file is for audit, keeping the rejection information centralised in a single place rather than duplicated.

select
    event_id,
    event_type,
    user_id,
    episode_id,
    event_timestamp_raw,
    duration,
    {# Writes one is_<reason> column for each name in
       macros/rejection_reasons.sql. Use dbt compile on this SQL file to see the result of SQL query. #}
    {% for reason in rejection_reasons() %}
    is_{{ reason }},
    {% endfor %}
    rejection_reason_count,
    rejection_reason_summary
from {{ ref('stg_event_logs') }}
where is_rejected