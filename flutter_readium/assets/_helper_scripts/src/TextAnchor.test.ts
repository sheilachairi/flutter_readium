// Mundibook ADR 0179. Run with `npm run test:helpers` from the workspace root.
//
// jsdom lays nothing out, so the tests lay the text out themselves: every character has its place in a
// column the width of the window, one column per page, as Readium paginates. The page shown is
// `page`, and what comes before it is to the left (to the right in a right-to-left book, above when
// scrolling).
import { isScrollModeEnabled } from './layout';
import { quoteAt } from './quote';
import { firstVisibleTextQuote, installQuoteFallback } from './TextAnchor';
import type { Locator, Readium } from './types';

type Mode = 'ltr' | 'rtl' | 'scroll';

const PER_COLUMN = 40;

let mode: Mode = 'ltr';
let page = 0;
let reads = 0;
let places = new WeakMap<Node, number[]>();
let pictures = new WeakMap<Element, number[]>();

function rect(left: number, top: number, width: number, height: number): DOMRect {
  return { left, top, width, height, right: left + width, bottom: top + height, x: left, y: top } as DOMRect;
}

/** Where a character, or a column of a picture, is drawn. */
function placeOf(index: number): DOMRect {
  const width = window.innerWidth;
  const height = window.innerHeight;
  const column = Math.floor(index / PER_COLUMN);
  const within = index % PER_COLUMN;
  switch (mode) {
    case 'ltr':
      return rect((column - page) * width + (within * width) / PER_COLUMN, 0, width / PER_COLUMN, 10);
    case 'rtl':
      return rect((page - column) * width + width - ((within + 1) * width) / PER_COLUMN, 0, width / PER_COLUMN, 10);
    case 'scroll':
      return rect(0, (column - page) * height + (within * height) / PER_COLUMN, width, height / PER_COLUMN);
  }
}

function union(rects: DOMRect[]): DOMRect {
  if (rects.length === 0) return rect(0, 0, 0, 0);
  const left = Math.min(...rects.map((r) => r.left));
  const top = Math.min(...rects.map((r) => r.top));
  const right = Math.max(...rects.map((r) => r.right));
  const bottom = Math.max(...rects.map((r) => r.bottom));
  return rect(left, top, right - left, bottom - top);
}

/**
 * Lays the body out: text one character after another, and `data-columns` pictures in whole columns.
 * A `data-contents` box is empty, as with `display: contents`, and a `data-offscreen` one is drawn in
 * the first column, wherever it is in the text, as a box out of the flow.
 */
function layOut(html: string, options: { mode?: Mode; page: number }): void {
  document.body.innerHTML = html;
  mode = options.mode ?? 'ltr';
  page = options.page;
  places = new WeakMap();
  pictures = new WeakMap();
  document.body.style.direction = mode === 'rtl' ? 'rtl' : '';
  if (mode === 'scroll') {
    document.documentElement.style.setProperty('--USER__view', 'readium-scroll-on');
  }

  let cursor = 0;
  const walk = (parent: Node) => {
    for (let child = parent.firstChild; child; child = child.nextSibling) {
      if (child instanceof Text) {
        places.set(child, Array.from(child.data, () => cursor++));
      } else if (child instanceof Element && child.hasAttribute('data-offscreen')) {
        continue;
      } else if (child instanceof Element && child.hasAttribute('data-columns')) {
        cursor = Math.ceil(cursor / PER_COLUMN) * PER_COLUMN;
        const columns = Number(child.getAttribute('data-columns'));
        pictures.set(child, Array.from({ length: columns * PER_COLUMN }, () => cursor++));
      } else {
        walk(child);
      }
    }
  };
  walk(document.body);
}

function placesWithin(node: Node): number[] {
  const own = places.get(node) ?? (node instanceof Element ? pictures.get(node) : undefined);
  if (own) return own;
  return ([] as number[]).concat(...Array.from(node.childNodes).map(placesWithin));
}

// jsdom has no `Range.getClientRects`: give it one, so the tests can lay it out.
if (!('getClientRects' in Range.prototype)) {
  Object.defineProperty(Range.prototype, 'getClientRects', { value: () => [], configurable: true, writable: true });
}

beforeEach(() => {
  reads = 0;
  window.readium = { isReflowable: true, isFixedLayout: false } as Readium;
  document.documentElement.removeAttribute('style');

  jest.spyOn(Range.prototype, 'getClientRects').mockImplementation(function (this: Range) {
    reads++;
    const indices = places.get(this.startContainer)?.slice(this.startOffset, this.endOffset) ?? [];
    return (indices.length ? [placeOf(indices[0])] : []) as unknown as DOMRectList;
  });
  jest.spyOn(Element.prototype, 'getBoundingClientRect').mockImplementation(function (this: Element) {
    reads++;
    if (this.hasAttribute('data-contents')) return rect(0, 0, 0, 0);
    if (this.hasAttribute('data-offscreen')) return placeOf(0);
    return union(placesWithin(this).map(placeOf));
  });
});

afterEach(() => {
  jest.restoreAllMocks();
});

// Paragraphs of words, with no spaces between the tags: what `textContent` reads is the text laid out.
const CHAPTER = [
  '<p>Era la primera vez que <em>veía</em> el mar, y se quedó quieta en la orilla.</p>',
  '<p>Las olas rompían contra las rocas y el viento traía sal y ruido de gaviotas.</p>',
  '<p>Nadie le había dicho que el agua sonaba así, tan cerca y tan lejos a la vez.</p>',
  '<p>Volvió a casa cuando ya no quedaba luz, con los zapatos llenos de arena.</p>',
].join('');

describe('firstVisibleTextQuote', () => {
  test.each<Mode>(['ltr', 'rtl', 'scroll'])(
    'quotes the first words of the page from the text the toolkits search (%s)',
    (layout) => {
      layOut(CHAPTER, { mode: layout, page: 2 });
      const text = document.body.textContent ?? '';
      const start = 2 * PER_COLUMN;

      const quote = firstVisibleTextQuote();

      expect(quote).toEqual(quoteAt(text.slice(0, start), text.slice(start)));
      // `TextQuoteAnchor` searches the body's `textContent`: the three pieces are there, together.
      expect(text).toContain(`${quote?.before}${quote?.highlight}${quote?.after}`);
    },
  );

  test('the first page quotes from the start of the chapter', () => {
    layOut(CHAPTER, { page: 0 });

    expect(firstVisibleTextQuote()?.highlight.startsWith('Era la primera vez')).toBe(true);
  });

  test('a page with only a picture has no quote', () => {
    layOut(`<p>${'texto '.repeat(13)}</p><img data-columns="1"><p>Lo que sigue a la imagen.</p>`, { page: 2 });

    expect(firstVisibleTextQuote()).toBeUndefined();
  });

  test('a fixed layout has no quote: its position is already exact', () => {
    layOut(CHAPTER, { page: 1 });
    window.readium = { isReflowable: false, isFixedLayout: true } as Readium;

    expect(firstVisibleTextQuote()).toBeUndefined();
  });

  test('the lines before the page are bisected, not read one by one', () => {
    // A poem: one text node per line. Two lines per page, and the page is 500 lines in.
    const lines = Array.from({ length: 1000 }, (_, i) => `Línea ${String(i).padStart(4, '0')} del poema`);
    expect(lines[0].length * 2).toBe(PER_COLUMN);
    layOut(`<p>${lines.join('<br>')}</p>`, { page: 250 });

    const quote = firstVisibleTextQuote();

    // «poema<br>Línea» is «poemaLínea» in `textContent`, and still not a cut word.
    expect(quote?.highlight.startsWith('Línea 0500')).toBe(true);
    // About eleven halvings of the 2000 lines and `<br>`s, two reads each, and the bisection on the page:
    // reading them one by one took a thousand.
    expect(reads).toBeLessThan(60);
  });

  /** Three hundred paragraphs, and the page starts in the middle of a word of the 150th. */
  function paragraphs(between: string, wrap: (paragraph: string) => string = (paragraph) => paragraph) {
    const list = Array.from({ length: 300 }, (_, i) => `<p>${`Párrafo ${String(i).padStart(3, '0')}. `.repeat(4)}</p>`);
    list[150] = wrap(list[150]);
    const length = 4 * 'Párrafo 000. '.length;
    return { html: list.join(between), shown: Math.floor((150 * length) / PER_COLUMN) + 1 };
  }

  /** The quote of the character laid out first on the page, as `textContent` reads around it. */
  function expectTheQuoteOf(shown: number) {
    const text = document.body.textContent ?? '';
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT);
    let before = '';
    for (let node = walker.nextNode(); node; node = walker.nextNode()) {
      const offset = places.get(node)?.indexOf(shown * PER_COLUMN) ?? -1;
      if (offset >= 0) {
        before += (node as Text).data.slice(0, offset);
        break;
      }
      before += (node as Text).data;
    }
    const from = text.slice(before.length);
    expect(before.slice(-1) + from[0]).toMatch(/^\p{L}\p{L}$/u);

    expect(firstVisibleTextQuote()).toEqual(quoteAt(before, from, true));
  }

  test.each<Mode>(['ltr', 'rtl', 'scroll'])(
    'boxes that say nothing between the paragraphs, or around the page, do not lose it (%s)',
    (layout) => {
      // An empty box (`display: contents`) holds the page's start, and others go between the paragraphs.
      const { html, shown } = paragraphs('<br><span data-contents></span>', (p) => `<div data-contents>${p}</div>`);
      layOut(html, { mode: layout, page: shown });

      expectTheQuoteOf(shown);
      expect(reads).toBeLessThan(80);
    },
  );

  test.each<Mode>(['ltr', 'rtl', 'scroll'])(
    'a box out of the flow is not where its place in the text is (%s)',
    (layout) => {
      // The page breaks of an accessible book, hidden off the screen after every paragraph: the ones
      // after the page's start say «before» too.
      const { html, shown } = paragraphs('<span data-offscreen style="position: absolute">— 12 —</span>');
      layOut(html, { mode: layout, page: shown });

      expectTheQuoteOf(shown);
    },
  );
});

describe('installQuoteFallback', () => {
  const locator = (fields: { highlight?: string; progression?: number }): Locator =>
    ({
      href: 'chapter.xhtml',
      type: 'application/xhtml+xml',
      locations: { progression: fields.progression },
      text: fields.highlight === undefined ? undefined : { before: '', highlight: fields.highlight, after: '' },
    }) as unknown as Locator;

  function readiumThatFinds(found: boolean) {
    const positions: unknown[][] = [];
    const readium = {
      isReflowable: true,
      scrollToLocator: () => found,
      scrollToPosition: (...args: unknown[]) => {
        positions.push(args);
      },
    } as unknown as Readium;
    installQuoteFallback(readium);
    return { readium, positions };
  }

  test('a quote that is found goes where the toolkit took it', () => {
    const { readium, positions } = readiumThatFinds(true);

    expect(readium.scrollToLocator(locator({ highlight: 'Las olas', progression: 0.4 }))).toBe(true);
    expect(positions).toEqual([]);
  });

  test('a lost quote goes to the progression, in the direction of the book', () => {
    const { readium, positions } = readiumThatFinds(false);

    expect(readium.scrollToLocator(locator({ highlight: 'Las olas', progression: 0.4 }))).toBe(true);
    document.body.style.direction = 'rtl';
    readium.scrollToLocator(locator({ highlight: 'Las olas', progression: 0.7 }), true);

    expect(positions).toEqual([
      [0.4, 'ltr', false],
      [0.7, 'rtl', true],
    ]);
    document.body.style.direction = '';
  });

  test('without a quote, or with no progression to go to, it says it did not get there', () => {
    const { readium, positions } = readiumThatFinds(false);

    expect(readium.scrollToLocator(locator({ progression: 0.4 }))).toBe(false);
    expect(readium.scrollToLocator(locator({ highlight: 'Las olas' }))).toBe(false);
    expect(readium.scrollToLocator(locator({ highlight: 'Las olas', progression: 1.5 }))).toBe(false);
    expect(positions).toEqual([]);
  });
});

describe('isScrollModeEnabled', () => {
  test('reads the view the toolkits set on the root', () => {
    expect(isScrollModeEnabled()).toBe(false);

    document.documentElement.style.setProperty('--USER__view', 'readium-scroll-on');

    expect(isScrollModeEnabled()).toBe(true);
  });

  test('a fixed layout never scrolls its text', () => {
    document.documentElement.style.setProperty('--USER__view', 'readium-scroll-on');
    window.readium = { isReflowable: false, isFixedLayout: true } as Readium;

    expect(isScrollModeEnabled()).toBe(false);
  });
});
