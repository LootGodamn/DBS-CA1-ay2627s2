const express = require("express");
const router = express.Router();
const adminController = require("../controllers/adminController");
const { verifyToken, verifyAdmin } = require("../middleware/auth");

// verifyToken must run first, it works out who is logged in and verifyAdmin checks their role
router.get("/dashboard/salesOrderSummary", verifyToken, verifyAdmin, adminController.getSaleOrderSummary);

module.exports = router;
