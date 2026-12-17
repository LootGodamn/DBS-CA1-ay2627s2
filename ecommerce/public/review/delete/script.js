document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // the review id comes from the URL, e.g. /review/delete?id=6, set by the delete button on My Reviews
    // a missing or wrong id is not checked here, the delete_review stored procedure raises the error
    const reviewId = new URLSearchParams(window.location.search).get("id") || "";
    document.getElementById("reviewId").value = reviewId;

    // the review's current details were saved by My Reviews when its button was clicked
    const review = JSON.parse(localStorage.getItem("selectedReview"));
    if (review && String(review.reviewId) === reviewId) {
        document.getElementById("pageTitle").textContent = `Delete Review for ${review.productName}`;
    }
    document.getElementById("reviewForm").addEventListener("submit", deleteReview);
});

// sends the form, then shows the message from the server (errors come from the delete_review procedure)
async function deleteReview(e) {
    e.preventDefault();
    const submitBtn = e.target.querySelector("button[type='submit']");
    submitBtn.disabled = true; // prevents a double submit

    try {
        const res = await fetch("/api/review/delete", {
            method: "DELETE",
            headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${localStorage.getItem("token")}`,
            },
            body: JSON.stringify({
                reviewId: document.getElementById("reviewId").value,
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
