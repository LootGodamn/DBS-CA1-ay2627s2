// top-level comments loaded at a time, their replies always come with them
const PAGE_SIZE = 10;

document.addEventListener("DOMContentLoaded", () => {
  const token = localStorage.getItem("token");
  if (!token) {
    window.location.href = "/auth/login";
    return;
  }
  document.getElementById("navUsername").textContent = localStorage.getItem("username") || "User";
  loadProduct();
});

// sends a request with the login token and returns the server's reply
async function callApi(url, method = "GET", body) {
  try {
    const res = await fetch(url, {
      method,
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${localStorage.getItem("token")}`,
      },
      body: body && JSON.stringify(body),
    });
    return await res.json();
  } catch (err) {
    return { success: false, message: "Cannot connect to server. Please try again." };
  }
}

// ---------------------------------------------------------------
// Product and its reviews
// ---------------------------------------------------------------

async function loadProduct() {
  // the product id comes from the URL, e.g. /product/retrieve/single?id=1
  const productId = new URLSearchParams(window.location.search).get("id") || "0";
  const data = await callApi(`/api/product/retrieve/${encodeURIComponent(productId)}`);
  if (!data.success) {
    showMessage(document.getElementById("message"), data.message, "error");
    return;
  }

  const { product, reviews } = data;
  document.getElementById("pageTitle").textContent = product.name;
  document.querySelectorAll(".product-table [data-field]").forEach((cell) => {
    cell.textContent = product[cell.dataset.field] ?? "–";
  });
  document.querySelector("[data-field='unitPrice']").textContent = `S$${product.unitPrice}`;
  document.getElementById("writeReviewBtn").addEventListener("click", () => {
    localStorage.setItem("selectedProductId", product.id);
    localStorage.setItem("selectedProductName", product.name);
    window.location.href = "/review/create";
  });

  const list = document.getElementById("reviewList");
  if (reviews.length === 0) {
    list.innerHTML = `
      <div class="no-results">
        <div class="no-results-icon">📝</div>
        <h3>No reviews yet</h3>
        <p>Bought this product? Be the first to review it.</p>
      </div>`;
  } else {
    list.replaceChildren(...reviews.map(createReviewCard));
  }
  document.getElementById("productContent").classList.remove("hidden");
}

// all text from members is added with textContent, never innerHTML, so it can never run as HTML
function createElement(tag, className, text) {
  const el = document.createElement(tag);
  if (className) el.className = className;
  if (text !== undefined) el.textContent = text;
  return el;
}

function createLinkButton(text, onClick, extraClass = "") {
  const btn = createElement("button", `link-btn ${extraClass}`, text);
  btn.type = "button";
  btn.addEventListener("click", onClick);
  return btn;
}

function createReviewCard(review) {
  const card = createElement("div", "review-card");
  const comments = createElement("div", "comments");
  card.append(
    createElement("h3", "", review.memberUsername),
    createElement("p", "review-detail stars", "★".repeat(review.rating)),
    createElement("p", "review-detail review-text", review.reviewText),
    createElement("p", "comment-meta", `Last updated: ${review.updatedAt}`),
    comments
  );

  // what is currently shown for this review
  const thread = {
    reviewId: review.id,
    startCommentId: "", // set while "Continue this thread" is open
    loaded: PAGE_SIZE,  // how many top-level comments are shown
    total: 0,
    collapsed: new Set(),
    list: createElement("div"),
    footer: createElement("div"),
    message: createElement("div", "message hidden"),
  };
  comments.append(createElement("h4", "", "Comments"), thread.message, thread.list, thread.footer);

  // can_comment is false on the member's own review, create_comment enforces the same rule
  if (review.canComment) {
    comments.append(createCommentForm(thread, "", "Write a comment...", "Comment"));
  }
  loadComments(thread);
  return card;
}

// ---------------------------------------------------------------
// Loading and showing comments
// ---------------------------------------------------------------

async function fetchComments(thread, limit, offset) {
  const params = new URLSearchParams({
    reviewId: thread.reviewId, startCommentId: thread.startCommentId, limit, offset,
  });
  return callApi(`/api/comment/retrieve/all?${params}`);
}

// loads everything currently shown again, so the page always matches the database
async function loadComments(thread) {
  const data = await fetchComments(thread, thread.loaded, 0);
  if (!data.success && thread.startCommentId) {
    // the thread being continued has been removed, so go back to all comments
    thread.startCommentId = "";
    return loadComments(thread);
  }
  if (!data.success) return showMessage(thread.message, data.message, "error");
  thread.list.replaceChildren();
  showComments(thread, data.comments);
}

async function loadMoreComments(thread) {
  const data = await fetchComments(thread, PAGE_SIZE, thread.loaded);
  if (!data.success) return showMessage(thread.message, data.message, "error");
  thread.loaded += PAGE_SIZE;
  showComments(thread, data.comments);
}

// the rows arrive in thread order, so a reply belongs to the last comment shown one level above it
function showComments(thread, rows) {
  const repliesAtDepth = [];
  rows.forEach((row) => {
    const comment = createCommentElement(thread, row);
    const container = row.depth === 0 ? thread.list : repliesAtDepth[row.depth - 1];
    container.append(comment);
    repliesAtDepth[row.depth] = comment.querySelector(".replies");
  });
  // a collapse button is only needed on comments that have replies
  thread.list.querySelectorAll(".comment").forEach((comment) => {
    comment.querySelector(":scope > .comment-meta > .link-btn").hidden =
      comment.querySelector(":scope > .replies").childElementCount === 0;
  });

  if (rows.length > 0) thread.total = Number(rows[0].totalThreads);
  else if (thread.list.childElementCount === 0) thread.total = 0;
  showFooter(thread);
}

function showFooter(thread) {
  thread.footer.replaceChildren();
  if (thread.startCommentId) {
    thread.footer.append(createLinkButton("← Back to all comments", () => openThread(thread, "")));
  } else if (thread.total === 0) {
    thread.footer.append(createElement("p", "comment-meta", "No comments yet."));
  } else if (thread.loaded < thread.total) {
    thread.footer.append(createLinkButton(
      `Load more comments (${thread.total - thread.loaded} left)`, () => loadMoreComments(thread)
    ));
  }
}

// shows one thread starting from a comment, or all comments again when the id is empty
function openThread(thread, startCommentId) {
  thread.startCommentId = startCommentId;
  hideMessage(thread.message);
  loadComments(thread);
}

function createCommentElement(thread, row) {
  const comment = createElement("div", `comment${row.isDeleted ? " deleted" : ""}`);
  const meta = createElement("div", "comment-meta");
  const actions = createElement("div");
  const replies = createElement("div", "replies");

  const toggle = createLinkButton("", () => {
    if (!thread.collapsed.delete(row.commentId)) thread.collapsed.add(row.commentId);
    showCollapsed();
  });
  const showCollapsed = () => {
    const isCollapsed = thread.collapsed.has(row.commentId);
    comment.classList.toggle("collapsed", isCollapsed);
    toggle.textContent = isCollapsed ? "[+]" : "[–]";
    toggle.setAttribute("aria-label", isCollapsed ? "Show replies" : "Hide replies");
  };
  showCollapsed();
  meta.append(toggle, createElement("span", "author", row.username), ` · ${row.createdAt}`);

  // can_reply and can_delete come from get_comments, the procedures enforce the same rules
  if (row.canReply) {
    actions.append(createLinkButton("Reply", () => {
      const openForm = comment.querySelector(":scope > .comment-form");
      if (openForm) return openForm.remove();
      const form = createCommentForm(thread, row.commentId, `Reply to ${row.username}...`, "Reply");
      actions.after(form);
      form.querySelector("textarea").focus();
    }));
  }
  if (row.canDelete) {
    actions.append(createLinkButton("Delete", (e) => {
      // the first click asks, the second click deletes
      if (e.target.dataset.asked) return deleteComment(thread, row.commentId);
      e.target.dataset.asked = "true";
      e.target.textContent = "Click again to delete";
    }, "danger"));
  }
  if (row.hasMoreReplies) {
    actions.append(createLinkButton("Continue this thread →", () => openThread(thread, row.commentId)));
  }

  comment.append(meta, createElement("p", "comment-text", row.commentText), actions, replies);
  return comment;
}

// ---------------------------------------------------------------
// Creating and deleting comments
// ---------------------------------------------------------------

// used for top-level comments (empty parentCommentId) and replies
function createCommentForm(thread, parentCommentId, placeholder, buttonText) {
  const form = createElement("form", "comment-form");
  const textarea = createElement("textarea", "form-input");
  textarea.placeholder = placeholder;
  textarea.setAttribute("aria-label", placeholder);
  const button = createElement("button", "btn-primary", buttonText);
  const message = createElement("div", "message hidden");
  form.append(message, textarea, button);

  form.addEventListener("submit", async (e) => {
    e.preventDefault();
    button.disabled = true; // prevents a double submit
    await createComment(thread, parentCommentId, textarea, message);
    button.disabled = false;
  });
  return form;
}

async function createComment(thread, parentCommentId, textarea, message) {
  const data = await callApi("/api/comment/create", "POST", {
    reviewId: thread.reviewId, parentCommentId, commentText: textarea.value,
  });
  if (!data.success) return showMessage(message, data.message, "error");

  textarea.value = "";
  hideMessage(message);
  if (parentCommentId) {
    thread.collapsed.delete(parentCommentId);
  } else {
    // comments are shown oldest first, so load up to the end for the member to see their new one
    thread.startCommentId = "";
    thread.loaded = Math.max(thread.loaded, thread.total + 1);
  }
  await loadComments(thread);
  showMessage(thread.message, data.message, "success");
}

async function deleteComment(thread, commentId) {
  const data = await callApi("/api/comment/delete", "DELETE", { commentId });
  await loadComments(thread);
  showMessage(thread.message, data.message, data.success ? "success" : "error");
}

// ---------------------------------------------------------------

function showMessage(el, msg, type) {
  el.textContent = msg;
  el.className = `message ${type}`;
}

function hideMessage(el) {
  el.className = "message hidden";
}

function logout() {
  localStorage.clear();
  window.location.href = "/auth/login";
}
