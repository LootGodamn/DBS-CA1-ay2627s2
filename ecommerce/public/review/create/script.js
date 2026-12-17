document.addEventListener("DOMContentLoaded", () => {
    const token = localStorage.getItem("token");
    if (!token) {
        window.location.href = "/auth/login";
        return;
    }
    const username = localStorage.getItem("username") || "User";
    document.getElementById("navUsername").textContent = username;

    // the product was picked with "Write a Review" on the products page (see goToReview in product/retrieve/script.js)
    const productId = localStorage.getItem("selectedProductId");
    const productName = localStorage.getItem("selectedProductName");
    // a missing product is not checked here, the create_review stored procedure raises the error
    document.getElementById("productId").value = productId || "";
    if (productName) {
        // textContent, not innerHTML, so a product name can never inject HTML
        document.getElementById("pageTitle").textContent = `Create Review for ${productName}`;
    }
    document.getElementById("reviewForm").addEventListener("submit", createReview);
});

// sends the form, then shows the message from the server (errors come from the create_review procedure)
async function createReview(e) {
    e.preventDefault();
    const submitBtn = e.target.querySelector("button[type='submit']");
    submitBtn.disabled = true; // prevents a double submit

    try {
        const res = await fetch("/api/review/create", {
            method: "POST",
            headers: {
                "Content-Type": "application/json",
                Authorization: `Bearer ${localStorage.getItem("token")}`,
            },
            body: JSON.stringify({
                productId: document.getElementById("productId").value,
                rating: document.getElementById("rating").value,
                reviewText: document.getElementById("reviewText").value,
            }),
        });
        const data = await res.json();

        if (data.success) {
            localStorage.removeItem("selectedProductId");
            localStorage.removeItem("selectedProductName");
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
