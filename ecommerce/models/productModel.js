const { query } = require("../config/database");

const getAllProducts = async () => {
  const result = await query("SELECT * FROM public.product ORDER BY id");
  return result.rows;
};

const getProductById = async (id) => {
  const result = await query("SELECT * FROM public.product WHERE id = $1", [id]);
  return result.rows[0];
};

// memberId is the member viewing the page, can_comment is false on their own review
const getProductWithReviews = async (id, memberId) => {
  const product = await query(
    "SELECT p.*, TO_CHAR(p.manufactured_on, 'DD Mon YYYY') AS manufactured_date FROM public.product p WHERE p.id = $1",
    [id]
  );
  const reviews = await query(
    `SELECT r.id, r.rating, r.review_text,
            TO_CHAR(r.updated_at, 'DD Mon YYYY, HH12:MI AM') AS updated_at,
            m.username AS member_username,
            r.member_id <> $2 AS can_comment
     FROM public.review r
     JOIN public.member m ON r.member_id = m.id
     WHERE r.product_id = $1
     ORDER BY r.updated_at DESC`,
    [id, memberId]
  );
  return { product: product.rows[0], reviews: reviews.rows };
};

module.exports = { getAllProducts, getProductById, getProductWithReviews };