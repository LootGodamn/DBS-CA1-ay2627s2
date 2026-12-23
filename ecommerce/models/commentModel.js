const { query } = require("../config/database");

const createComment = async (memberId, reviewId, commentText, parentCommentId) => {
  await query("CALL public.create_comment($1, $2, $3, $4)", [memberId, reviewId, commentText, parentCommentId]);
};

const deleteComment = async (memberId, commentId) => {
  await query("CALL public.delete_comment($1, $2)", [memberId, commentId]);
};

const getComments = async (reviewId, memberId, startCommentId, limit, offset) => {
  const result = await query("SELECT * FROM public.get_comments($1, $2, $3, $4, $5)", [
    reviewId, memberId, startCommentId, limit, offset,
  ]);
  return result.rows;
};

module.exports = { createComment, deleteComment, getComments };
