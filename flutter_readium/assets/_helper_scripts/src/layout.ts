/**
 * Whether the reflowable resource scrolls instead of paginating, read the way both toolkits read it
 * (`isScrollModeEnabled` in their `utils.js`): the `--USER__view` property they set on the root.
 */
export function isScrollModeEnabled(): boolean {
  if (window.readium?.isReflowable !== true) {
    return false;
  }

  const root = document.documentElement;
  const inline = root.style.getPropertyValue('--USER__view').trim();
  const view = inline || getComputedStyle(root).getPropertyValue('--USER__view').trim();
  return view === 'readium-scroll-on';
}
