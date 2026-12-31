const API_URL = "/api/admin/dashboard/salesOrderSummary";
const PAGE_SIZE = 20;

const money = (value) =>
  "S$" + Number(value).toLocaleString("en-SG", { minimumFractionDigits: 2, maximumFractionDigits: 2 });

// the columns to show. key is the field name in the API's rows
const LINE_COLUMNS = [
  { label: "Order ID", key: "orderId" },
  { label: "Order Date", key: "orderDate" },
  { label: "Customer Name", key: "customerName" },
  { label: "Gender", key: "gender" },
  { label: "Age Group", key: "ageGroup" },
  { label: "Product Name", key: "productName" },
  { label: "Category", key: "productType" },
  { label: "Qty", key: "quantity" },
  { label: "Unit Price", key: "unitPrice", format: money },
  { label: "Total Amount", key: "totalAmount", format: money },
  { label: "Status", key: "status" },
];

const GROUP_COLUMNS = [
  { label: "Group", key: "groupName" },
  { label: "Orders", key: "orderCount" },
  { label: "Customers", key: "customerCount" },
  { label: "Units Sold", key: "unitsSold" },
  { label: "Revenue", key: "revenue", format: money },
  { label: "Avg Order Value", key: "averageOrderValue", format: money },
  { label: "Latest Order", key: "latestOrder" },
];

// the sort options the database accepts for order lines and for groups
const LINE_SORTS = [
  ["order_date", "Order Date (Latest First)"],
  ["total_amount", "Total Amount (Highest First)"],
  ["quantity", "Quantity (Highest First)"],
  ["customer_name", "Customer Name (A–Z)"],
  ["name", "Product Name (A–Z)"],
  ["status", "Status"],
];

const GROUP_SORTS = [
  ["total_amount", "Revenue (Highest First)"],
  ["order_count", "Number of Orders (Highest First)"],
  ["quantity", "Units Sold (Highest First)"],
  ["average_order_value", "Avg Order Value (Highest First)"],
  ["order_date", "Latest Order (Latest First)"],
  ["name", "Group Name (A–Z, months in date order)"],
];

// the filters of the last search, so paging and the CSV match the table even if the form was changed since
let searchedFilters = null;
let currentPage = 1;

// Basic instructions are provided to guide students.
// Students are required to implement any additional code deem necessary
// for their app to work.
document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  const role = localStorage.getItem("role");

  // Redirect non-admins away
  if (!token || parseInt(role) !== 1) {
    window.location.href = "/auth/login";
    return;
  }

  const username = localStorage.getItem("username") || "Admin";
  document.getElementById("navUsername").textContent = username;

  // Set default date range: last 6 months to today
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("startDate").value = formatDate(sixMonthsAgo);

  document.getElementById("groupBy").addEventListener("change", updateSortOptions);
  document.getElementById("fallbackMonths").addEventListener("change", changeFallbackMonths);
  updateSortOptions();
});

// en-CA writes dates as YYYY-MM-DD. toISOString() gives the UTC date, which is still yesterday before 8 am here
function formatDate(date) {
  return date.toLocaleDateString("en-CA");
}

function updateSortOptions() {
  const isLines = document.getElementById("groupBy").value === "order_line";
  const options = (isLines ? LINE_SORTS : GROUP_SORTS).map(([value, label]) => new Option(label, value));
  document.getElementById("sortBy").replaceChildren(...options);
}

function readFilters() {
  const value = (id) => document.getElementById(id).value;
  return {
    groupBy: value("groupBy"),
    startDate: value("startDate"),
    endDate: value("endDate"),
    productType: value("productCategory"),
    gender: value("genderFilter"),
    ageGroup: value("ageGroupFilter"),
    status: value("statusFilter"),
    sortBy: value("sortBy"),
    months: value("fallbackMonths"),
  };
}

async function fetchSummary(params) {
  const response = await fetch(`${API_URL}?${new URLSearchParams(params)}`, {
    headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
  });
  const data = await response.json();
  if (!data.success) throw new Error(data.message);
  return data.rows;
}

// the Search button
async function loadSummary() {
  searchedFilters = readFilters();
  await loadPage(1);
}

async function loadPage(page) {
  const messageEl = document.getElementById("message");
  messageEl.className = "message hidden";
  try {
    const rows = await fetchSummary({
      ...searchedFilters,
      limit: PAGE_SIZE,
      offset: (page - 1) * PAGE_SIZE,
    });
    currentPage = page;
    renderTable(rows);
    updateStatCards(rows);
    showFallback(rows);
    showPaging(rows);
    if (rows.length === 0) showMessage(messageEl, "No orders match these filters.", "error");
  } catch (err) {
    searchedFilters = null;
    clearTable();
    showMessage(messageEl, err.message || "Could not load the summary.", "error");
  }
}

function currentColumns() {
  return searchedFilters && searchedFilters.groupBy !== "order_line" ? GROUP_COLUMNS : LINE_COLUMNS;
}

function renderHeadings(columns) {
  const headings = columns.map((column) => {
    const th = document.createElement("th");
    th.textContent = column.label;
    return th;
  });
  document.getElementById("summaryTableHead").replaceChildren(...headings);
}

function renderTable(rows) {
  const columns = currentColumns();
  renderHeadings(columns);

  const tableRows = rows.map((row) => {
    const tr = document.createElement("tr");
    columns.forEach((column) => {
      const td = document.createElement("td");
      const value = row[column.key];
      if (column.key === "status" && value) {
        const badge = document.createElement("span");
        badge.className = `status-badge status-${value.toLowerCase()}`;
        badge.textContent = value;
        td.appendChild(badge);
      } else {
        td.textContent = column.format ? column.format(value) : value;
      }
      tr.appendChild(td);
    });
    return tr;
  });
  document.getElementById("summaryTableBody").replaceChildren(...tableRows);
}

// the totals are calculated in the database over every matching row and repeated on each one
function updateStatCards(rows) {
  const totals = rows[0] || { totalOrders: 0, totalRevenue: 0, totalCustomers: 0, totalAverageOrderValue: 0 };
  document.getElementById("statTotalOrders").textContent = totals.totalOrders;
  document.getElementById("statTotalRevenue").textContent = money(totals.totalRevenue);
  document.getElementById("statTotalCustomers").textContent = totals.totalCustomers;
  document.getElementById("statAvgOrder").textContent = money(totals.totalAverageOrderValue);
}

// notice is only filled in when the chosen dates had no orders and the database used recent months instead
function showFallback(rows) {
  const notice = rows.length > 0 ? rows[0].notice : null;
  document.getElementById("fallback").classList.toggle("hidden", !notice);
  if (!notice) return;
  document.getElementById("fallbackNotice").textContent = notice;
  document.getElementById("fallbackPeriod").textContent = `(${rows[0].periodStart} – ${rows[0].periodEnd})`;
}

function changeFallbackMonths() {
  if (!searchedFilters) return;
  searchedFilters.months = document.getElementById("fallbackMonths").value;
  loadPage(1);
}

function showPaging(rows) {
  const total = rows.length > 0 ? Number(rows[0].totalRows) : 0;
  const pages = Math.ceil(total / PAGE_SIZE);
  const first = (currentPage - 1) * PAGE_SIZE + 1;

  document.getElementById("resultCount").textContent =
    total === 0 ? "0 results" : `Showing ${first}–${first + rows.length - 1} of ${total}`;
  document.getElementById("paging").classList.toggle("hidden", pages <= 1);
  document.getElementById("pageInfo").textContent = `Page ${currentPage} of ${pages}`;
  document.getElementById("prevPage").disabled = currentPage <= 1;
  document.getElementById("nextPage").disabled = currentPage >= pages;
}

function changePage(step) {
  loadPage(currentPage + step);
}

function clearTable() {
  renderHeadings(LINE_COLUMNS);
  const tbody = document.getElementById("summaryTableBody");
  const countEl = document.getElementById("resultCount");
  countEl.textContent = "No data loaded";
  tbody.innerHTML = `
    <tr>
      <td colspan="11" class="table-placeholder">
        <div class="placeholder-content">
          <div class="placeholder-icon">📊</div>
          <p>Use the filters above and click <strong>Search</strong> to load data.</p>
        </div>
      </td>
    </tr>`;
  document.getElementById("fallback").classList.add("hidden");
  document.getElementById("paging").classList.add("hidden");

  // Reset stat cards
  ["statTotalOrders", "statTotalRevenue", "statTotalCustomers", "statAvgOrder"]
    .forEach((id) => {
      document.getElementById(id).textContent = "–";
    });
}

function resetFilters() {
  const today = new Date();
  const sixMonthsAgo = new Date();
  sixMonthsAgo.setMonth(today.getMonth() - 6);

  document.getElementById("startDate").value = formatDate(sixMonthsAgo);
  document.getElementById("endDate").value = formatDate(today);
  document.getElementById("productCategory").value = "";
  document.getElementById("groupBy").value = "order_line";
  updateSortOptions();
  document.getElementById("genderFilter").value = "";
  document.getElementById("ageGroupFilter").value = "";
  document.getElementById("statusFilter").value = "";
  document.getElementById("fallbackMonths").value = "6";

  searchedFilters = null;
  clearTable();
  document.getElementById("message").className = "message hidden";
}

// quotes the value if it contains a comma, quote or line break
// a leading = + - or @ gets a ' in front, otherwise Excel would run the text as a formula
function csvCell(value) {
  let text = String(value ?? "");
  if (/^[=+\-@]/.test(text)) text = "'" + text;
  return /[",\r\n]/.test(text) ? `"${text.replace(/"/g, '""')}"` : text;
}

// exports every matching row, not just the page on screen, so it asks the API again without a limit
async function exportCSV() {
  const messageEl = document.getElementById("message");
  if (!searchedFilters) {
    showMessage(messageEl, "Search first, then export the results.", "error");
    return;
  }
  try {
    const rows = await fetchSummary(searchedFilters);
    const columns = currentColumns();
    const lines = [
      columns.map((column) => csvCell(column.label)),
      ...rows.map((row) => columns.map((column) => csvCell(row[column.key]))),
    ].map((cells) => cells.join(","));

    // \uFEFF tells Excel the file is UTF-8
    const file = new Blob(["\uFEFF" + lines.join("\r\n")], { type: "text/csv" });
    const link = document.createElement("a");
    link.href = URL.createObjectURL(file);
    link.download = `sales_order_summary_${formatDate(new Date())}.csv`;
    link.click();
    URL.revokeObjectURL(link.href);
  } catch (err) {
    showMessage(messageEl, err.message || "Could not export the summary.", "error");
  }
}

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}