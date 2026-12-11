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
    // a missing or wrong id is not checked here, the delete_review stored procedure raises the error
    document.getElementById("reviewId").value = new URLSearchParams(window.location.search).get("id") || "";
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
