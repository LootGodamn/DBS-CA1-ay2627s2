-- ============================================
-- CREATE DATABASE (run separately in psql)
-- ============================================
-- CREATE DATABASE ecommerce;

-- ============================================
-- DROP EXISTING TABLES (for clean setup)
-- ============================================

DROP TABLE IF EXISTS public.comment CASCADE;
DROP TABLE IF EXISTS public.review CASCADE;
DROP TABLE IF EXISTS public.sale_order_item CASCADE;
DROP TABLE IF EXISTS public.sale_order CASCADE;
DROP TABLE IF EXISTS public.member CASCADE;
DROP TABLE IF EXISTS public.member_role CASCADE;
DROP TABLE IF EXISTS public.product CASCADE;

-- ============================================
-- CREATE TABLES (Pre-existing schema)
-- ============================================

CREATE TABLE public.member_role (
    id SERIAL PRIMARY KEY,
    name CHARACTER VARYING(25)
);

CREATE TABLE public.member (
    id SERIAL PRIMARY KEY,
    username CHARACTER VARYING(50) NOT NULL UNIQUE,
    email CHARACTER VARYING(50) NOT NULL UNIQUE,
    dob DATE NOT NULL,
    password CHARACTER VARYING(255) NOT NULL,
    role INTEGER NOT NULL,
    gender CHARACTER(1) NOT NULL,
    CONSTRAINT fk_member_role_id FOREIGN KEY (role) REFERENCES public.member_role(id)
);

CREATE TABLE public.product (
    id SERIAL PRIMARY KEY,
    name CHARACTER VARYING(255),
    description TEXT,
    unit_price NUMERIC NOT NULL,
    stock_quantity NUMERIC DEFAULT 0 NOT NULL,
    country CHARACTER VARYING(100),
    product_type CHARACTER VARYING(50),
    image_url CHARACTER VARYING(255) DEFAULT '/images/product.png',
    manufactured_on TIMESTAMP WITHOUT TIME ZONE
);

CREATE TABLE public.sale_order (
    id SERIAL PRIMARY KEY,
    member_id INTEGER,
    order_datetime TIMESTAMP WITHOUT TIME ZONE NOT NULL,
    status CHARACTER VARYING(10),
    CONSTRAINT fk_sale_order_member FOREIGN KEY (member_id) REFERENCES public.member(id)
);

CREATE TABLE public.sale_order_item (
    id SERIAL PRIMARY KEY,
    sale_order_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    quantity NUMERIC NOT NULL,
    CONSTRAINT fk_sale_order_item_sale_order FOREIGN KEY (sale_order_id) REFERENCES public.sale_order(id),
    CONSTRAINT fk_sale_order_item_product FOREIGN KEY (product_id) REFERENCES public.product(id)
);


-- ============================================
-- NEW TABLES: Review & Comment
-- (run only this section on an existing database,
--  the DROPs above would wipe the seeded data)
-- ============================================

-- a member's review of a product they bought
CREATE TABLE public.review (
    id SERIAL PRIMARY KEY,
    member_id INTEGER NOT NULL,
    product_id INTEGER NOT NULL,
    rating INTEGER NOT NULL,
    review_text TEXT NOT NULL,
    created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    CONSTRAINT fk_review_member FOREIGN KEY (member_id) REFERENCES public.member(id),
    CONSTRAINT fk_review_product FOREIGN KEY (product_id) REFERENCES public.product(id),
    -- one review per member per product, ordering the same product again does not allow another review
    CONSTRAINT uq_review_member_product UNIQUE (member_id, product_id),
    CONSTRAINT chk_review_rating CHECK (rating BETWEEN 1 AND 5),
    -- blocks empty or whitespace-only reviews (TRIM alone only removes spaces, not line breaks or tabs)
    CONSTRAINT chk_review_text_not_blank CHECK (TRIM(E' \n\r\t' FROM review_text) <> ''),
    CONSTRAINT chk_review_text_length CHECK (LENGTH(review_text) <= 500)
);

-- a comment on a review, or a reply to another comment on the same review
CREATE TABLE public.comment (
    id SERIAL PRIMARY KEY,
    review_id INTEGER NOT NULL,
    member_id INTEGER NOT NULL,
    -- NULL for a top-level comment, otherwise the comment being replied to
    parent_comment_id INTEGER DEFAULT NULL,
    comment_text TEXT NOT NULL,
    created_at TIMESTAMP WITHOUT TIME ZONE NOT NULL DEFAULT NOW(),
    -- set instead of deleting the row when the comment has replies, so the replies under it stay (shown as "[deleted]")
    deleted_at TIMESTAMP WITHOUT TIME ZONE DEFAULT NULL,
    -- deleting a review deletes all of its comments
    CONSTRAINT fk_comment_review FOREIGN KEY (review_id) REFERENCES public.review(id) ON DELETE CASCADE,
    CONSTRAINT fk_comment_member FOREIGN KEY (member_id) REFERENCES public.member(id),
    -- needed as the target of fk_comment_parent below
    CONSTRAINT uq_comment_id_review UNIQUE (id, review_id),
    -- a reply must point to a comment on the SAME review, checked by the database itself
    CONSTRAINT fk_comment_parent FOREIGN KEY (parent_comment_id, review_id)
        REFERENCES public.comment(id, review_id) ON DELETE CASCADE,
    CONSTRAINT chk_comment_not_own_parent CHECK (parent_comment_id <> id),
    CONSTRAINT chk_comment_text_not_blank CHECK (TRIM(E' \n\r\t' FROM comment_text) <> ''),
    CONSTRAINT chk_comment_text_length CHECK (LENGTH(comment_text) <= 500)
);

-- speed up the lookups the app makes most: a product's reviews, a review's comments, a comment's replies
CREATE INDEX idx_review_product ON public.review(product_id);
CREATE INDEX idx_comment_review ON public.comment(review_id);
CREATE INDEX idx_comment_parent ON public.comment(parent_comment_id);
