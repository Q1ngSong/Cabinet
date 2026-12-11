
// Add named entries here; image paths are relative to this bundled page. Empty images stay placeholders.
const CONFIG = {
  repo:'Q1ngSong/Cabinet',
  // Support can open before community QR codes are available.
  communityEnabled:false,
  supportEnabled:true,
  communityCodes:[
    {image:''},
    {image:''},
    {image:''}
  ],
  donationCodes:[
    {name:'PayPal',image:'assets/paypal-qr.svg',url:'https://www.paypal.com/ncp/payment/5C4BVEHHGBEJJ'},
    {nameKey:'help.wechat',image:'assets/wechat-pay.jpg',imageClass:'wechat-qr',hint:'help.wechatHint'},
    {nameKey:'help.alipay',image:'assets/alipay.jpg',imageClass:'alipay-qr',hint:'help.alipayHint'}
  ],
  language:window.__cabinetHelp?.language || 'en'
};
const SNAPSHOT = {date:'2026-10-27',users:[{login:'Q1ngS0ng',avatar_url:'https://avatars.githubusercontent.com/u/82202173?v=4',type:'User'}]};
const CACHE_KEY = 'cabinet-contributors-v1:' + CONFIG.repo;
const byId = id => document.getElementById(id);
const selectedCodes = {community:0,donation:0};

function codeName(entry,index,kind) {
  return entry.name || (entry.nameKey ? tr(entry.nameKey) : tr(kind === 'community' ? 'help.communityNumber' : 'help.paymentNumber',index+1));
}
function renderCodes(kind) {
  const entries = CONFIG[kind + 'Codes'];
  selectedCodes[kind] = Math.max(0,Math.min(selectedCodes[kind],entries.length-1));
  if(kind === 'donation') {
    const methods = byId('donation-methods');methods.replaceChildren();
    methods.hidden = entries.length < 2;
    entries.forEach((entry,index) => {
      const button = document.createElement('button');button.type = 'button';
      button.textContent = codeName(entry,index,kind);button.setAttribute('aria-controls','donation-qr');
      button.addEventListener('click',() => { selectedCodes.donation = index;showCode('donation'); });
      methods.append(button);
    });
  } else {
    const picker = byId(kind + '-select');picker.replaceChildren();
    entries.forEach((entry,index) => {
      const option = document.createElement('option');option.value = index;
      option.textContent = codeName(entry,index,kind);picker.append(option);
    });
    picker.disabled = entries.length < 2;
    picker.closest('.qr-picker').hidden = entries.length < 2;
    picker.value = String(selectedCodes[kind]);
  }
  showCode(kind);
}
function showCode(kind) {
  const index = selectedCodes[kind], entry = CONFIG[kind + 'Codes'][index];
  const host = byId(kind + '-qr');
  const name = entry ? codeName(entry,index,kind) : tr(kind === 'community' ? 'help.communityCode' : 'help.paymentCode');
  if(kind === 'donation') {
    byId('donation-methods').querySelectorAll('button').forEach((button,i) => button.setAttribute('aria-pressed',String(i === index)));
    const link = byId('payment-link');
    const hint = byId('payment-hint');
    hint.textContent = tr(entry?.hint || '');hint.hidden = !hint.textContent;
    link.hidden = !/^https:\/\//.test(entry?.url || '');
    link.removeAttribute('href');
    if(!link.hidden) {
      link.href = entry.url;
      link.textContent = tr('help.supportVia',name);
    }
  }
  const placeholder = document.createElement('span');placeholder.textContent = name;
  const hint = document.createElement('small');hint.textContent = tr('help.imagePlaceholder');
  const icon = document.createElementNS('http://www.w3.org/2000/svg','svg');
  icon.setAttribute('aria-hidden','true');
  const use = document.createElementNS(icon.namespaceURI,'use');use.setAttribute('href','#image');icon.append(use);
  host.replaceChildren(icon,placeholder,hint);
  host.setAttribute('aria-label',name + ' · ' + tr('help.imagePlaceholder'));
  if(!entry?.image) return;
  hint.textContent = tr('help.loadingImage');
  const image = document.createElement('img');image.alt = name;
  image.className = entry.imageClass || '';
  image.addEventListener('load',() => {
    // A late image must never replace the code the user has since selected.
    if(!host.contains(hint)) return;
    host.replaceChildren(image);host.setAttribute('aria-label',name);
  });
  image.addEventListener('error',() => {
    if(!host.contains(hint)) return;
    hint.textContent = tr('help.imageUnavailable');host.setAttribute('aria-label',name + ' · ' + hint.textContent);
  });
  image.src = entry.image;
}
const tabs = [...document.querySelectorAll('[role="tab"]')];
let currentTab = 'thanks';
let refreshing = false;
let retryAfter = 0;
let saved = SNAPSHOT;
try { const cache = JSON.parse(localStorage.getItem(CACHE_KEY)); if(cache && Array.isArray(cache.users) && typeof cache.date === 'string') saved = cache; } catch {}

function validUsers(users) {
  const seen = new Set();
  return users.filter(user => user && user.type === 'User' && typeof user.login === 'string' && /^[a-z\d](?:[a-z\d-]{0,38})$/i.test(user.login) && !seen.has(user.login.toLowerCase()) && seen.add(user.login.toLowerCase()));
}
function renderChangelog() {
  const entries = window.__cabinetHelp.content.changelog;
  const host = byId('changelog-entries');host.replaceChildren();
  const version = window.__cabinetHelp?.version;
  byId('changelog-version').textContent = version ? tr('help.currentVersionLabel',version) : '';
  byId('changelog-version').hidden = !version;
  byId('changelog-empty').hidden = entries.length > 0;
  for(const entry of entries) {
    const article = document.createElement('article');article.className = 'changelog-entry';
    const heading = document.createElement('header');heading.className = 'release-heading';
    const title = document.createElement('h3');title.textContent = entry.version || tr('help.thisUpdate');
    heading.append(title);
    if(version && (!entry.version || entry.version === version)) {
      const badge = document.createElement('span');badge.className = 'release-badge';
      badge.textContent = entry.version ? tr('help.currentVersion') : version;heading.append(badge);
    }
    if(entry.date) {
      const date = document.createElement('time');date.dateTime = entry.date;
      date.textContent = new Date(entry.date + 'T00:00:00').toLocaleDateString(CONFIG.language,{year:'numeric',month:'long',day:'numeric'});
      heading.append(date);
    }
    const list = document.createElement('ul');list.className = 'release-changes';
    for(const change of entry.changes) {
      const item = document.createElement('li');item.textContent = change;list.append(item);
    }
    article.append(heading,list);host.append(article);
  }
}
function renderContributors(users) {
  const people = validUsers(users);
  byId('contributors').replaceChildren();
  byId('contributor-count').textContent = people.length ? tr('help.contributorCount',people.length) : '';
  for(const user of people) {
    const link = document.createElement('a');link.className = 'contributor';link.href = 'https://github.com/' + encodeURIComponent(user.login);link.target = '_blank';link.rel = 'noopener noreferrer';link.setAttribute('aria-label',tr('help.viewContributor',user.login));
    const avatar = document.createElement('span');avatar.className = 'avatar';avatar.textContent = user.login.slice(0,1).toUpperCase();avatar.setAttribute('aria-hidden','true');
    if(typeof user.avatar_url === 'string' && /^https:\/\/avatars\.githubusercontent\.com\//.test(user.avatar_url)) { const image = document.createElement('img');image.src = user.avatar_url;image.alt = '';image.referrerPolicy = 'no-referrer';image.addEventListener('error',() => image.remove());avatar.append(image); }
    const details = document.createElement('span');details.className = 'person';const name = document.createElement('strong');name.textContent = user.login;const caption = document.createElement('small');caption.textContent = tr('help.codeContributor');details.append(name,caption);link.append(avatar,details);byId('contributors').append(link);
  }
}
function dateLabel(value) { const date = new Date(value);return Number.isNaN(date.getTime()) ? tr('help.lastUpdate') : date.toLocaleDateString(CONFIG.language,{month:'numeric',day:'numeric'}); }
async function refreshContributors() {
  if(refreshing) return;
  if(Date.now() < retryAfter) { showSyncStatus('help.rateLimited',true);return; }
  refreshing = true;const refresh = byId('refresh-contributors');refresh.disabled = true;refresh.classList.add('loading');showSyncStatus();
  const controller = new AbortController();const timeout = setTimeout(() => controller.abort(),12000);
  try {
    const users = [];let page = 1;
    // Fetch every page before replacing the saved list, so a failed later page cannot truncate it.
    while(true) {
      const response = await fetch('https://api.github.com/repos/' + CONFIG.repo + '/contributors?per_page=100&page=' + page,{headers:{Accept:'application/vnd.github+json'},signal:controller.signal,cache:'no-cache',credentials:'omit'});
      if(response.status === 403 || response.status === 429) {
        const reset = Number(response.headers.get('x-ratelimit-reset')) * 1000;
        const wait = Number(response.headers.get('retry-after')) * 1000;
        retryAfter = Math.max(Date.now() + (wait || 60000),Number.isFinite(reset) ? reset : 0);
        throw new Error('rate');
      }
      if(response.status === 204) break;
      if(!response.ok) throw new Error('network');
      const batch = await response.json();if(!Array.isArray(batch)) throw new Error('format');users.push(...batch);
      if(batch.length < 100) break;
      page++;
    }
    saved = {date:new Date().toISOString(),users:validUsers(users)};renderContributors(saved.users);
    try { localStorage.setItem(CACHE_KEY,JSON.stringify(saved)); } catch {}
    showSyncStatus(saved.users.length ? '' : 'help.noContributors');
  } catch(error) {
    showSyncStatus(error.message === 'rate' ? 'help.rateLimited' : 'help.refreshUnavailable',true);
  } finally { clearTimeout(timeout);refreshing = false;refresh.disabled = false;refresh.classList.remove('loading'); }
}
let chapters = [...document.querySelectorAll('.readme-chapter')];
let chapterButtons = [...document.querySelectorAll('[data-guide-chapter]')];
let activeChapter = 1;
let matchingChapters = chapters.map((_,index) => index);
function showChapter(index,moveFocus = false) {
  activeChapter = index;
  chapters.forEach((chapter,i) => { chapter.hidden = i !== index; });
  chapterButtons.forEach((button,i) => { if(i === index) button.setAttribute('aria-current','page');else button.removeAttribute('aria-current'); });
  byId('guide-chapter-select').value = String(index);
  byId('readme-content').scrollTop = 0;
  byId('guide-position').textContent = String(index+1).padStart(2,'0') + ' / ' + chapters.length;
  const position = matchingChapters.indexOf(index);
  byId('guide-previous').disabled = position <= 0;
  byId('guide-next').disabled = position < 0 || position >= matchingChapters.length-1;
  byId('guide-empty').hidden = index >= 0;
  if(index < 0) byId('guide-position').textContent = tr('help.noMatches');
  if(moveFocus) byId('readme-content').focus({preventScroll:true});
}
function searchGuide() {
  const query = byId('guide-search').value.trim().toLocaleLowerCase();
  const terms = query.split(/\s+/).filter(Boolean);
  matchingChapters = chapters.flatMap((chapter,index) => terms.every(term => chapter.textContent.toLocaleLowerCase().includes(term)) ? [index] : []);
  chapterButtons.forEach((button,index) => { button.hidden = !matchingChapters.includes(index); });
  [...byId('guide-chapter-select').options].forEach((option,index) => { option.hidden = !matchingChapters.includes(index);option.disabled = option.hidden; });
  byId('guide-match-count').textContent = query ? tr('help.matchingChapters',matchingChapters.length) : tr('help.allChapters',chapters.length);
  byId('guide-clear').hidden = !query;
  if(!matchingChapters.includes(activeChapter)) showChapter(matchingChapters[0] ?? -1);
  else showChapter(activeChapter);
}
chapterButtons.forEach((button,index) => button.addEventListener('click',() => showChapter(index)));
byId('guide-search').addEventListener('input',searchGuide);
byId('guide-chapter-select').addEventListener('change',event => showChapter(Number(event.target.value)));
for(const id of ['guide-clear','guide-reset-search']) byId(id).addEventListener('click',() => { byId('guide-search').value = '';searchGuide();byId('guide-search').focus(); });
byId('guide-previous').addEventListener('click',() => showChapter(matchingChapters[matchingChapters.indexOf(activeChapter)-1],true));
byId('guide-next').addEventListener('click',() => showChapter(matchingChapters[matchingChapters.indexOf(activeChapter)+1],true));


let supportCloseTimer;
let supportBurstTimer;
let supportScrollTimer;
function finishSupportCelebration() {
  clearTimeout(supportBurstTimer);
  byId('panel-community').classList.remove('celebrating-support');
  byId('support-button').classList.remove('celebrating');
  byId('support-burst').replaceChildren();
}
function resetSupport() {
  clearTimeout(supportCloseTimer);clearTimeout(supportScrollTimer);finishSupportCelebration();
  byId('donation').hidden = true;byId('donation').inert = true;byId('donation').classList.remove('is-open');
  byId('support-button').setAttribute('aria-expanded','false');
}
function celebrateSupport() {
  const burst = byId('support-burst');finishSupportCelebration();
  if(reduceMotion()) return;
  byId('panel-community').classList.add('celebrating-support');
  const translations = ["zh-Hans", "en", "fr", "es", "de", "it", "pt", "ja", "ko", "ar", "hi", "ru", "id", "tr"]
    .map(language => [tr('help.gratitude.' + language),language]);
  // Keep the App language visible longer than the other six thanks.
  const locale = (CONFIG.language || navigator.languages?.[0] || navigator.language || document.documentElement.lang || 'en').toLowerCase().split(/[-_]/)[0];
  const preferred = translations.find(([,language]) => language.toLowerCase().split('-')[0] === locale) || translations[1];
  const defaults = ['zh-Hans','en','fr','es','de','ja','ko'];
  const messages = [preferred,...defaults.filter(language => language !== preferred[1]).map(language => translations.find(entry => entry[1] === language))].slice(0,7);
  const positions = [[-136,-76],[-228,-35],[-59,-42],[-229,-100],[-58,-112],[-194,-160],[-100,-188]];
  const durations = [5200,1450,1800,2050,2350,2650,3000];
  byId('support-button').dataset.gratitudeLanguage = preferred[1];
  function placeParticle(element,x,y,duration,index) {
    element.style.setProperty('--spread-x',x+'px');element.style.setProperty('--spread-y',y+'px');element.style.setProperty('--start-x',(x*.12)+'px');
    element.style.setProperty('--dx',(x + (index % 2 ? -12 : 8))+'px');element.style.setProperty('--dy',(y - (index === 0 ? 50 : 70))+'px');element.style.setProperty('--duration',duration+'ms');burst.append(element);
  }
  messages.forEach(([word,language],index) => {
    const [x,y] = positions[index];
    const label = document.createElement('span');label.className = 'gratitude-word' + (index === 0 ? ' current-language' : index % 2 ? ' muted' : '');label.textContent = word;label.lang = language;label.dir = 'auto';
    placeParticle(label,x,y,durations[index],index);
  });
  [['🙏',-35,-170,2100],['🥹',-264,-132,2800],['😄',-164,-22,1750]].forEach(([emoji,x,y,duration],index) => {
    const particle = document.createElement('span');particle.className = 'gratitude-emoji';particle.textContent = emoji;
    placeParticle(particle,x,y,duration,index+1);
  });
  const colors = ['#b94a3e','#b99b6a','#7f9392','#b7ada3','#d18668'];
  for(let i=0;i<16;i++) {
    const piece = document.createElement('span');piece.className = 'confetti';
    piece.style.setProperty('--dx',(-125+(i*47)%155)+'px');piece.style.setProperty('--dy',(-52-(i*31)%92)+'px');piece.style.setProperty('--spin',((i%2 ? 1 : -1)*(90+i*37))+'deg');piece.style.setProperty('--color',colors[i%colors.length]);
    if(i%3 === 0) { piece.style.width = '4px';piece.style.height = '4px';piece.style.borderRadius = '50%'; }
    burst.append(piece);
  }
  byId('support-button').classList.add('celebrating');
  supportBurstTimer = setTimeout(finishSupportCelebration,Math.max(...durations)+400);
}
function setSupportExpanded(expanded) {
  clearTimeout(supportCloseTimer);clearTimeout(supportBurstTimer);clearTimeout(supportScrollTimer);
  const panel = byId('donation');const reduced = reduceMotion();
  byId('support-button').setAttribute('aria-expanded',String(expanded));
  if(expanded) {
    panel.hidden = false;panel.inert = false;
    requestAnimationFrame(() => requestAnimationFrame(() => {
      if(byId('support-button').getAttribute('aria-expanded') !== 'true') return;
      panel.classList.add('is-open');celebrateSupport();
      supportScrollTimer = setTimeout(() => byId('panels').scrollTo({top:byId('panels').scrollHeight,behavior:reduced ? 'instant' : 'smooth'}),reduced ? 0 : 180);
    }));
  } else {
    panel.inert = true;panel.classList.remove('is-open');finishSupportCelebration();
    if(reduced) panel.hidden = true;
    else supportCloseTimer = setTimeout(() => { if(byId('support-button').getAttribute('aria-expanded') === 'false') panel.hidden = true; },430);
  }
}

function applyCommunitySupportAvailability() {
  const tab = byId('tab-community');
  tab.disabled = !CONFIG.communityEnabled && !CONFIG.supportEnabled;
  tab.setAttribute('aria-disabled',String(tab.disabled));
  tab.textContent = tr(CONFIG.communityEnabled ? 'help.communitySupport' : 'help.support');
  byId('community-title').textContent = tr(CONFIG.communityEnabled ? 'help.communityTitle' : 'help.supportTitle');
  byId('community-intro').textContent = tr(CONFIG.communityEnabled ? 'help.communityIntro' : 'help.supportIntro');
  byId('community-codes').hidden = !CONFIG.communityEnabled;
  byId('support-section').hidden = !CONFIG.supportEnabled;
  if(!CONFIG.supportEnabled) resetSupport();
  if(tab.disabled) tab.title = tr('help.comingLater');
  else tab.removeAttribute('title');
  if(tab.disabled && currentTab === 'community') { resetSupport();selectTab('thanks',true); }
}
function selectTab(name,focus = false) {
  if(!tabs.some(tab => tab.id === 'tab-' + name) || (name === 'community' && !CONFIG.communityEnabled && !CONFIG.supportEnabled)) return;
  if(currentTab === 'community' && name !== 'community') finishSupportCelebration();
  currentTab = name;
  document.querySelector('.dialog').classList.toggle('guide-open',name === 'guide');
  tabs.forEach(tab => { const selected = tab.id === 'tab-' + name;tab.setAttribute('aria-selected',String(selected));tab.tabIndex = selected ? 0 : -1;byId(tab.getAttribute('aria-controls')).hidden = !selected;if(selected && focus) tab.focus(); });
  byId('panels').scrollTop = 0;
  if(name === 'thanks') refreshContributors();
}
function closeDialog() { resetSupport();nativeMessage({close:true}); }
byId('close-dialog').addEventListener('click',closeDialog);
byId('start-tutorial').addEventListener('click',() => nativeMessage({tutorial:true}));
tabs.forEach(tab => {
  tab.addEventListener('click',() => selectTab(tab.id.slice(4)));
  tab.addEventListener('keydown',event => {
    const available = tabs.filter(item => !item.disabled), index = available.indexOf(tab);
    let next;
    if(event.key === 'ArrowRight') next = (index+1)%available.length;
    if(event.key === 'ArrowLeft') next = (index+available.length-1)%available.length;
    if(event.key === 'Home') next = 0;
    if(event.key === 'End') next = available.length-1;
    if(next !== undefined) { event.preventDefault();selectTab(available[next].id.slice(4),true); }
  });
});
document.addEventListener('keydown',event => {
  if(event.key === 'Escape') { event.preventDefault();closeDialog(); }
  if(event.key === 'Tab') {
    const focusables = [...document.querySelector('.dialog').querySelectorAll('a[href],button:not([disabled]),input,select,[tabindex="0"]')].filter(element => element.tabIndex >= 0 && element.getClientRects().length);
    const first = focusables[0],last = focusables[focusables.length-1];
    if(event.shiftKey && document.activeElement === first) { event.preventDefault();last.focus(); }
    else if(!event.shiftKey && document.activeElement === last) { event.preventDefault();first.focus(); }
  }
});
byId('refresh-contributors').addEventListener('click',refreshContributors);
byId('support-button').addEventListener('click',() => setSupportExpanded(byId('support-button').getAttribute('aria-expanded') !== 'true'));
byId('community-select').addEventListener('change',event => {
  selectedCodes.community = Number(event.target.value);showCode('community');
});
renderContributors(saved.users);
translateDocument();
buildGuide();
renderCodes('community');renderCodes('donation');
window.updateHelpEnvironment(window.__cabinetHelp || {language:CONFIG.language,dark:false,reduceMotion:false});
// Apply this once: appearance/language updates must preserve the user's selected tab.
const initialTab = window.__cabinetHelp?.initialTab;
selectTab(['thanks','guide','changelog'].includes(initialTab) ? initialTab : 'thanks');
byId('tab-' + currentTab).focus({preventScroll:true});
