const adminModel = require("../models/adminModel");
const { sendDbError } = require("../middleware/dbError");
const { emptyToNull } = require("../utils/emptyToNull");

const getSaleOrderSummary = async (req, res) => {
  const { groupBy, startDate, endDate, productType, gender, ageGroup, status, sortBy, limit, offset, months } = req.query;
  try {
    const rows = await adminModel.getSaleOrderSummary(
      emptyToNull(groupBy), emptyToNull(startDate), emptyToNull(endDate), emptyToNull(productType),
      emptyToNull(gender), emptyToNull(ageGroup), emptyToNull(status), emptyToNull(sortBy),
      emptyToNull(limit), emptyToNull(offset), emptyToNull(months)
    );
    res.json({ success: true, rows });
  } catch (err) {
    sendDbError(err, res);
  }
};

module.exports = { getSaleOrderSummary };
