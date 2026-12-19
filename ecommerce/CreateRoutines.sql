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
