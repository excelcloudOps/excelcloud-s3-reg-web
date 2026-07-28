"use strict";

document.getElementById("year").textContent = new Date().getFullYear();
const raw = sessionStorage.getItem("excelcloudRegistration");
const registration = raw ? JSON.parse(raw) : null;

if (registration) {
  document.getElementById("registrant-name").textContent = registration.firstName ? `, ${registration.firstName}` : "";
  const fields = [
    ["Email", registration.email],
    ["Experience", registration.experience],
    ["Payment option", registration.paymentOption]
  ];
  const summary = document.getElementById("registration-summary");
  fields.forEach(([label, value]) => {
    if (!value) return;
    const dt = document.createElement("dt");
    const dd = document.createElement("dd");
    dt.textContent = label;
    dd.textContent = value;
    summary.append(dt, dd);
  });
}
