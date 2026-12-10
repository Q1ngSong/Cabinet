(() => {
  const section = document.querySelector("#compare");
  const tabs = [...section.querySelectorAll('[role="tab"]')];
  const panel = section.querySelector('[role="tabpanel"]');
  const empty = section.querySelector(".scene-empty");
  const status = section.querySelector(".scene-status");
  const table = section.querySelector(".comparison-table");
  const peer = section.querySelector(".comparison-filter select");
  const add = section.querySelector(".scene-add");
  const form = section.querySelector(".scene-form");
  const input = form.querySelector("input");
  const template = section.querySelector("#scene-template");
  const dialog = section.querySelector(".scene-dialog");
  const download = document.querySelector("#download-link");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  let removal = null;
  let cueTimer;
  let activeScene = tabs[0];
  let draftCount = 0;

  function selectScene(tab) {
    stopCue();
    activeScene = tab;
    const draft = tab.matches(".scene-draft-link");
    const tabStop = draft ? tabs[0] : tab;
    tabs.forEach(button => {
      const selected = button === tab;
      button.setAttribute("aria-selected", String(selected));
      button.tabIndex = button === tabStop ? 0 : -1;
      button.parentElement.querySelector(".scene-remove").tabIndex = selected ? 0 : -1;
    });
    section.querySelectorAll(".scene-draft-link").forEach(link => {
      if (link === tab) link.setAttribute("aria-current", "true");
      else link.removeAttribute("aria-current");
    });
    section.querySelectorAll(".scene-items").forEach(group => {
      group.hidden = draft || group.dataset.scene !== tab.dataset.scene;
    });
    empty.hidden = !draft;
    panel.setAttribute("aria-labelledby", tab.id);
    status.textContent = draft ? status.dataset.draft.replace("{scene}", tab.textContent) : tab.dataset.status;
  }

  function connectTab(tab) {
    tab.disabled = false;
    tab.addEventListener("click", () => selectScene(tab));
    tab.addEventListener("keydown", event => {
      const index = tabs.indexOf(tab);
      let next;
      if (event.key === "ArrowRight") next = (index + 1) % tabs.length;
      else if (event.key === "ArrowLeft") next = (index + tabs.length - 1) % tabs.length;
      else if (event.key === "Home") next = 0;
      else if (event.key === "End") next = tabs.length - 1;
      else return;
      event.preventDefault();
      selectScene(tabs[next]);
      tabs[next].focus();
    });
  }
  tabs.forEach(connectTab);

  function stopCue() {
    clearTimeout(cueTimer);
    download.classList.remove("is-hovered");
  }

  function showDownload() {
    stopCue();
    download.blur();
    download.scrollIntoView({ behavior: reducedMotion.matches ? "instant" : "smooth", block: "nearest" });
    cueTimer = setTimeout(() => {
      download.focus({ preventScroll: true });
      if (!reducedMotion.matches) download.classList.add("is-hovered");
    }, reducedMotion.matches ? 0 : 400);
  }
  download.querySelector(".download-icon-tile").addEventListener("animationend", stopCue);
  reducedMotion.addEventListener("change", stopCue);

  add.disabled = false;
  add.addEventListener("click", () => {
    form.hidden = false;
    add.setAttribute("aria-expanded", "true");
    input.focus();
  });
  function closeForm() {
    form.hidden = true;
    form.reset();
    add.setAttribute("aria-expanded", "false");
    add.focus({ preventScroll: true });
  }
  form.querySelector('[type="button"]').addEventListener("click", closeForm);
  form.addEventListener("keydown", event => {
    if (event.key !== "Escape") return;
    event.preventDefault();
    closeForm();
  });
  form.addEventListener("submit", event => {
    event.preventDefault();
    const name = input.value.trim();
    if (!name) { input.focus(); return; }
    const draft = template.content.firstElementChild.cloneNode(true);
    draft.dataset.name = name;
    const link = draft.querySelector("a");
    link.textContent = name;
    link.id = `scene-draft-${++draftCount}`;
    const remove = draft.querySelector(".scene-remove");
    remove.title = form.dataset.remove.replace("{scene}", name);
    remove.setAttribute("aria-label", remove.title);
    section.querySelector(".scene-choices").append(draft);
    closeForm();
    selectScene(link);
    showDownload();
  });
  section.addEventListener("click", event => {
    const link = event.target.closest(".scene-draft-link");
    if (!link || event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    selectScene(link);
    showDownload();
  });

  function updateRemoveButtons() {
    tabs.forEach(tab => {
      const button = tab.parentElement.querySelector(".scene-remove");
      button.disabled = tabs.length === 1;
      button.title = button.disabled ? dialog.dataset.keepOne : button.getAttribute("aria-label");
    });
  }
  section.addEventListener("click", event => {
    const button = event.target.closest(".scene-remove");
    if (!button || button.disabled) return;
    stopCue();
    removal = button.closest(".scene-choice");
    dialog.querySelector("h3").textContent = dialog.dataset.title.replace("{scene}", removal.dataset.name);
    dialog.returnValue = "";
    dialog.showModal();
  });
  updateRemoveButtons();

  dialog.addEventListener("close", () => {
    if (!removal) return;
    let returnFocus = removal.querySelector(".scene-remove");
    if (dialog.returnValue === "delete") {
      const name = removal.dataset.name;
      if (removal.classList.contains("scene-draft")) {
        const selected = removal.contains(activeScene);
        removal.remove();
        if (selected) selectScene(tabs[0]);
        returnFocus = add;
      } else {
        const tab = removal.querySelector('[role="tab"]');
        const index = tabs.indexOf(tab);
        const selected = tab === activeScene;
        tabs.splice(index, 1);
        section.querySelector(`.scene-items[data-scene="${tab.dataset.scene}"]`).remove();
        removal.remove();
        selectScene(selected ? tabs[Math.min(index, tabs.length - 1)] : activeScene);
        updateRemoveButtons();
        returnFocus = activeScene;
      }
      status.textContent = status.dataset.deleted.replace("{scene}", name);
    }
    removal = null;
    returnFocus.focus({ preventScroll: true });
  });

  function selectPeer() { table.dataset.peer = peer.value; }
  peer.addEventListener("change", selectPeer);
  selectPeer();
  section.dataset.enhanced = "true";
})();
