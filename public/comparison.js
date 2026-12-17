(() => {
  const choices = document.querySelector(".scene-choices");
  const rows = [...choices.querySelectorAll(".row")];
  const menu = document.querySelector(".menu-apps");
  const status = document.querySelector(".scene-status");

  function select(row) {
    rows.forEach(button => {
      button.setAttribute("aria-pressed", String(button === row));
      button.tabIndex = button === row ? 0 : -1;
    });
    menu.replaceChildren(...[...row.querySelectorAll(".app")].map(icon => icon.cloneNode(true)));
    status.textContent = row.dataset.status;
  }

  for (const row of rows) {
    row.disabled = false;
    row.addEventListener("click", () => {
      choices.dataset.mode = "cycling";
      select(row);
      row.focus({ preventScroll: true });
    });
  }
  select(rows[0]);

  // Only wrap Tab after a click or keyboard activation. Let page navigation pass through.
  choices.addEventListener("focusout", event => {
    if (!choices.contains(event.relatedTarget)) delete choices.dataset.mode;
  });
  choices.addEventListener("keydown", event => {
    if (event.metaKey || event.ctrlKey || event.altKey) return;
    const index = rows.indexOf(event.target);
    const key = event.key;
    let next;
    if (key === "Escape") {
      choices.dataset.mode = "exit";
      return;
    }
    if (key === "Tab") {
      if (choices.dataset.mode === "exit") return;
      next = index + (event.shiftKey ? -1 : 1);
      if (!rows[next] && choices.dataset.mode !== "cycling") return;
    } else if (key === "ArrowDown" || key === "ArrowRight") next = index + 1;
    else if (key === "ArrowUp" || key === "ArrowLeft") next = index - 1;
    else if (key === "Home") next = 0;
    else if (key === "End") next = rows.length - 1;
    else if (/^[1-5]$/.test(key)) next = Number(key) - 1;
    else return;

    if (choices.dataset.mode === "exit") delete choices.dataset.mode;
    event.preventDefault();
    const row = rows[(next + rows.length) % rows.length];
    select(row);
    row.focus();
  });

  const comparison = document.querySelector("#comparison");
  const peer = comparison.querySelector("select");
  function selectPeer() { comparison.querySelector("table").dataset.peer = peer.value; }
  peer.addEventListener("change", selectPeer);
  selectPeer();
  comparison.dataset.enhanced = "true";
})();
