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
