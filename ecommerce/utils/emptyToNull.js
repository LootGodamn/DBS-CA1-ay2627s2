// an empty form field is sent to the database as NULL, so the routine can raise its own message
const emptyToNull = (value) => (value === undefined || value === "" ? null : value);

module.exports = { emptyToNull };
