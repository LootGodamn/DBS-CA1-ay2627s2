// Passes an error from the database on to the user.
// The rules and messages live in the stored procedures and functions, so nothing is validated here.
const sendDbError = (err, res) => {
  // P0001 = RAISE EXCEPTION in one of our own routines, its message is written for the user
  if (err.code === "P0001") {
    return res.status(400).json({ success: false, message: err.message });
  }
  // class 22 = a value PostgreSQL could not read, e.g. "abc" sent as an id
  if (err.code && err.code.startsWith("22")) {
    return res.status(400).json({ success: false, message: "Invalid input." });
  }
  console.error(err);
  res.status(500).json({ success: false, message: "Server error." });
};

module.exports = { sendDbError };
