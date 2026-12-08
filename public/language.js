(() => {
  const link = document.querySelector(".language-switch");
  let switching = false;

  link.addEventListener("click", async event => {
    if (event.button !== 0 || event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    event.preventDefault();
    if (switching) return;
    switching = true;

    if (!matchMedia("(prefers-reduced-motion: reduce)").matches) {
      try {
        await link.animate(
          [{ transform: "rotate(0deg)" }, { transform: "rotate(-360deg)" }],
          { duration: 360, easing: "ease-in-out" }
        ).finished;
      } catch {
        // A cancelled animation must not prevent language navigation.
      }
    }
    location.assign(link.href);
  });

  window.addEventListener("pageshow", () => { switching = false; });
})();
