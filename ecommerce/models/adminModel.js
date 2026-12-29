const { query } = require("../config/database");

const getSaleOrderSummary = async (groupBy, startDate, endDate, productType, gender, ageGroup, status, sortBy, limit, offset, months) => {
  const result = await query(
    "SELECT * FROM public.get_sale_order_summary($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)",
    [groupBy, startDate, endDate, productType, gender, ageGroup, status, sortBy, limit, offset, months]
  );
  return result.rows;
};

module.exports = { getSaleOrderSummary };
