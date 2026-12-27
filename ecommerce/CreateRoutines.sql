-- ============================================
-- FUNCTIONS & STORED PROCEDURES
-- (run after CreateDbTable.sql, safe to run again)
-- ============================================

-- create_review: a member reviews a product they received
-- example: CALL create_review(2, 1, 5, 'Keeps my water cold all day');
CREATE OR REPLACE PROCEDURE public.create_review(
    p_member_id INTEGER,
    p_product_id INTEGER,
    p_rating INTEGER,
    p_review_text TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    -- 1. the member and product must exist
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist';
    END IF;

    IF NOT EXISTS (SELECT 1 FROM public.product WHERE id = p_product_id) THEN
        RAISE EXCEPTION 'Product does not exist';
    END IF;

    -- 2. the rating and text must be valid
    -- NULL is checked separately because NULL NOT BETWEEN 1 AND 5 gives NULL, not TRUE
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5';
    END IF;

    IF p_review_text IS NULL OR TRIM(E' \n\r\t' FROM p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be blank';
    END IF;

    IF LENGTH(p_review_text) > 500 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 500 characters';
    END IF;

    -- 3. the member must have a COMPLETED order containing this product
    IF NOT EXISTS (
        SELECT 1
        FROM public.sale_order so
        JOIN public.sale_order_item soi ON soi.sale_order_id = so.id
        WHERE so.member_id = p_member_id
          AND soi.product_id = p_product_id
          AND so.status = 'COMPLETED'
    ) THEN
        RAISE EXCEPTION 'You can only review products from your completed orders';
    END IF;

    -- 4. one review per member per product
    IF EXISTS (
        SELECT 1
        FROM public.review
        WHERE member_id = p_member_id
          AND product_id = p_product_id
    ) THEN
        RAISE EXCEPTION 'You have already reviewed this product, please update your existing review instead';
    END IF;

    -- 5. everything passed, created_at and updated_at use their defaults
    INSERT INTO public.review (member_id, product_id, rating, review_text)
    VALUES (p_member_id, p_product_id, p_rating, p_review_text);
END;
$$;

-- update_review: a member changes the rating and text of their own review
-- example: CALL update_review(2, 1, 4, 'Still good after a month');
CREATE OR REPLACE PROCEDURE public.update_review(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_rating INTEGER,
    p_review_text TEXT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
BEGIN
    -- 1. the review must exist
    SELECT member_id INTO v_owner_id
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist';
    END IF;

    -- 2. the member must own it
    -- IS DISTINCT FROM is used because <> gives NULL when p_member_id is NULL, which would skip this check
    IF v_owner_id IS DISTINCT FROM p_member_id THEN
        RAISE EXCEPTION 'You can only update your own reviews';
    END IF;

    -- 3. the new rating and text must be valid, same rules as create_review
    IF p_rating IS NULL OR p_rating NOT BETWEEN 1 AND 5 THEN
        RAISE EXCEPTION 'Rating must be between 1 and 5';
    END IF;

    IF p_review_text IS NULL OR TRIM(E' \n\r\t' FROM p_review_text) = '' THEN
        RAISE EXCEPTION 'Review text cannot be blank';
    END IF;

    IF LENGTH(p_review_text) > 500 THEN
        RAISE EXCEPTION 'Review text cannot be longer than 500 characters';
    END IF;

    -- 4. everything passed, created_at stays the same
    UPDATE public.review
    SET rating = p_rating,
        review_text = p_review_text,
        updated_at = NOW()
    WHERE id = p_review_id;
END;
$$;

-- delete_review: a member deletes their own review and all comments on it
-- example: CALL delete_review(2, 1);
CREATE OR REPLACE PROCEDURE public.delete_review(
    p_member_id INTEGER,
    p_review_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
BEGIN
    -- 1. the review must exist
    SELECT member_id INTO v_owner_id
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist';
    END IF;

    -- 2. the member must own it
    IF v_owner_id IS DISTINCT FROM p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own reviews';
    END IF;

    -- 3. its comments and their replies are deleted too, by ON DELETE CASCADE on fk_comment_review
    DELETE FROM public.review
    WHERE id = p_review_id;
END;
$$;

-- get_reviews: all reviews written by a member, latest updated first
-- example: SELECT * FROM get_reviews(2);
CREATE OR REPLACE FUNCTION public.get_reviews(
    p_member_id INTEGER
)
RETURNS TABLE (
    review_id INTEGER,
    product_id INTEGER,
    product_name CHARACTER VARYING,
    rating INTEGER,
    review_text TEXT,
    created_at TEXT,
    updated_at TEXT
)
LANGUAGE plpgsql
AS $$
BEGIN
    IF NOT EXISTS (SELECT 1 FROM public.member m WHERE m.id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist';
    END IF;

    -- a member with no reviews gets 0 rows, which is not an error
    RETURN QUERY
    SELECT r.id,
           r.product_id,
           p.name,
           r.rating,
           r.review_text,
           TO_CHAR(r.created_at, 'DD Mon YYYY, HH12:MI AM'),
           TO_CHAR(r.updated_at, 'DD Mon YYYY, HH12:MI AM')
    FROM public.review r
    JOIN public.product p ON p.id = r.product_id
    WHERE r.member_id = p_member_id
    ORDER BY r.updated_at DESC, r.id DESC;
END;
$$;

-- is_comment_locked: TRUE if this comment, or any comment above it in the thread, is deleted
-- used by create_comment and get_comments, because nobody can reply under a deleted comment
CREATE OR REPLACE FUNCTION public.is_comment_locked(
    p_comment_id INTEGER
)
RETURNS BOOLEAN
LANGUAGE sql
AS $$
    -- start at the comment, then keep moving up to its parent until the top
    WITH RECURSIVE ancestors AS (
        SELECT c.parent_comment_id, c.deleted_at
        FROM public.comment c
        WHERE c.id = p_comment_id

        UNION ALL

        SELECT c.parent_comment_id, c.deleted_at
        FROM public.comment c
        JOIN ancestors a ON c.id = a.parent_comment_id
    )
    SELECT EXISTS (SELECT 1 FROM ancestors WHERE deleted_at IS NOT NULL);
$$;

-- create_comment: a member comments on a review, or replies to a comment on it
-- example (top-level): CALL create_comment(3, 1, 'Does it leak?');
-- example (reply):     CALL create_comment(2, 1, 'Not so far', 5);
CREATE OR REPLACE PROCEDURE public.create_comment(
    p_member_id INTEGER,
    p_review_id INTEGER,
    p_comment_text TEXT,
    p_parent_comment_id INTEGER DEFAULT NULL
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_review_author_id INTEGER;
    v_parent_review_id INTEGER;
    v_parent_member_id INTEGER;
BEGIN
    -- 1. the member and review must exist
    IF NOT EXISTS (SELECT 1 FROM public.member WHERE id = p_member_id) THEN
        RAISE EXCEPTION 'Member does not exist';
    END IF;

    SELECT member_id INTO v_review_author_id
    FROM public.review
    WHERE id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist';
    END IF;

    -- 2. the text must be valid
    IF p_comment_text IS NULL OR TRIM(E' \n\r\t' FROM p_comment_text) = '' THEN
        RAISE EXCEPTION 'Comment text cannot be blank';
    END IF;

    IF LENGTH(p_comment_text) > 500 THEN
        RAISE EXCEPTION 'Comment text cannot be longer than 500 characters';
    END IF;

    IF p_parent_comment_id IS NULL THEN
        -- 3a. top-level comment: anyone except the review's author
        IF p_member_id = v_review_author_id THEN
            RAISE EXCEPTION 'You cannot start a comment on your own review, but you can reply to other members';
        END IF;
    ELSE
        -- 3b. reply: the parent must exist on the same review
        -- FOR SHARE stops the parent from being deleted until this reply is saved
        SELECT review_id, member_id INTO v_parent_review_id, v_parent_member_id
        FROM public.comment
        WHERE id = p_parent_comment_id
        FOR SHARE;

        IF NOT FOUND THEN
            RAISE EXCEPTION 'The comment you are replying to does not exist';
        END IF;

        IF v_parent_review_id <> p_review_id THEN
            RAISE EXCEPTION 'The comment you are replying to is on a different review';
        END IF;

        IF public.is_comment_locked(p_parent_comment_id) THEN
            RAISE EXCEPTION 'You cannot reply to a deleted comment or to anything under it';
        END IF;

        -- the review's author may only reply to other members, not to themselves
        IF p_member_id = v_review_author_id AND p_member_id = v_parent_member_id THEN
            RAISE EXCEPTION 'On your own review, you can only reply to comments made by other members';
        END IF;
    END IF;

    -- 4. everything passed
    INSERT INTO public.comment (review_id, member_id, parent_comment_id, comment_text)
    VALUES (p_review_id, p_member_id, p_parent_comment_id, p_comment_text);
END;
$$;

-- delete_comment: a member deletes their own comment
-- a comment with replies stays as "[deleted]", so other members' replies are not lost
-- example: CALL delete_comment(3, 5);
CREATE OR REPLACE PROCEDURE public.delete_comment(
    p_member_id INTEGER,
    p_comment_id INTEGER
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_owner_id INTEGER;
    v_parent_id INTEGER;
BEGIN
    -- 1. the comment must exist and not be deleted already
    -- FOR UPDATE stops new replies from being added until this delete is finished
    SELECT member_id, parent_comment_id INTO v_owner_id, v_parent_id
    FROM public.comment
    WHERE id = p_comment_id
      AND deleted_at IS NULL
    FOR UPDATE;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Comment does not exist';
    END IF;

    -- 2. the member must own it
    IF v_owner_id IS DISTINCT FROM p_member_id THEN
        RAISE EXCEPTION 'You can only delete your own comments';
    END IF;

    -- 3a. it has replies: keep the row and mark it as deleted
    IF EXISTS (SELECT 1 FROM public.comment WHERE parent_comment_id = p_comment_id) THEN
        UPDATE public.comment
        SET deleted_at = NOW()
        WHERE id = p_comment_id;
        RETURN;
    END IF;

    -- 3b. it has no replies: delete the row
    DELETE FROM public.comment
    WHERE id = p_comment_id;

    -- 4. move up the thread, removing each "[deleted]" comment that has no replies left
    WHILE v_parent_id IS NOT NULL LOOP
        DELETE FROM public.comment c
        WHERE c.id = v_parent_id
          AND c.deleted_at IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM public.comment r WHERE r.parent_comment_id = c.id)
        RETURNING c.parent_comment_id INTO v_parent_id;

        EXIT WHEN NOT FOUND;
    END LOOP;
END;
$$;

-- get_comments: the comments on a review as flat rows, in thread order, each with its depth
-- shows 5 levels (depth 0 to 4). has_more_replies is TRUE where the thread goes deeper,
-- call the function again with that comment as p_start_comment_id to continue it
-- p_member_id is the member viewing the page, used for can_reply and can_delete
-- example (all):             SELECT * FROM get_comments(1);
-- example (page 2):          SELECT * FROM get_comments(1, 3, NULL, 10, 10);
-- example (continue thread): SELECT * FROM get_comments(1, 3, 5);
CREATE OR REPLACE FUNCTION public.get_comments(
    p_review_id INTEGER,
    p_member_id INTEGER DEFAULT NULL,
    p_start_comment_id INTEGER DEFAULT NULL,
    p_limit INTEGER DEFAULT NULL,
    p_offset INTEGER DEFAULT 0
)
RETURNS TABLE (
    comment_id INTEGER,
    parent_comment_id INTEGER,
    depth INTEGER,
    username CHARACTER VARYING,
    comment_text TEXT,
    created_at TEXT,
    is_deleted BOOLEAN,
    can_reply BOOLEAN,
    can_delete BOOLEAN,
    has_more_replies BOOLEAN,
    total_threads BIGINT
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_max_depth CONSTANT INTEGER := 4;
    v_review_author_id INTEGER;
BEGIN
    SELECT r.member_id INTO v_review_author_id
    FROM public.review r
    WHERE r.id = p_review_id;

    IF NOT FOUND THEN
        RAISE EXCEPTION 'Review does not exist';
    END IF;

    IF p_start_comment_id IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.comment c
        WHERE c.id = p_start_comment_id AND c.review_id = p_review_id
    ) THEN
        RAISE EXCEPTION 'Comment does not exist on this review';
    END IF;

    IF p_limit < 1 OR p_offset < 0 THEN
        RAISE EXCEPTION 'Page size must be at least 1 and the offset cannot be negative';
    END IF;

    RETURN QUERY
    WITH RECURSIVE
    -- the comments this page starts from: one page of top-level comments, or the thread to continue
    -- only these are counted by LIMIT, so replies always stay with their parent
    starting_comments AS (
        SELECT c.id
        FROM public.comment c
        WHERE c.review_id = p_review_id
          AND ((p_start_comment_id IS NULL AND c.parent_comment_id IS NULL)
               OR c.id = p_start_comment_id)
        ORDER BY c.id
        LIMIT p_limit OFFSET p_offset
    ),
    thread AS (
        -- first step: the starting comments
        SELECT c.id, c.parent_comment_id AS parent_id, c.member_id, c.comment_text AS body,
               c.created_at AS posted_at, c.deleted_at,
               0 AS level,
               ARRAY[c.id] AS path,
               public.is_comment_locked(c.id) AS locked
        FROM public.comment c
        JOIN starting_comments s ON s.id = c.id

        UNION ALL

        -- repeated step: the replies to the comments found in the step before
        SELECT c.id, c.parent_comment_id, c.member_id, c.comment_text,
               c.created_at, c.deleted_at,
               t.level + 1,
               t.path || c.id,
               t.locked OR c.deleted_at IS NOT NULL
        FROM public.comment c
        JOIN thread t ON c.parent_comment_id = t.id
        WHERE t.level < v_max_depth
    )
    SELECT t.id,
           t.parent_id,
           t.level,
           CASE WHEN t.deleted_at IS NULL THEN m.username ELSE '[deleted]' END,
           CASE WHEN t.deleted_at IS NULL THEN t.body ELSE '[deleted]' END,
           TO_CHAR(t.posted_at, 'DD Mon YYYY, HH12:MI AM'),
           t.deleted_at IS NOT NULL,
           -- same rules as create_comment and delete_comment, so the page knows which buttons to show
           p_member_id IS NOT NULL
               AND NOT t.locked
               AND NOT (p_member_id = v_review_author_id AND p_member_id = t.member_id),
           p_member_id IS NOT NULL
               AND t.deleted_at IS NULL
               AND p_member_id = t.member_id,
           t.level = v_max_depth
               AND EXISTS (SELECT 1 FROM public.comment r WHERE r.parent_comment_id = t.id),
           (SELECT COUNT(*) FROM public.comment x
            WHERE x.review_id = p_review_id AND x.parent_comment_id IS NULL)
    FROM thread t
    JOIN public.member m ON m.id = t.member_id
    -- path lists the ids from the starting comment down, e.g. {1,4,9}, so each reply sorts under its parent
    ORDER BY t.path;
END;
$$;

-- get_sale_order_summary: the admin dashboard's data. Joins, filters, groups, sorts, totals and pages in one call
-- p_group_by: order_line (default), product, product_type, age_group, gender, member, month
-- p_sort_by:  order_date (default), total_amount, quantity, name, for any grouping
--             customer_name, status for order lines only, order_count, average_order_value for groups only
-- a filter left as NULL is not applied
-- revenue, units sold and average order value count COMPLETED orders only
-- the total_ columns cover every matching row, not just the current page, and are the same on every row
-- if nothing matches the dates, it returns the p_months up to the latest order matching the other filters,
-- and notice says so (notice is NULL when the chosen dates were used)
-- example (order lines):  SELECT * FROM get_sale_order_summary('order_line', '2025-01-01', '2025-04-30');
-- example (combination):  SELECT * FROM get_sale_order_summary('product', '2025-01-01', '2025-04-30',
--                             p_gender => 'F', p_age_group => '25-34', p_sort_by => 'total_amount', p_limit => 20);
CREATE OR REPLACE FUNCTION public.get_sale_order_summary(
    p_group_by TEXT DEFAULT 'order_line',
    p_start_date DATE DEFAULT NULL,
    p_end_date DATE DEFAULT NULL,
    p_product_type TEXT DEFAULT NULL,
    p_gender TEXT DEFAULT NULL,
    p_age_group TEXT DEFAULT NULL,
    p_status TEXT DEFAULT NULL,
    p_sort_by TEXT DEFAULT 'order_date',
    p_limit INTEGER DEFAULT NULL,
    p_offset INTEGER DEFAULT 0,
    p_months INTEGER DEFAULT 6
)
RETURNS TABLE (
    -- filled in for order lines only
    order_id INTEGER,
    order_date TEXT,
    customer_name CHARACTER VARYING,
    gender CHARACTER,
    age_group TEXT,
    product_name CHARACTER VARYING,
    product_type CHARACTER VARYING,
    quantity NUMERIC,
    unit_price NUMERIC,
    total_amount NUMERIC,
    status CHARACTER VARYING,
    -- filled in for groups only
    group_name TEXT,
    order_count BIGINT,
    customer_count BIGINT,
    units_sold NUMERIC,
    revenue NUMERIC,
    average_order_value NUMERIC,
    latest_order TEXT,
    -- the same on every row
    notice TEXT,
    period_start TEXT,
    period_end TEXT,
    total_rows BIGINT,
    total_orders BIGINT,
    total_customers BIGINT,
    total_revenue NUMERIC,
    total_average_order_value NUMERIC
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_is_line BOOLEAN;
BEGIN
    -- 1. the app sends an empty choice as NULL, so go back to the defaults
    p_group_by := COALESCE(p_group_by, 'order_line');
    p_sort_by := COALESCE(p_sort_by, 'order_date');
    p_offset := COALESCE(p_offset, 0);
    p_months := COALESCE(p_months, 6);
    v_is_line := p_group_by = 'order_line';

    -- 2. every choice must be one we know. A NULL filter gives NULL here, not TRUE, so it passes
    IF p_group_by NOT IN ('order_line', 'product', 'product_type', 'age_group', 'gender', 'member', 'month') THEN
        RAISE EXCEPTION 'Invalid grouping';
    END IF;

    IF p_sort_by NOT IN ('order_date', 'total_amount', 'quantity', 'name')
       AND NOT (v_is_line AND p_sort_by IN ('customer_name', 'status'))
       AND NOT (NOT v_is_line AND p_sort_by IN ('order_count', 'average_order_value')) THEN
        RAISE EXCEPTION 'Invalid sort option for this grouping';
    END IF;

    IF p_gender NOT IN ('M', 'F') THEN
        RAISE EXCEPTION 'Invalid gender';
    END IF;

    IF p_age_group NOT IN ('Under 25', '25-34', '35-44', '45+') THEN
        RAISE EXCEPTION 'Invalid age group';
    END IF;

    IF p_status NOT IN ('COMPLETED', 'PACKING', 'CANCELLED') THEN
        RAISE EXCEPTION 'Invalid order status';
    END IF;

    IF p_product_type IS NOT NULL AND NOT EXISTS (
        SELECT 1 FROM public.product p WHERE p.product_type = p_product_type
    ) THEN
        RAISE EXCEPTION 'Product type does not exist';
    END IF;

    IF p_start_date > p_end_date THEN
        RAISE EXCEPTION 'Start date cannot be after the end date';
    END IF;

    IF p_months NOT BETWEEN 1 AND 120 THEN
        RAISE EXCEPTION 'Number of months must be between 1 and 120';
    END IF;

    IF p_limit < 1 OR p_offset < 0 THEN
        RAISE EXCEPTION 'Page size must be at least 1 and the offset cannot be negative';
    END IF;

    RETURN QUERY
    WITH
    -- 3. join the four tables, one row per order line. Orders with no items drop out here
    lines AS (
        SELECT oi.id AS item_id, o.id AS sale_order_id, o.order_datetime AS ordered_at, o.status AS order_status,
               m.id AS buyer_id, m.username, m.gender AS buyer_gender,
               p.id AS prod_id, p.name AS prod_name, p.product_type AS prod_type, p.unit_price AS price,
               oi.quantity AS qty,
               oi.quantity * p.unit_price AS amount,
               -- the member's age on the day of the order, not today
               CASE
                   WHEN AGE(o.order_datetime, m.dob) < INTERVAL '25 years' THEN 'Under 25'
                   WHEN AGE(o.order_datetime, m.dob) < INTERVAL '35 years' THEN '25-34'
                   WHEN AGE(o.order_datetime, m.dob) < INTERVAL '45 years' THEN '35-44'
                   ELSE '45+'
               END AS buyer_age_group
        FROM public.sale_order_item oi
        JOIN public.sale_order o ON o.id = oi.sale_order_id
        JOIN public.member m ON m.id = o.member_id
        JOIN public.product p ON p.id = oi.product_id
    ),
    -- 4. apply every filter except the dates
    matching AS (
        SELECT l.*
        FROM lines l
        WHERE (p_product_type IS NULL OR l.prod_type = p_product_type)
          AND (p_gender IS NULL OR l.buyer_gender = p_gender)
          AND (p_age_group IS NULL OR l.buyer_age_group = p_age_group)
          AND (p_status IS NULL OR l.order_status = p_status)
    ),
    -- 5. is there anything between the chosen dates? With no dates at all, this stays FALSE
    chosen AS (
        SELECT EXISTS (
            SELECT 1 FROM matching mt
            WHERE (p_start_date IS NOT NULL OR p_end_date IS NOT NULL)
              AND (p_start_date IS NULL OR mt.ordered_at::DATE >= p_start_date)
              AND (p_end_date IS NULL OR mt.ordered_at::DATE <= p_end_date)
        ) AS found
    ),
    -- 6. the dates to use: the chosen ones, or the months up to the latest matching order
    period AS (
        SELECT c.found,
               CASE WHEN c.found THEN COALESCE(p_start_date, MIN(mt.ordered_at)::DATE)
                    ELSE (MAX(mt.ordered_at)::DATE - MAKE_INTERVAL(months => p_months))::DATE
               END AS first_day,
               CASE WHEN c.found THEN COALESCE(p_end_date, MAX(mt.ordered_at)::DATE)
                    ELSE MAX(mt.ordered_at)::DATE
               END AS last_day
        FROM matching mt
        CROSS JOIN chosen c
        GROUP BY c.found
    ),
    in_period AS (
        SELECT mt.*,
               -- which group this line belongs to. An order line is its own group of one
               CASE p_group_by
                   WHEN 'order_line' THEN mt.item_id::TEXT
                   WHEN 'product' THEN mt.prod_id::TEXT
                   WHEN 'product_type' THEN mt.prod_type
                   WHEN 'age_group' THEN mt.buyer_age_group
                   WHEN 'gender' THEN mt.buyer_gender
                   WHEN 'member' THEN mt.buyer_id::TEXT
                   WHEN 'month' THEN TO_CHAR(mt.ordered_at, 'YYYY-MM')
               END AS group_key,
               CASE p_group_by
                   WHEN 'order_line' THEN mt.prod_name
                   WHEN 'product' THEN mt.prod_name
                   WHEN 'product_type' THEN COALESCE(mt.prod_type, 'No type')
                   WHEN 'age_group' THEN mt.buyer_age_group
                   WHEN 'gender' THEN CASE mt.buyer_gender WHEN 'M' THEN 'Male' ELSE 'Female' END
                   WHEN 'member' THEN mt.username
                   WHEN 'month' THEN TO_CHAR(mt.ordered_at, 'Mon YYYY')
               END::TEXT AS label
        FROM matching mt
        JOIN period pd ON mt.ordered_at::DATE BETWEEN pd.first_day AND pd.last_day
    ),
    -- 7. add up each group. COUNT(DISTINCT) because an order with 3 items has 3 lines but is 1 order
    grouped AS (
        SELECT ip.group_key,
               ip.label,
               MIN(ip.item_id) AS first_item_id,
               MAX(ip.ordered_at) AS latest_at,
               COUNT(DISTINCT ip.sale_order_id) AS orders,
               COUNT(DISTINCT ip.buyer_id) AS customers,
               COALESCE(SUM(ip.qty) FILTER (WHERE ip.order_status = 'COMPLETED'), 0) AS units,
               COALESCE(SUM(ip.amount) FILTER (WHERE ip.order_status = 'COMPLETED'), 0) AS earned,
               COUNT(DISTINCT ip.sale_order_id) FILTER (WHERE ip.order_status = 'COMPLETED') AS completed_orders
        FROM in_period ip
        GROUP BY ip.group_key, ip.label
    ),
    -- 8. the same sums over everything, for the stat cards
    -- these can't be added up from the groups: one order can be in two product groups and would count twice
    totals AS (
        SELECT COUNT(DISTINCT ip.sale_order_id) AS orders,
               COUNT(DISTINCT ip.buyer_id) AS customers,
               COALESCE(SUM(ip.amount) FILTER (WHERE ip.order_status = 'COMPLETED'), 0) AS earned,
               COUNT(DISTINCT ip.sale_order_id) FILTER (WHERE ip.order_status = 'COMPLETED') AS completed_orders
        FROM in_period ip
    )
    -- 9. one page of results. The line details are only joined on for order lines, so they are NULL for groups
    SELECT li.sale_order_id,
           TO_CHAR(li.ordered_at, 'DD Mon YYYY'),
           li.username,
           li.buyer_gender,
           li.buyer_age_group,
           li.prod_name,
           li.prod_type,
           li.qty,
           ROUND(li.price, 2),
           ROUND(li.amount, 2),
           li.order_status,
           CASE WHEN NOT v_is_line THEN g.label END,
           CASE WHEN NOT v_is_line THEN g.orders END,
           CASE WHEN NOT v_is_line THEN g.customers END,
           CASE WHEN NOT v_is_line THEN g.units END,
           CASE WHEN NOT v_is_line THEN ROUND(g.earned, 2) END,
           -- NULLIF turns 0 completed orders into NULL, so there is no division by zero
           CASE WHEN NOT v_is_line THEN COALESCE(ROUND(g.earned / NULLIF(g.completed_orders, 0), 2), 0.00) END,
           CASE WHEN NOT v_is_line THEN TO_CHAR(g.latest_at, 'DD Mon YYYY') END,
           CASE
               WHEN pd.found THEN NULL
               WHEN p_start_date IS NULL AND p_end_date IS NULL THEN 'No dates were chosen.'
               ELSE CONCAT('No matching orders',
                           ' from ' || TO_CHAR(p_start_date, 'DD Mon YYYY'),
                           ' up to ' || TO_CHAR(p_end_date, 'DD Mon YYYY'), '.')
           END,
           TO_CHAR(pd.first_day, 'DD Mon YYYY'),
           TO_CHAR(pd.last_day, 'DD Mon YYYY'),
           (SELECT COUNT(*) FROM grouped),
           t.orders,
           t.customers,
           ROUND(t.earned, 2),
           COALESCE(ROUND(t.earned / NULLIF(t.completed_orders, 0), 2), 0.00)
    FROM grouped g
    CROSS JOIN totals t
    CROSS JOIN period pd
    LEFT JOIN in_period li ON v_is_line AND li.item_id = g.first_item_id
    -- each CASE is NULL for every row unless it is the chosen sort, so only one of them has any effect
    ORDER BY
        CASE WHEN p_sort_by = 'order_date' THEN g.latest_at END DESC,
        CASE WHEN p_sort_by = 'total_amount' THEN COALESCE(li.amount, g.earned) END DESC,
        CASE WHEN p_sort_by = 'quantity' THEN COALESCE(li.qty, g.units) END DESC,
        CASE WHEN p_sort_by = 'order_count' THEN g.orders END DESC,
        CASE WHEN p_sort_by = 'average_order_value' THEN g.earned / NULLIF(g.completed_orders, 0) END DESC NULLS LAST,
        CASE WHEN p_sort_by = 'customer_name' THEN li.username END,
        CASE WHEN p_sort_by = 'status' THEN li.order_status END,
        -- months sort by their YYYY-MM key and "Under 25" comes before the other age groups
        CASE WHEN p_sort_by = 'name' THEN
            CASE WHEN p_group_by = 'month' THEN g.group_key
                 WHEN g.label = 'Under 25' THEN '0'
                 ELSE g.label
            END
        END,
        -- ties: newest first, then a fixed order so rows never move between pages
        g.latest_at DESC,
        g.first_item_id
    LIMIT p_limit OFFSET p_offset;
END;
$$;
