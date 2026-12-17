document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;
    loadReviews();
});

async function loadReviews() {
    try {
        const res = await fetch("/api/review/retrieve/all", {
            headers: { Authorization: `Bearer ${localStorage.getItem("token")}` },
        });
        const data = await res.json();
        if (data.success) {
            renderReviews(data.reviews);
        } else {
            showError(data.message);
        }
    } catch (err) {
        showError("Cannot connect to server. Please try again.");
    }
}

// the rows are displayed exactly as get_reviews returned them, already sorted and with formatted dates
function renderReviews(reviews) {
    const list = document.getElementById("reviewList");

    if (reviews.length === 0) {
        list.innerHTML = `
            <div class="no-results">
                <div class="no-results-icon">📝</div>
                <h3>No reviews yet</h3>
                <p>Choose a product you have bought and write your first review.</p>
            </div>`;
        return;
    }
    list.replaceChildren(...reviews.map(createReviewCard));
}

function createReviewCard(review) {
    const card = document.createElement("div");
    card.className = "review-card";
    card.innerHTML = `
        <h3></h3>
        <p class="review-detail"><span class="label">Review Id:</span> <span data-field="reviewId"></span></p>
        <p class="review-detail"><span class="label">Product Id:</span> <span data-field="productId"></span></p>
        <p class="review-detail"><span class="label">Rating:</span> <span class="stars"></span></p>
        <p class="review-detail"><span class="label">Review Text:</span> <span class="review-text" data-field="reviewText"></span></p>
        <p class="review-detail"><span class="label">Last Updated:</span> <span data-field="updatedAt"></span></p>
        <div class="form-actions">
            <button type="button" class="btn-primary">Update</button>
            <button type="button" class="btn-danger">Delete</button>
        </div>`;

    // textContent, not innerHTML, so text typed by a member can never run as HTML
    card.querySelector("h3").textContent = review.productName;
    card.querySelector(".stars").textContent = "★".repeat(review.rating);
    card.querySelectorAll("[data-field]").forEach((el) => {
        el.textContent = review[el.dataset.field];
    });

    card.querySelector(".btn-primary").addEventListener("click", () => openReview("update", review));
    card.querySelector(".btn-danger").addEventListener("click", () => openReview("delete", review));
    return card;
}

// saves the review so the next page can show its details, the same way goToReview does for products
function openReview(action, review) {
    localStorage.setItem("selectedReview", JSON.stringify(review));
    window.location.href = `/review/${action}?id=${review.reviewId}`;
}

function showError(msg) {
    document.getElementById("reviewList").replaceChildren();
    showMessage(msg, "error");
}

function logout() {
    localStorage.clear();
    window.location.href = "/auth/login";
}

function showMessage(msg, type) {
    const el = document.getElementById("message");
    el.textContent = msg;
    el.className = `message ${type}`;
}
