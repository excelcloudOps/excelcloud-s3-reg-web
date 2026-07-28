"use strict";

document.getElementById("year").textContent = new Date().getFullYear();

const form = document.getElementById("registration-form");
const message = document.getElementById("form-message");

form.addEventListener("submit", async (event) => {
  event.preventDefault();
  message.className = "form-message";

  if (!form.checkValidity()) {
    form.reportValidity();
    message.textContent = "Please complete all required fields correctly.";
    return;
  }

  const data = Object.fromEntries(new FormData(form).entries());
  data.submittedAt = new Date().toISOString();
  const endpoint = document.querySelector('meta[name="registration-endpoint"]')?.content.trim();

  try {
    if (endpoint) {
      const response = await fetch(endpoint, {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify(data)
      });
      if (!response.ok) throw new Error(`Submission failed with HTTP ${response.status}`);
    }

    // Demo fallback for a static-only deployment. Configure the endpoint meta tag
    // to persist registrations using API Gateway/Lambda, Apps Script, or another API.
    sessionStorage.setItem("excelcloudRegistration", JSON.stringify(data));
    window.location.assign("confirmation.html");
  } catch (error) {
    console.error(error);
    message.textContent = "We could not submit your registration. Please try again.";
  }
});
