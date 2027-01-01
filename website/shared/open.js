'use strict';

const byId = id => document.getElementById(id);
const profile = location.pathname === '/profile/';
const valid = profile ? /^[a-f0-9]{32}$/ : /^[A-Z2-7]{26}(?:\.[A-Z2-7]{26})?$/;
const android = /Android/i.test(navigator.userAgent);
const manual = new URLSearchParams(location.search).has('manual');
const invalidMessage = byId('info').textContent;
const openButton = byId('open');
let pending = false;

function tryOpen() {
  if (!pending || document.visibilityState !== 'visible') return;
  pending = false;
  openButton.click();
}

function showLink() {
  const key = location.hash.slice(1);
  pending = false;
  byId('actions').hidden = true;
  byId('manual').hidden = true;
  byId('manual').value = '';
  byId('copy').textContent = 'Скопировать ссылку';
  byId('info').textContent = invalidMessage;
  openButton.removeAttribute('href');
  if (!valid.test(key)) return;

  const route = profile ? 'profile?id=' : 'list?key=';
  const base = location.origin + location.pathname;
  const link = base + '#' + key;
  // Stay on the manual page if Android cannot resolve the intent.
  const fallback = encodeURIComponent(base + '?manual=1#' + key);
  openButton.href = 'intent://aniparser/' + route + key +
    '#Intent;scheme=app;package=ru.aniparser.aniparser_mobile;S.browser_fallback_url=' + fallback + ';end';
  byId('info').textContent = profile
    ? 'Откройте профиль в приложении. Если хотите подружиться, нажмите «Добавить в друзья».'
    : 'Откройте подборку в приложении, чтобы посмотреть аниме и заметки к ним.';
  byId('actions').hidden = false;
  byId('copy').onclick = async () => {
    try {
      await navigator.clipboard.writeText(link);
      byId('copy').textContent = 'Ссылка скопирована';
    } catch {
      const input = byId('manual');
      input.value = link;
      input.hidden = false;
      input.select();
    }
  };
  pending = android && !manual && window.top === window.self;
  tryOpen();
}

document.addEventListener('visibilitychange', tryOpen);
window.addEventListener('hashchange', showLink);
showLink();
