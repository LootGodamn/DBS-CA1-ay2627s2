// TODO: Implement the code to delete a review and its associated comments
document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // the review id comes from the URL, e.g. /review/delete?id=6, set by the delete button on My Reviews
    const reviewId = new URLSearchParams(window.location.search).get("id");
    if (!reviewId) {
        showMessage("Please choose a review from My Reviews first.", "error");
        return;
    }
    document.getElementById("reviewId").value = reviewId;
});

function logout() {
    localStorage.clear();
    window.location.href = "/auth/login";
}

function showMessage(msg, type) {
    const el = document.getElementById("message");
    el.textContent = msg;
    el.className = `message ${type}`;
}
