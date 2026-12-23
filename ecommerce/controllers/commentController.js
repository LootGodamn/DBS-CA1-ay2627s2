const commentModel = require("../models/commentModel");
const { sendDbError } = require("../middleware/dbError");
const { emptyToNull } = require("../utils/emptyToNull");

// the member id always comes from the login token (req.user), never from the request

const createComment = async (req, res) => {
  const { reviewId, commentText, parentCommentId } = req.body;
  try {
    await commentModel.createComment(
      req.user.id, emptyToNull(reviewId), emptyToNull(commentText), emptyToNull(parentCommentId)
    );
    res.status(201).json({ success: true, message: "Comment posted." });
  } catch (err) {
    sendDbError(err, res);
  }
};

const deleteComment = async (req, res) => {
  const { commentId } = req.body;
  try {
    await commentModel.deleteComment(req.user.id, emptyToNull(commentId));
    res.json({ success: true, message: "Comment deleted." });
  } catch (err) {
    sendDbError(err, res);
  }
};

const getComments = async (req, res) => {
  const { reviewId, startCommentId, limit, offset } = req.query;
  try {
    const comments = await commentModel.getComments(
      emptyToNull(reviewId), req.user.id, emptyToNull(startCommentId), emptyToNull(limit), emptyToNull(offset)
    );
    res.json({ success: true, comments });
  } catch (err) {
    sendDbError(err, res);
  }
};

module.exports = { createComment, deleteComment, getComments };
