(() => {
  const hero = document.querySelector(".hero-copy");
  const section = document.querySelector(".get");
  const icon = section.querySelector(".download-icon");
  const download = section.querySelector(".primary");
  const link = section.querySelector(".star-link");
  const burst = section.querySelector(".star-burst");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  const cleanups = new Set();

  function finish() {
    cleanups.forEach(timer => clearTimeout(timer));
    cleanups.clear();
    burst.replaceChildren();
    hero.classList.remove("is-hopping");
    icon.classList.remove("is-hopping");
    link.classList.remove("is-pulsing");
  }

  function hop(target) {
    if (!reducedMotion.matches) target.classList.add("is-hopping");
  }

  function celebrate() {
    if (reducedMotion.matches) return;
    const wave = document.createElement("span");
    wave.className = "star-wave";
    const origin = burst.getBoundingClientRect();
    const bounds = section.getBoundingClientRect();
    // Launch from Star and aim at the middle of the download section.
    const drift = bounds.left + bounds.width / 2 - origin.left;
    const spread = Math.min(260, bounds.width / 2 - 24);
    const downward = Math.max(0, Math.min(160, innerHeight - origin.top - 32));

    // Keep the words clear of the two buttons, even when they stack on a phone.
    const wordSpread = Math.min(210, bounds.width * .31);
    const iconTop = bounds.top + icon.offsetTop - origin.top;
    const lowerY = bounds.bottom <= innerHeight ? bounds.bottom - origin.top - 42 : iconTop + 62;
    const words = document.documentElement.lang.startsWith("zh")
      ? ["谢谢", "Thank you", "Merci", "ありがとう"]
      : ["Thank you", "谢谢", "Merci", "ありがとう"];
    const fonts = [
      'Georgia, "Songti SC", serif',
      '"Avenir Next", "PingFang SC", sans-serif',
      '"Trebuchet MS", "Hiragino Sans", sans-serif',
      'Palatino, "Songti SC", serif',
      'ui-rounded, "Arial Rounded MT Bold", "PingFang SC", sans-serif'
    ];
    const radius = wordSpread * (.95 + Math.random() * .1);
    words.forEach((word, index) => {
      const particle = document.createElement("span");
      particle.className = "star-thanks";
      particle.textContent = word;
      const x = index % 2 ? -radius : radius;
      const y = index < 2 ? iconTop + 14 : lowerY;
      particle.style.setProperty("--x", `${drift + x}px`);
      particle.style.setProperty("--y", `${y + Math.random() * 10}px`);
      particle.style.setProperty("--spin", `${Math.random() * 28 - 14}deg`);
      particle.style.setProperty("--duration", `${index === 0 ? 2400 : 1600 + index * 160}ms`);
      particle.style.fontFamily = fonts[Math.floor(Math.random() * fonts.length)];
      particle.style.fontSize = `${15 + Math.random() * 3}px`;
      particle.style.fontWeight = Math.random() > .5 ? "600" : "450";
      wave.append(particle);
    });
    const colors = ["#d3a34e", "#e09175", "#82aaa1", "#aaa0c9", "#edc673"];
    const count = 44;
    for (let index = 0; index < count; index++) {
      const particle = document.createElement("span");
      particle.className = "star-confetti";
      const angle = (index + Math.random()) * 2 * Math.PI / count;
      const distance = 100 + Math.random() * 220;
      particle.style.setProperty("--x", `${drift + Math.cos(angle) * Math.min(distance, spread)}px`);
      particle.style.setProperty("--y", `${Math.sin(angle) * Math.min(distance, Math.sin(angle) > 0 ? downward : 320)}px`);
      particle.style.setProperty("--spin", `${Math.random() * 720 - 360}deg`);
      particle.style.setProperty("--duration", `${1600 + Math.random() * 800}ms`);
      particle.style.setProperty("--color", colors[Math.floor(Math.random() * colors.length)]);
      particle.style.width = `${3 + Math.random() * 4}px`;
      particle.style.height = `${7 + Math.random() * 8}px`;
      if (index % 4 === 0) particle.style.borderRadius = "50%";
      wave.append(particle);
    }
    link.classList.add("is-pulsing");
    burst.append(wave);
    const cleanup = setTimeout(() => {
      wave.remove();
      cleanups.delete(cleanup);
    }, 2500);
    cleanups.add(cleanup);
  }

  link.querySelector("svg").addEventListener("animationend", event => {
    if (event.animationName === "star-pulse") link.classList.remove("is-pulsing");
  });
  for (const target of [hero, icon]) {
    target.addEventListener("animationend", event => {
      if (event.animationName === "download-hop") target.classList.remove("is-hopping");
    });
  }
  icon.addEventListener("pointerenter", () => hop(icon));

  function onHoverOrFocus(target, animate) {
    target.addEventListener("pointerenter", animate);
    target.addEventListener("focus", () => {
      if (target.matches(":focus-visible")) animate();
    });
  }
  onHoverOrFocus(hero.querySelector("#download-link"), () => hop(hero));
  onHoverOrFocus(download, () => hop(icon));
  onHoverOrFocus(link, celebrate);
  reducedMotion.addEventListener("change", finish);
})();
