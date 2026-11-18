'use strict';

const routeButtons = [...document.querySelectorAll('[data-route]')];
const routeOptions = routeButtons.map(button => {
  const name = button.dataset.route;
  return {
    button,
    details: document.getElementById(`detail-${name}`),
    map: document.getElementById(`map-${name}`),
  };
});

for (const selected of routeOptions) {
  selected.button.addEventListener('click', () => {
    if (selected.button.getAttribute('aria-pressed') === 'true') return;

    for (const option of routeOptions) {
      const active = option === selected;
      option.button.setAttribute('aria-pressed', String(active));
      option.details.hidden = !active;
      option.map.hidden = !active;
      option.map.classList.toggle('entering', active);
    }
  });
}

document.querySelector('.route-options').hidden = false;
