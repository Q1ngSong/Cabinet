// The native L10n entry point supplies the selected language with English fallbacks.
function tr(key,...values) {
  const template = window.__cabinetHelp?.content?.strings[key] ?? key;
  return template.replace(/\{(\d+)\}/g,(token,index) => values[index] ?? token);
}
function translateDocument() {
  document.querySelectorAll('[data-i18n]').forEach(element => { element.textContent = tr(element.dataset.i18n); });
  for(const attribute of ['aria-label','title','placeholder']) {
    document.querySelectorAll('[data-i18n-' + attribute + ']').forEach(element => {
      element.setAttribute(attribute,tr(element.getAttribute('data-i18n-' + attribute)));
    });
  }
}
function nativeMessage(body) { window.webkit?.messageHandlers?.help?.postMessage(body); }
function reduceMotion() { return window.__cabinetHelp?.reduceMotion || matchMedia('(prefers-reduced-motion: reduce)').matches; }
function recordStatus(message) {
  return tr('help.recordStatus',tr(message),dateLabel(saved.date));
}
let syncMessage = '', syncShowsDate = false;
function showSyncStatus(message = '',withDate = false) {
  syncMessage = message;syncShowsDate = withDate;
  byId('sync-status').textContent = withDate ? recordStatus(message) : tr(message);
}
function buildGuide() {
  const guide = window.__cabinetHelp.content.guide;
  document.querySelector('.guide-source').href = 'https://github.com/Q1ngSong/Cabinet/blob/main/' + guide.source;
  const reader = byId('readme-content'), navigation = byId('guide-chapters'), select = byId('guide-chapter-select');
  reader.querySelectorAll('.readme-chapter').forEach(chapter => chapter.remove());
  navigation.replaceChildren();select.replaceChildren();
  guide.chapters.forEach((chapter,index) => {
    const number = String(index+1).padStart(2,'0');
    const article = document.createElement('article');article.className = 'readme-chapter';article.id = 'chapter-' + index;
    article.setAttribute('aria-label',chapter.title);article.dataset.chapter = index;
    const eyebrow = document.createElement('p');eyebrow.className = 'chapter-eyebrow';eyebrow.textContent = tr('help.userGuide');
    const position = document.createElement('span');position.textContent = number + ' / ' + guide.chapters.length;eyebrow.append(position);
    const title = document.createElement('h2');title.textContent = (index + 1) + '. ' + chapter.title;
    article.append(eyebrow,title);
    // Only trusted, bundled guide text is rendered as Markdown; API data uses textContent.
    const prose = document.createElement('div');prose.innerHTML = marked.parse(chapter.markdown);
    prose.querySelectorAll('a').forEach(link => {
      const href = link.getAttribute('href');
      const base = 'https://github.com/Q1ngSong/Cabinet/blob/main/' + guide.source;
      const url = new URL(href,base);
      if(url.protocol !== 'https:') { link.removeAttribute('href');return; }
      link.href = url.href;
      link.target = '_blank';link.rel = 'noopener noreferrer';
    });
    prose.querySelectorAll('table').forEach(table => { const wrap = document.createElement('div');wrap.className = 'readme-table';table.replaceWith(wrap);wrap.append(table); });
    article.append(prose);reader.insertBefore(article,byId('guide-empty'));
    const button = document.createElement('button');button.type = 'button';button.dataset.guideChapter = index;button.setAttribute('aria-controls',article.id);
    const counter = document.createElement('span');counter.textContent = number;button.append(counter,chapter.title.split(/[:：]/)[0]);
    button.addEventListener('click',() => showChapter(index));navigation.append(button);
    const option = document.createElement('option');option.value = index;option.textContent = number + ' · ' + chapter.title.split(/[:：]/)[0];select.append(option);
  });
  chapters = [...reader.querySelectorAll('.readme-chapter')];
  chapterButtons = [...navigation.querySelectorAll('button')];
  activeChapter = Math.min(Math.max(activeChapter,0),chapters.length-1);
  searchGuide();
}
window.updateHelpEnvironment = environment => {
  const changed = CONFIG.language !== environment.language;
  window.__cabinetHelp = environment;CONFIG.language = environment.language;
  document.documentElement.lang = CONFIG.language;
  document.title = tr('app.name');
  document.body.classList.toggle('dark',environment.dark);
  document.body.classList.toggle('reduce-motion',environment.reduceMotion);
  if(changed) {
    resetSupport();
    translateDocument();
    buildGuide();renderContributors(saved.users);
    showSyncStatus(syncMessage,syncShowsDate);
    renderCodes('community');renderCodes('donation');
  }
  renderChangelog();
  applyCommunitySupportAvailability();
};
