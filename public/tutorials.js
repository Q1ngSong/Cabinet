(() => {
  const video = document.querySelector("#demo-video");
  const lessons = [...document.querySelectorAll(".tutorials .lesson")];
  const title = document.querySelector("#lesson-title");
  const description = document.querySelector("#demo-description");
  const continuous = document.querySelector("#continuous");
  const start = document.querySelector(".lesson-play");
  const picker = document.querySelector("#lesson-picker");
  const prev = document.querySelector("#lesson-prev");
  const next = document.querySelector("#lesson-next");
  let current = 0;

  // Show the poster without a loading spinner until the first play request.
  video.controls = false;
  start.hidden = false;
  document.querySelector(".lesson-controls").hidden = false;
  video.addEventListener("play", () => {
    video.controls = true;
    if (document.activeElement === start) video.focus({ preventScroll: true });
    start.hidden = true;
  }, { once: true });
  start.addEventListener("click", () => play(current));

  prev.addEventListener("click", () => play(current - 1));
  next.addEventListener("click", () => play(current + 1));

  function closePicker() {
    if (picker.contains(document.activeElement)) picker.querySelector("summary").focus({ preventScroll: true });
    picker.open = false;
  }
  document.addEventListener("click", event => {
    if (picker.open && !picker.contains(event.target)) closePicker();
  });
  picker.addEventListener("keydown", event => {
    if (event.key === "Escape") closePicker();
  });

  function play(index) {
    const lesson = lessons[index];
    if (picker.open) closePicker();
    if (index !== current) {
      lessons[current].removeAttribute("aria-current");
      lesson.setAttribute("aria-current", "true");
      current = index;
      prev.disabled = current === 0;
      next.disabled = current === lessons.length - 1;
      title.replaceChildren(lesson.querySelector(".lesson-no").cloneNode(true), " ", lesson.lastElementChild.textContent);
      description.textContent = lesson.dataset.hint;

      const previous = video.querySelector("track");
      const captions = previous.cloneNode();
      const mode = previous.track.mode;
      captions.src = lesson.href.replace(/\.mp4$/, ".vtt");
      previous.replaceWith(captions);
      captions.track.mode = mode;
      video.removeAttribute("poster");
      video.src = lesson.href;
    }
    video.play().catch(() => video.focus({ preventScroll: true }));
  }

  lessons.forEach((lesson, index) => {
    lesson.addEventListener("click", event => {
      if (event.ctrlKey || event.shiftKey || event.metaKey || event.altKey) return;
      event.preventDefault();
      play(index);
      const { top, bottom } = video.getBoundingClientRect();
      if (top < document.querySelector(".site-header").offsetHeight || bottom > innerHeight) {
        document.querySelector(".lesson-bar").scrollIntoView({ block: "start" });
      }
    });
  });
  video.addEventListener("ended", () => {
    if (continuous.checked && current + 1 < lessons.length) play(current + 1);
  });
})();
