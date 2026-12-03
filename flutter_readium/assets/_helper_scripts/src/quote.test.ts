// Mundibook ADR 0179. Run with `npm run test:helpers` from the workspace root.
import { firstReached, QUOTE_LENGTH, quoteAt } from './quote';

test('the bisection finds the first index that has reached the page', () => {
  const reads: number[] = [];
  const index = firstReached(0, 1000, (i) => {
    reads.push(i);
    return i >= 613;
  });

  expect(index).toBe(613);
  // A long paragraph costs about a dozen reads, not one per character.
  expect(reads.length).toBeLessThanOrEqual(10);
});

test('the bisection says so when nothing has reached the page', () => {
  expect(firstReached(0, 40, () => false)).toBe(40);
  expect(firstReached(0, 40, () => true)).toBe(0);
});

test('the quote starts at the first visible character, with its context around it', () => {
  const before = 'Era la primera vez que veía el mar. ';
  const from = 'Las olas rompían contra las rocas y el viento traía sal y ruido de gaviotas.';

  const quote = quoteAt(before, from);

  expect(quote).toEqual({
    before: before.slice(-QUOTE_LENGTH),
    highlight: from.slice(0, QUOTE_LENGTH),
    after: from.slice(QUOTE_LENGTH, 2 * QUOTE_LENGTH),
  });
});

test('a page that starts in the middle of a word quotes from the next one', () => {
  // The toolkits land where the quote starts: «ñana» starts on the previous page, with «ma».
  const quote = quoteAt('y se fueron por la ma', 'ñana, antes de que saliera el sol sobre el puerto.');

  expect(quote?.highlight.startsWith('antes de que')).toBe(true);
  expect(quote?.before.endsWith('por la mañana, ')).toBe(true);
});

test('a page that starts a new node is not cut, even with no space before it', () => {
  // `textContent` reads «…poema<br>Línea…» and «…</p><p>Inicio…» as one word.
  const quote = quoteAt('el último verso del poema', 'Línea siguiente del poema, que empieza la página.', false);

  expect(quote?.highlight.startsWith('Línea')).toBe(true);
});

test('a soft hyphen is part of the word it splits', () => {
  const quote = quoteAt('una tarde extraordi­', 'naria­mente tranquila en la casa de la playa.');

  expect(quote?.highlight.startsWith('tranquila')).toBe(true);
});

test('a page that starts after a space is not cut', () => {
  const quote = quoteAt('Llegó tarde. ', 'Nadie le esperaba en la estación aquella noche.');

  expect(quote?.highlight.startsWith('Nadie')).toBe(true);
});

test('spaces at the start of the page go to the context', () => {
  const quote = quoteAt('fin del párrafo.', '\n      Otro párrafo empieza aquí y sigue un buen rato.');

  expect(quote?.highlight.startsWith('Otro')).toBe(true);
  expect(quote?.before.endsWith('párrafo.\n      ')).toBe(true);
});

test('the quote never splits a character in two', () => {
  // An emoji is two UTF-16 units: half of one is not text, and the database refuses it.
  const from = `${'a'.repeat(QUOTE_LENGTH - 1)}😀 y sigue la frase hasta el final del todo.`;

  const quote = quoteAt('', from);

  expect(quote?.highlight).toBe('a'.repeat(QUOTE_LENGTH - 1));
  expect(quote?.after.startsWith('😀')).toBe(true);
});

test('nothing to quote is no quote', () => {
  expect(quoteAt('la última pala', 'bra')).toBe(undefined);
  expect(quoteAt('', '   \n  ')).toBe(undefined);
});
