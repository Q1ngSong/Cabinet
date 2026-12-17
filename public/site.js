(() => {
  const header = document.querySelector(".site-header");
  const menu = header.querySelector(".menu-toggle");
  const nav = header.querySelector("nav");
  const mobile = matchMedia("(max-width: 760px)");
  const links = [...nav.querySelectorAll("a")];
  const sections = links.map(link => document.querySelector(link.hash));
  const language = header.querySelector(".language-switch");
  const target = language.getAttribute("href");
  const video = document.querySelector("#demo-video");

  menu.hidden = false;
  function setMenu(open) {
    menu.setAttribute("aria-expanded", String(open));
    nav.hidden = mobile.matches && !open;
  }
  setMenu(false);
  mobile.addEventListener("change", () => setMenu(false));
  menu.addEventListener("click", () => {
    setMenu(nav.hidden);
    if (!nav.hidden) links[0].focus({ preventScroll: true });
  });
  document.addEventListener("click", event => {
    if (!menu.contains(event.target)) setMenu(false);
  });
  document.addEventListener("focusin", event => {
    if (!header.contains(event.target)) setMenu(false);
  });
  header.addEventListener("keydown", event => {
    if (event.key === "Escape" && mobile.matches) {
      setMenu(false);
      menu.focus();
    }
  });

  let current;
  function highlightSection() {
    const limit = header.offsetHeight + innerHeight * .25;
    const index = sections.reduce((last, section, i) =>
      section.getBoundingClientRect().top <= limit ? i : last, 0);
    header.classList.toggle("scrolled", scrollY > 16);
    if (index === current) return;
    current = index;
    links.forEach(link => link.removeAttribute("aria-current"));
    links[current].setAttribute("aria-current", "location");
    language.href = target + (current ? links[current].hash : "");
  }
  highlightSection();
  addEventListener("scroll", highlightSection, { passive: true });
  addEventListener("resize", highlightSection);

  document.querySelectorAll('a[href="#install"]').forEach(link => {
    link.addEventListener("click", () => { document.querySelector("#install").open = true; });
  });
  document.querySelector(".watch").addEventListener("click", event => {
    if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
    video.play().catch(() => video.focus({ preventScroll: true }));
  });

  const community = document.querySelector(".community");
  const feed = community.querySelector(".community-window");
  const list = feed.querySelector(".community-list");
  const toggle = community.querySelector(".community-toggle");
  const motion = matchMedia("(prefers-reduced-motion: no-preference)");

  // Keep a single set of links in the tab order and accessibility tree.
  const copy = list.cloneNode(true);
  copy.setAttribute("aria-hidden", "true");
  copy.querySelectorAll("a").forEach(link => { link.tabIndex = -1; });

  function updateMotion() {
    if (motion.matches) list.after(copy);
    else copy.remove();
    toggle.hidden = !motion.matches;
    community.classList.toggle("moving", motion.matches);
  }
  updateMotion();
  motion.addEventListener("change", updateMotion);
  toggle.addEventListener("click", () => {
    const paused = community.classList.toggle("paused");
    toggle.setAttribute("aria-label", paused ? toggle.dataset.play : toggle.dataset.pause);
  });
  feed.addEventListener("focusin", event => {
    if (event.target.matches(":focus-visible")) {
      event.target.scrollIntoView({ block: "nearest", inline: "nearest", behavior: "instant" });
    }
  });
  feed.addEventListener("focusout", event => {
    if (!feed.contains(event.relatedTarget) && motion.matches) feed.scrollLeft = 0;
  });

  // Keep a single versioned DMG link in the HTML for the release script.
  document.querySelector(".get .primary").href = document.querySelector("#download-link").href;
})();
