# HydroMax Shop - ST0525 DBS CA1

An online bottle shop built with Node.js, Express and PostgreSQL.

## Prerequisites

- Node.js
- PostgreSQL (developed on version 18)

## Setup

1. Create a database named `ecommerce`.
2. Run these files on it, in this order:
   1. `ecommerce/CreateDbTable.sql` (this drops and recreates every table)
   2. `ecommerce/SeedData.sql`
   3. `ecommerce/CreateRoutines.sql`
3. Create `ecommerce/.env`:

   ```
   DB_HOST=localhost
   DB_USER=your_username
   DB_PASSWORD=your_password
   DB_NAME=ecommerce
   DB_PORT=5432
   JWT_SECRET=any_long_random_text
   JWT_EXPIRES_IN=1d
   PORT=3000
   NODE_ENV=development
   ```

4. In the `ecommerce` folder, run `npm install`, then `npm run dev`.
5. Open http://localhost:3000

## Notes

- **Obsolete file:** `ecommerce/public/admin/dashboard/salesOrderSummary/oldscript.js` came with the starter code and is not used. No page loads it, and it is cut off partway through, so it cannot run. The dashboard uses `script.js` in the same folder. The old file has been left unchanged.
- **Starter code fix:** `ecommerce/config/database.js` turned every date from the database into an empty object (`{}`). Dates are now kept as they are.
- **Starter code fix:** the dashboard's `formatDate` used the UTC date, so before 8 am in Singapore the default end date was yesterday. It now uses the local date.
- **Starter code fix:** the password hashes in `ecommerce/SeedData.sql` were for `password`, not `Password1!`, so the seeded accounts could not log in on a new database. They are now hashes of `Password1!`.
- **Starter code fix:** registering with an email that is already used showed "Server error." It now says "Email already exists."
