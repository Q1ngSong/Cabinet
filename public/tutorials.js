(() => {
  const guides = document.querySelector("#tutorials");
  const toggle = document.querySelector(".tutorial-heading");
  const intro = document.querySelector("#demo-video");
  const video = document.querySelector("#lesson-video");
  const lessons = guides.querySelectorAll(".lesson");
  const title = document.querySelector("#lesson-title");
  const description = document.querySelector("#lesson-description");
  const picker = document.querySelector("#lesson-picker");
  const menu = document.querySelector("#lesson-menu");
  const list = document.querySelector("#lesson-list");
  const prev = document.querySelector("#lesson-prev");
  const next = document.querySelector("#lesson-next");
  let current = 0;

  // Keep the poster and an accessible play button until playback succeeds.
  function setupPlayer(player, other, button) {
    player.controls = false;
    button.hidden = false;
    button.addEventListener("click", () => playVideo(player));
    player.addEventListener("play", () => other.pause());
    player.addEventListener("play", () => {
      player.controls = true;
      if (document.activeElement === button) player.focus({ preventScroll: true });
      button.hidden = true;
    }, { once: true });
  }

  function modifiedClick(event) {
    return event.ctrlKey || event.shiftKey || event.metaKey || event.altKey;
  }

  function playVideo(player) {
    player.play().catch(() => player.focus({ preventScroll: true }));
  }

  document.querySelector(".watch").addEventListener("click", event => {
    if (!modifiedClick(event)) playVideo(intro);
  });
  setupPlayer(intro, video, document.querySelector(".quick-play"));
  setupPlayer(video, intro, document.querySelector(".lesson-play"));

  // Visibility changes may resume playback, but a manual pause should stick.
  const reduceMotion = matchMedia("(prefers-reduced-motion: reduce)");
  const minimumVisibility = 0.5;
  let resume = true;
  let visible = false;
  function updatePlayback() {
    if (guides.hidden || !visible || document.hidden) {
      if (!video.paused) {
        resume = true;
        video.pause();
      }
    } else if (resume && video.paused && !video.ended && !reduceMotion.matches) {
      resume = false;
      // A browser may block autoplay. Leave the play button available.
      video.play().catch(() => {});
    }
  }
  video.addEventListener("play", () => { resume = false; });

  function setExpanded(expanded) {
    guides.hidden = !expanded;
    toggle.setAttribute("aria-expanded", String(expanded));
    if (!expanded) setPickerOpen(false);
    updatePlayback();
  }
  setExpanded(location.hash === "#tutorials");
  toggle.hidden = false;
  toggle.addEventListener("click", () => {
    setExpanded(guides.hidden);
    if (!guides.hidden) guides.scrollIntoView({ block: "nearest" });
  });
  addEventListener("hashchange", () => {
    if (location.hash !== "#tutorials") return;
    setExpanded(true);
    guides.scrollIntoView();
  });

  const observer = new IntersectionObserver(entries => {
    visible = entries[entries.length - 1].intersectionRatio >= minimumVisibility;
    updatePlayback();
  }, { threshold: minimumVisibility });
  observer.observe(video);
  document.addEventListener("visibilitychange", updatePlayback);

  function setPickerOpen(open) {
    if (!open && list.contains(document.activeElement)) menu.focus({ preventScroll: true });
    list.hidden = !open;
    menu.setAttribute("aria-expanded", String(open));
  }

  function closeOutsidePicker(event) {
    if (!list.hidden && !picker.contains(event.target)) setPickerOpen(false);
  }

  prev.hidden = next.hidden = menu.hidden = false;
  list.hidden = true;
  menu.addEventListener("click", () => setPickerOpen(list.hidden));
  document.addEventListener("click", closeOutsidePicker);
  document.addEventListener("focusin", closeOutsidePicker);
  picker.addEventListener("keydown", event => {
    if (event.key === "Escape") setPickerOpen(false);
  });

  function play(index) {
    const lesson = lessons[index];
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
      video.poster = lesson.querySelector("img").src;
      video.src = lesson.href;
    }
    playVideo(video);
  }

  function selectLesson(index) {
    setPickerOpen(false);
    play(index);
    const { top, bottom } = video.getBoundingClientRect();
    if (top < document.querySelector(".site-header").offsetHeight || bottom > innerHeight) {
      document.querySelector(".lesson-bar").scrollIntoView({ block: "start" });
    }
  }

  prev.addEventListener("click", () => selectLesson(current - 1));
  next.addEventListener("click", () => selectLesson(current + 1));
  const shortcutDemo = document.querySelector(".shortcut-demo");
  shortcutDemo.addEventListener("click", event => {
    if (modifiedClick(event)) return;
    const index = Array.from(lessons).findIndex(lesson => lesson.href === shortcutDemo.href);
    if (index < 0) return;
    event.preventDefault();
    setExpanded(true);
    selectLesson(index);
  });
  lessons.forEach((lesson, index) => {
    lesson.addEventListener("click", event => {
      if (modifiedClick(event)) return;
      event.preventDefault();
      selectLesson(index);
    });
  });
  video.addEventListener("ended", () => {
    if (!guides.hidden && current + 1 < lessons.length) play(current + 1);
  });
})();
