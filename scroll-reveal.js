/* Reveal content as it enters the viewport, while leaving it visible without JS. */
(() => {
  'use strict';
  if (!('IntersectionObserver' in window) || !window.matchMedia) return;
  const motion = window.matchMedia('(prefers-reduced-motion: reduce)');
  if (motion.matches) return;

  const selectors = [
    '.ticker-inner', '.section-heading', '.category', '.product',
    '.notice', '.story-photo', '.story-grid > div:last-child',
    '.contact-grid', '.footer-grid'
  ];
  const targets = [...document.querySelectorAll(selectors.join(','))];
  const observer = new IntersectionObserver((entries, instance) => {
    entries.forEach(entry => {
      if (!entry.isIntersecting) return;
      entry.target.classList.add('is-visible');
      instance.unobserve(entry.target);
    });
  }, { threshold: 0.08, rootMargin: '0px 0px -30px 0px' });

  targets.forEach(element => {
    element.classList.add('reveal-on-scroll');
    observer.observe(element);
  });
  motion.addEventListener?.('change', event => {
    if (!event.matches) return;
    targets.forEach(element => element.classList.add('is-visible'));
    observer.disconnect();
  });
})();
