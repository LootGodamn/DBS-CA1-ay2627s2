// TODO: Implement the necessary code for create review functionality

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
    if (!productId) {
        showMessage("Please choose a product from the Products page first.", "error");
        return;
    }
    document.getElementById("productId").value = productId;
    // textContent, not innerHTML, so a product name can never inject HTML
    document.getElementById("pageTitle").textContent = `Create Review for ${productName}`;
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
