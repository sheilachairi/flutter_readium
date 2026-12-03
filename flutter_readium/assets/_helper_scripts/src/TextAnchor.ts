/**
 * Mundibook ADR 0179: the text anchor of a reading position.
 *
 * Both toolkits go back to a locator by its text quote first (`TextQuoteAnchor`, then an id, then the
 * progression; a `cssSelector` alone is never used), and they land on the page where the quote
 * starts (`scrollToRect` snaps `rect.left`). So if the position carries the first characters the
 * reader sees, another device — another font size, another screen — opens on the page that holds
 * that same word. That is as close as two layouts can get.
 */
import { isScrollModeEnabled } from './layout';
import { firstReached, QUOTE_LENGTH, quoteAt } from './quote';
import type { Locator, Readium, TextQuote } from './types';

/** Which rects come before the page, and which are on it. `undefined` where there is no text order. */
interface PageAxis {
  /** The rect is not entirely before the page. */
  reached(rect: DOMRect): boolean;
  /** The rect starts before the page ends. */
  visible(rect: DOMRect): boolean;
}

function pageAxis(): PageAxis | undefined {
  // A fixed layout page is its own resource: its position is already exact.
  if (window.readium?.isFixedLayout === true) {
    return;
  }

  const style = getComputedStyle(document.body);
  if (style.writingMode.startsWith('vertical') || style.writingMode.startsWith('sideways')) {
    return;
  }

  if (isScrollModeEnabled()) {
    return { reached: (rect) => rect.bottom > 0, visible: (rect) => rect.top < window.innerHeight };
  }

  // Columns: the earlier ones are to the left, or to the right in a right-to-left book.
  if (style.direction === 'rtl') {
    return { reached: (rect) => rect.left < window.innerWidth, visible: (rect) => rect.right > 0 };
  }
  return { reached: (rect) => rect.right > 0, visible: (rect) => rect.left < window.innerWidth };
}

const TRAILING_SPACES = /\s+$/u;

const NOT_RENDERED = new Set(['SCRIPT', 'STYLE', 'NOSCRIPT', 'TEMPLATE', 'HEAD', 'TITLE']);

interface TextPoint {
  node: Text;
  offset: number;
}

/**
 * The first character on the page.
 *
 * It goes down the tree skipping each element whose box is entirely before the page, so it only reads
 * what goes before the page within the elements that reach it. Among the children of a node it bisects
 * for the last one that is entirely before the page, since they come one after another: a poem with a
 * line per text node costs a few reads, not one per line. Within a text node it bisects the offset: the
 * first rect of the text from an offset on moves forward with the offset, column after column, so about
 * twelve reads find it in a long paragraph.
 */
function firstPointOnThePage(axis: PageAxis): TextPoint | undefined {
  const range = document.createRange();

  const firstRectFrom = (node: Text, offset: number, end: number): DOMRect | undefined => {
    range.setStart(node, offset);
    range.setEnd(node, end);
    return range.getClientRects()[0];
  };

  // Trailing collapsed spaces have no rect, and would break the bisection's order.
  const endOf = (node: Text): number => node.data.replace(TRAILING_SPACES, '').length;

  const rendered = (node: Node): node is Element =>
    node instanceof Element && !NOT_RENDERED.has(node.tagName.toUpperCase());

  /**
   * Whether a child is entirely before the page, or `undefined` when its box says nothing: an empty
   * text, a text with no rect, an element with an empty box (`display: contents`, or nothing rendered),
   * whatever is not rendered, and a box out of the flow. A text costs one read, its last character.
   */
  const known = new Map<Node, boolean | undefined>();
  const isBefore = (child: Node): boolean | undefined => {
    if (known.has(child)) return known.get(child);
    let before: boolean | undefined;
    if (child instanceof Text) {
      const end = endOf(child);
      const last = end > 0 ? firstRectFrom(child, end - 1, end) : undefined;
      before = last && !axis.reached(last);
    } else if (rendered(child)) {
      const rect = child.getBoundingClientRect();
      // Out of the flow, a box is not where its place in the text is: an accessible book hides its page
      // breaks off the screen (`position: absolute; left: -9999px`), and that one says «before» from
      // anywhere in the chapter. Floats only move forward, and the search below sees past them.
      const empty = rect.width === 0 && rect.height === 0;
      before = empty || ['absolute', 'fixed'].includes(getComputedStyle(child).position) ? undefined : !axis.reached(rect);
    }
    known.set(child, before);
    return before;
  };

  /**
   * The index after the last child that is entirely before the page. The children before it are before
   * the page too, those that say nothing included: they come before one that is.
   */
  const afterTheLastBefore = (children: ChildNode[]): number => {
    let low = 0;
    let high = children.length;
    while (low < high) {
      const middle = (low + high) >> 1;
      // The first child from the middle on that says something.
      let index = middle;
      let before = isBefore(children[index]);
      while (before === undefined && ++index < high) {
        before = isBefore(children[index]);
      }
      if (before === true) {
        low = index + 1;
      } else {
        high = middle;
      }
    }
    return low;
  };

  const inText = (node: Text): TextPoint | undefined => {
    const end = endOf(node);
    if (end === 0) {
      return;
    }
    const offset = firstReached(0, end, (index) => {
      const rect = firstRectFrom(node, index, end);
      return rect !== undefined && axis.reached(rect);
    });
    return offset < end ? { node, offset } : undefined;
  };

  const search = (parent: Node): TextPoint | undefined => {
    const children = Array.from(parent.childNodes);
    for (let index = afterTheLastBefore(children); index < children.length; index++) {
      const child = children[index];
      if (!(child instanceof Text) && !rendered(child)) continue;
      // The bisection read some of them already: a text that ends before the page is skipped.
      if (isBefore(child) === true) continue;
      const point = child instanceof Text ? inText(child) : search(child);
      if (point) return point;
    }
    return;
  };

  const point = search(document.body);
  if (!point) {
    return;
  }

  // A page with only a picture has no text: the first text after it is on the next page.
  const rect = firstRectFrom(point.node, point.offset, endOf(point.node));
  return rect && axis.visible(rect) ? point : undefined;
}

/**
 * The text around a point, read the way `textContent` reads it: every text node of the body, in order.
 * Only as much as the quote needs, so it never walks the chapter.
 */
function textAround(point: TextPoint): { before: string; from: string } {
  const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT | NodeFilter.SHOW_CDATA_SECTION);

  // Enough to skip the rest of a cut word and still have a quote and its context.
  let from = point.node.data.slice(point.offset);
  walker.currentNode = point.node;
  while (from.length < 4 * QUOTE_LENGTH && walker.nextNode()) {
    from += (walker.currentNode as CharacterData).data;
  }

  let before = point.node.data.slice(0, point.offset);
  walker.currentNode = point.node;
  while (before.length < QUOTE_LENGTH && walker.previousNode()) {
    before = (walker.currentNode as CharacterData).data + before;
  }

  return { before, from };
}

/**
 * The quote of the first characters on the page, or `undefined` when the page has no text order to
 * quote: a fixed layout, vertical writing, a page with only a picture. Then the position goes back by
 * its progression, as it did before.
 */
export function firstVisibleTextQuote(): TextQuote | undefined {
  try {
    const axis = pageAxis();
    const point = axis && firstPointOnThePage(axis);
    if (!point) {
      return;
    }
    const { before, from } = textAround(point);
    return quoteAt(before, from, point.offset > 0);
  } catch (error) {
    console.warn('firstVisibleTextQuote failed', error);
    return;
  }
}

/**
 * kotlin-toolkit goes to the progression when a quote is not found (`R2EpubPageFragment.loadLocator`),
 * and swift-toolkit does not: `EPUBReflowableSpreadView.go(to:)` returns the `false` of
 * `scroll(toLocator:)` and the page stays at the start of the resource. A quote is only lost when the
 * file changes, but then the reader should still land near.
 *
 * So, on iOS only, `readium.scrollToLocator` falls back to the locator's progression when it carries a
 * quote that is not there. swift-toolkit calls it by that name from its native side.
 */
export function installQuoteFallback(readium: Readium | undefined): void {
  const original = readium?.scrollToLocator;
  if (!readium || typeof original !== 'function') {
    // Pages without the toolkit's script, such as an iframe inside the book, have nothing to wrap.
    if (readium?.isReflowable === true) {
      console.warn('readium.scrollToLocator is missing: a lost quote will not fall back to the progression');
    }
    return;
  }

  readium.scrollToLocator = (locator: Locator, animated?: boolean): boolean => {
    if (original.call(readium, locator, animated)) {
      return true;
    }
    const progression = locator?.locations?.progression;
    if (!locator?.text?.highlight || progression == null || progression < 0 || progression > 1) {
      return false;
    }
    const direction = getComputedStyle(document.body).direction === 'rtl' ? 'rtl' : 'ltr';
    readium.scrollToPosition(progression, direction, animated ?? false);
    return true;
  };
}
