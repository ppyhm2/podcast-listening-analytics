{% test column_total_matches_row_count(model, column_name, to, row_filter=none) %}

with model_side as (
    select sum({{column_name}}) as total
    from {{model}}
),
expected_side as (
    select count(*) as total
    from {{to}}
    {% if row_filter %}
    where {{row_filter}}
    {% endif %}
)

select model_side.total as model_total, expected_side.total as expected_total
from model_side
cross join expected_side
where model_side.total is distinct from expected_side.total

{% endtest %}