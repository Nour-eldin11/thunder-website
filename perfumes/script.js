(() => {
  const toggle = document.querySelector('.menu-toggle');
  const menu = document.querySelector('#mobile-menu');
  toggle.addEventListener('click', () => {
    const opening = menu.hidden;
    menu.hidden = !opening;
    toggle.setAttribute('aria-expanded', String(opening));
    toggle.setAttribute('aria-label', opening ? 'إغلاق القائمة' : 'فتح القائمة');
  });
  menu.querySelectorAll('a').forEach(link => link.addEventListener('click', () => {
    menu.hidden = true;
    toggle.setAttribute('aria-expanded', 'false');
    toggle.setAttribute('aria-label', 'فتح القائمة');
  }));
  document.querySelector('#year').textContent = new Date().getFullYear();
  if (!('IntersectionObserver' in window) || !window.matchMedia) return;
  const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
  if (motion.matches) return;
  const items = [...document.querySelectorAll('.reveal')];
  const observer = new IntersectionObserver((entries, instance) => entries.forEach(entry => {
    if (!entry.isIntersecting) return;
    entry.target.classList.remove('is-hidden');
    instance.unobserve(entry.target);
  }), {threshold: .08});
  items.forEach(item => { item.classList.add('is-hidden'); observer.observe(item); });
  motion.addEventListener?.('change', event => {
    if (!event.matches) return;
    items.forEach(item => item.classList.remove('is-hidden'));
    observer.disconnect();
  });
})();
