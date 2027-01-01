const form = document.getElementById("support");
const said = document.getElementById("said");
form.addEventListener("submit", async (event) => {
  event.preventDefault();
  const button = form.querySelector("button");
  button.disabled = true;
  said.textContent = "Sending";
  try {
    const answer = await fetch(form.action, { method: "POST", body: new FormData(form) });
    if (!answer.ok) throw new Error(String(answer.status));
    form.reset();
    said.textContent = "Sent. Thank you.";
  } catch (error) {
    said.textContent =
      error.message === "429"
        ? "Too many messages right now. Try again in an hour."
        : "That didn't go through. Your text is still here, so you can try again.";
  } finally {
    button.disabled = false;
  }
});
