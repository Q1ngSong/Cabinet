(() => {
  const link = document.querySelector(".star-link");
  const burst = document.querySelector(".star-burst");
  const reducedMotion = matchMedia("(prefers-reduced-motion: reduce)");
  const cleanups = new Set();

  function finish() {
    cleanups.forEach(timer => clearTimeout(timer));
    cleanups.clear();
    burst.replaceChildren();
    link.classList.remove("is-pulsing");
  }

  function celebrate() {
    if (reducedMotion.matches) return;
    if (!link.classList.contains("is-pulsing")) link.classList.add("is-pulsing");
    const wave = document.createElement("span");
    wave.className = "star-wave";
    burst.append(wave);
    const rect = link.getBoundingClientRect();
    const center = rect.left + rect.width / 2;
    const spread = Math.min(260, center - 24, innerWidth - center - 24);
    const wordSpread = Math.min(180, center - 64, innerWidth - center - 64);
    const downward = Math.max(0, Math.min(160, innerHeight - rect.top - 32));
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
    words.forEach((word, index) => {
      const particle = document.createElement("span");
      particle.className = "star-thanks";
      particle.textContent = word;
      const angle = Math.random() * Math.PI * 2;
      const distance = 70 + Math.random() * 110;
      particle.style.setProperty("--x", `${Math.cos(angle) * Math.min(distance, wordSpread)}px`);
      particle.style.setProperty("--y", `${Math.sin(angle) * Math.min(distance, Math.sin(angle) > 0 ? downward : 180)}px`);
      particle.style.setProperty("--spin", `${Math.random() * 36 - 18}deg`);
      particle.style.setProperty("--duration", `${index === 0 ? 2400 : 1600 + index * 160}ms`);
      particle.style.fontFamily = fonts[Math.floor(Math.random() * fonts.length)];
      particle.style.fontSize = `${12 + Math.random() * 6}px`;
      particle.style.fontWeight = Math.random() > .5 ? "600" : "450";
      wave.append(particle);
    });
    const colors = ["#d3a34e", "#e09175", "#82aaa1", "#aaa0c9", "#edc673"];
    for (let index = 0; index < 44; index++) {
      const particle = document.createElement("span");
      particle.className = "star-confetti";
      const angle = Math.random() * Math.PI * 2;
      const distance = 100 + Math.random() * 220;
      particle.style.setProperty("--x", `${Math.cos(angle) * Math.min(distance, spread)}px`);
      particle.style.setProperty("--y", `${Math.sin(angle) * Math.min(distance, Math.sin(angle) > 0 ? downward : 320)}px`);
      particle.style.setProperty("--spin", `${Math.random() * 720 - 360}deg`);
      particle.style.setProperty("--duration", `${1600 + Math.random() * 800}ms`);
      particle.style.setProperty("--color", colors[Math.floor(Math.random() * colors.length)]);
      particle.style.width = `${3 + Math.random() * 4}px`;
      particle.style.height = `${7 + Math.random() * 8}px`;
      if (index % 4 === 0) particle.style.borderRadius = "50%";
      wave.append(particle);
    }
    const cleanup = setTimeout(() => {
      wave.remove();
      cleanups.delete(cleanup);
    }, 2500);
    cleanups.add(cleanup);
  }

  link.querySelector("svg").addEventListener("animationend", event => {
    if (event.animationName === "star-pulse") link.classList.remove("is-pulsing");
  });
  link.addEventListener("pointerenter", celebrate);
  link.addEventListener("focus", () => {
    if (link.matches(":focus-visible")) celebrate();
  });
  reducedMotion.addEventListener("change", finish);
})();
