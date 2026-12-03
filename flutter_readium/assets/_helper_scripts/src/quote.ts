/**
 * The pure half of the text anchor (Mundibook ADR 0179): what it quotes, without the DOM.
 */
import type { TextQuote } from './types';

/** How many characters the quote has, and each side of its context. */
export const QUOTE_LENGTH = 32;

/**
 * The first index in `[from, to)` for which `reached` holds, or `to` when none does.
 * `reached` has to be monotone: false, …, false, true, …, true.
 */
export function firstReached(from: number, to: number, reached: (index: number) => boolean): number {
  let low = from;
  let high = to;
  while (low < high) {
    const middle = (low + high) >>> 1;
    if (reached(middle)) {
      high = middle;
    } else {
      low = middle + 1;
    }
  }
  return low;
}

// The soft hyphen belongs to the word: it is in `textContent`, between two halves of it. Built from a
// string because the bundle targets ES2017, where TypeScript rejects `\p{…}` in a literal; both
// WebViews have supported it for years.
const WORD_CHARACTER = new RegExp('[\\p{L}\\p{N}\\p{M}\\u00AD]', 'u');
const SPACE = /\s/u;

function isWordCharacter(character: string | undefined): boolean {
  return character !== undefined && WORD_CHARACTER.test(character);
}

/** Moves a cut back one unit when it would split a surrogate pair: half an emoji is not text. */
function safeCut(text: string, index: number): number {
  if (index <= 0 || index >= text.length) {
    return Math.max(0, Math.min(index, text.length));
  }
  const unit = text.charCodeAt(index - 1);
  return unit >= 0xd800 && unit <= 0xdbff ? index - 1 : index;
}

function slice(text: string, start: number, end: number): string {
  return text.slice(safeCut(text, start), safeCut(text, end));
}

/**
 * The quote that starts at the first visible character.
 *
 * `before` is the text that goes before the page and `from` the text from its first visible character
 * on, both as they are in `textContent`, which is what the toolkits search.
 *
 * When the page starts in the middle of a word —a hyphenated one— the quote starts at the next word:
 * the toolkits land where the quote starts, and a quote that starts on the previous page opens there.
 * A word is only cut within a text node (`withinANode`): between two nodes there is a tag, a line
 * break or a new block, and `textContent` runs them together with nothing in between.
 * Spaces at the start go to the context. `undefined` when nothing is left to quote.
 */
export function quoteAt(before: string, from: string, withinANode = true): TextQuote | undefined {
  let start = 0;
  if (withinANode && isWordCharacter(before.slice(-1)) && isWordCharacter(from[0])) {
    while (start < from.length && isWordCharacter(from[start])) start++;
    // And the punctuation that closes it: the quote starts at a word.
    while (start < from.length && !isWordCharacter(from[start]) && !SPACE.test(from[start])) start++;
  }
  while (start < from.length && SPACE.test(from[start])) start++;

  const highlight = slice(from, start, start + QUOTE_LENGTH);
  if (highlight.trim().length === 0) {
    return undefined;
  }

  const context = before + from.slice(0, start);
  return {
    before: slice(context, context.length - QUOTE_LENGTH, context.length),
    highlight,
    after: slice(from, start + highlight.length, start + highlight.length + QUOTE_LENGTH),
  };
}
