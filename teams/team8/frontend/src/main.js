const backend = import.meta.env.VITE_TEAM_API_URL || 'http://localhost:8008';
const roles = { student: 'دانش‌آموز', consultant: 'مشاور', professor: 'مدرس', admin: 'مدیر' };
const element = id => document.getElementById(id);
const service = new URLSearchParams(location.search).get('service');
const query = service ? '?' + new URLSearchParams({ service }) : '';

element('login').href = backend + '/app' + query;
element('logout').href = backend + '/auth/logout';

async function loadProfile() {
  try {
    const response = await fetch(backend + '/api/me' + query, { credentials: 'include' });
    if (response.status === 401) {
      element('status').textContent = 'برای استفاده از این سرویس وارد حساب خود شوید.';
      element('login').hidden = false;
      return;
    }
    if (response.status === 403) {
      element('status').textContent = 'شما به این سرویس دسترسی ندارید.';
      element('logout').hidden = false;
      return;
    }
    if (!response.ok) throw new Error('Profile request failed');
    const user = await response.json();
    element('service').textContent = user.service;
    element('name').textContent = user.name;
    element('role').textContent = roles[user.role] || user.role;
    element('team').textContent = user.team.toLocaleString('fa-IR');
    element('panel').href = user.panel_url;
    element('status').textContent = 'ورود شما تأیید شد.';
    element('profile').hidden = false;
    element('logout').hidden = false;
  } catch {
    element('status').textContent = 'ارتباط با سرویس برقرار نشد. صفحه را دوباره بارگذاری کنید.';
  }
}

window.addEventListener('pageshow', event => {
  if (event.persisted) location.reload();
});
loadProfile();
