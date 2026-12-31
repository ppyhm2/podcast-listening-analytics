with source as (

    select
        event_type,
        user_id,
        episode_id,
        "timestamp" as event_timestamp_raw,
        duration
    from {{ ref('event_logs') }}

    -- we use ref instead of source since we're using seeds instead of a table on a database

),

flagged as (

    select
        -- Hashed on the raw, unprocessed values, before try_cast runs on the
        -- timestamp. The reason is because a row's identity shouldn't depend on whether it happened to
        -- parse successfully — two rows with identical raw content always get the
        -- same event_id regardless of what downstream cleaning does to them.
        -- On the seed files, event_logs has no natural key of its own, unlike users/episodes.
        -- try_cast() is used since we have 'malformed-date' in the timestamp and a normal cast()
        -- would throw an error; in these cases we want to have it set up null instead or erroring.
        -- Where we know there are data issues e.g. non-standard data types present, we use try_cast()
        -- otherwise we use regular cast()
        {{ dbt_utils.generate_surrogate_key(['event_type', 'user_id', 'episode_id', 'event_timestamp_raw', 'duration']) }} as event_id,
        event_type,
        user_id,
        episode_id,
        event_timestamp_raw,
        try_cast(event_timestamp_raw as timestamp) as event_datetime,
        duration,
        (event_type is null) as is_missing_event_type,
        (user_id is null) as is_missing_user_id,
        (episode_id is null) as is_missing_episode_id,
        (event_timestamp_raw is null) as is_missing_timestamp,
        (event_timestamp_raw is not null and try_cast(event_timestamp_raw as timestamp) is null) as is_malformed_timestamp,
        coalesce(event_type in ('play', 'complete') and duration is null, false) as is_missing_duration
    from source

)

select
    *,

    -- A row is rejected if any of the checks above (the columns starting
    -- "is_") is true. The names of those checks are kept as a list in
    -- macros/rejection_reasons.sql, and the loop below builds:
    --     is_missing_event_type or is_missing_user_id or ... and so on
    -- To add a check, define its is_ column above and add its name to the list.

    (
    {% for reason in rejection_reasons() %}
    is_{{ reason }} {% if not loop.last %} or {% endif %}
    {% endfor %}
    ) as is_rejected,

    -- How many checks a row failed, not just whether any did. The loop adds 1
    -- for each name in the macro's list whose is_ column is true. 134 rows
    -- fail two checks at once (e.g. blank user_id AND a malformed timestamp),
    -- which a single reason label would hide.
    (
    {% for reason in rejection_reasons() %}
    case when is_{{ reason }} then 1 else 0 end {% if not loop.last %} + {% endif %}
    {% endfor %}
    ) as rejection_reason_count,

    -- The failed check names as readable text, in the order of the macro's
    -- list, e.g. "missing_user_id, missing_timestamp". A check that passes
    -- gives null, which concat_ws skips. It is built from the same flags as
    -- the columns above, so they can't disagree. Query the flags when
    -- filtering; use this text when reading the table by eye.
    concat_ws(', ',
    {% for reason in rejection_reasons() %}
    case when is_{{ reason }} then '{{ reason }}' end {% if not loop.last %},{% endif %}
    {% endfor %}
    ) as rejection_reason_summary
from flagged

-- Two raw rows can be identical in every field (same user, episode, event type,
-- timestamp to the second, and no duration on pause/seek/download). Hashing
-- content means they collapse to one event_id, so they are genuinely
-- indistinguishable rather than merely similar. Keeping one is the only
-- defensible choice here; the real fix is upstream, where the source system
-- should emit its own event identifier rather than identity being derived
-- from content.
-- The ordering is arbitrary by design: the rows within a partition are identical in
-- every column, so there is nothing to prefer between them.
qualify row_number() over (partition by event_id order by event_id) = 1