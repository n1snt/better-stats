// Without JS the links simply jump to articles in the page.
const links = [...document.querySelectorAll('.picker a')];
function select(active) {
  for (const link of links) {
    document.querySelector(link.hash).hidden = link !== active;
    if (link === active) link.setAttribute('aria-current', 'true');
    else link.removeAttribute('aria-current');
  }
}
function fromURL() {
  select(links.find(link => link.hash === location.hash) || links[0]);
}
links.forEach(link => link.addEventListener('click', event => {
  if (event.metaKey || event.ctrlKey || event.shiftKey || event.altKey) return;
  event.preventDefault();
  history.replaceState(null, '', link.hash);
  select(link);
}));
fromURL();
window.addEventListener('hashchange', fromURL);
