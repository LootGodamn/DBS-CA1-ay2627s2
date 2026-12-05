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
