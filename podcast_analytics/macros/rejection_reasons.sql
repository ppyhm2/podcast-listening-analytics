{#
    The rejection reason names, held in one place.
    Each name needs a matching is_<name> flag in stg_event_logs.
    The order here sets the column order in rejected_event_logs.
#}
{% macro rejection_reasons() %}
    {{ return([
        'missing_event_type',
        'missing_user_id',
        'missing_episode_id',
        'missing_timestamp',
        'malformed_timestamp',
        'missing_duration'
    ]) }}
{% endmacro %}