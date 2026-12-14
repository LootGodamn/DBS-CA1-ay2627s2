const reviewModel = require("../models/reviewModel");
const { sendDbError } = require("../middleware/dbError");

// an empty form field is sent to the database as NULL, so the procedure can raise its own message
const emptyToNull = (value) => (value === undefined || value === "" ? null : value);

// the member id always comes from the login token (req.user), never from the request body

const createReview = async (req, res) => {
  const { productId, rating, reviewText } = req.body;
  try {
    await reviewModel.createReview(req.user.id, emptyToNull(productId), emptyToNull(rating), emptyToNull(reviewText));
    res.status(201).json({ success: true, message: "Review created." });
  } catch (err) {
    sendDbError(err, res);
  }
};

const updateReview = async (req, res) => {
  const { reviewId, rating, reviewText } = req.body;
  try {
    await reviewModel.updateReview(req.user.id, emptyToNull(reviewId), emptyToNull(rating), emptyToNull(reviewText));
    res.json({ success: true, message: "Review updated." });
  } catch (err) {
    sendDbError(err, res);
  }
};

const deleteReview = async (req, res) => {
  const { reviewId } = req.body;
  try {
    await reviewModel.deleteReview(req.user.id, emptyToNull(reviewId));
    res.json({ success: true, message: "Review deleted." });
  } catch (err) {
    sendDbError(err, res);
  }
};

const getReviews = async (req, res) => {
  try {
    const reviews = await reviewModel.getReviews(req.user.id);
    res.json({ success: true, reviews });
  } catch (err) {
    sendDbError(err, res);
  }
};

module.exports = { createReview, updateReview, deleteReview, getReviews };
