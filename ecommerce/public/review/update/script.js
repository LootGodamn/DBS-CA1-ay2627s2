document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // the review id comes from the URL, e.g. /review/update?id=6, set by the update button on My Reviews
    // a missing or wrong id is not checked here, the update_review stored procedure raises the error
    const reviewId = new URLSearchParams(window.location.search).get("id") || "";
    document.getElementById("reviewId").value = reviewId;

    // the review's current details were saved by My Reviews when its button was clicked
    const review = JSON.parse(localStorage.getItem("selectedReview"));
    if (review && String(review.reviewId) === reviewId) {
        document.getElementById("pageTitle").textContent = `Update Review for ${review.productName}`;
        document.getElementById("rating").value = review.rating;
        document.getElementById("reviewText").value = review.reviewText;
    }
    document.getElementById("reviewForm").addEventListener("submit", updateReview);
});

// sends the form, then shows the message from the server (errors come from the update_review procedure)
async function updateReview(e) {
    e.preventDefault();
    const submitBtn = e.target.querySelector("button[type='submit']");
    submitBtn.disabled = true; // prevents a double submit

    try {
        const res = await fetch("/api/review/update", {
            method: "PUT",
            headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${localStorage.getItem("token")}`,
            },
            body: JSON.stringify({
                reviewId: document.getElementById("reviewId").value,
                rating: document.getElementById("rating").value,
                reviewText: document.getElementById("reviewText").value,
            }),
        });
        const data = await res.json();

        if (data.success) {
            localStorage.removeItem("selectedReview");
            showMessage(`${data.message} Redirecting...`, "success");
            setTimeout(() => { window.location.href = "/review/retrieve/all"; }, 1000);
            return;
        }
        showMessage(data.message, "error");
    } catch (err) {
        showMessage("Cannot connect to server. Please try again.", "error");
    }
    submitBtn.disabled = false;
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
