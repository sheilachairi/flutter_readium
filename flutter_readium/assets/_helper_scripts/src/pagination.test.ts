// Mundibook ADR 0184. Run with `npm run test:helpers` from the workspace root.
import { resourcePagination } from './pagination';

test('a scroll snapped just short of the page boundary is still that page', () => {
  // Measured on Android at 3x: the second of two pages, 427 wide, sat at 426.33.
  expect(resourcePagination(426.33, 427, 853)).toEqual({ currentPage: 2, totalPages: 2 });
  // Far from the start the gap grows: the last of nine pages, at 3413.33 on a width of 427.
  expect(resourcePagination(3413.33, 427, 3840)).toEqual({ currentPage: 9, totalPages: 9 });
});

test('the first and the last page of a resource', () => {
  expect(resourcePagination(0, 427, 3840)).toEqual({ currentPage: 1, totalPages: 9 });
  expect(resourcePagination(3413, 427, 3843)).toEqual({ currentPage: 9, totalPages: 9 });
});

test('in RTL the scroll runs negative, and the page is still counted from the start', () => {
  expect(resourcePagination(0, 427, 1281)).toEqual({ currentPage: 1, totalPages: 3 });
  expect(resourcePagination(-853.67, 427, 1281)).toEqual({ currentPage: 3, totalPages: 3 });
});

test('a resource of one page', () => {
  expect(resourcePagination(0, 427, 427)).toEqual({ currentPage: 1, totalPages: 1 });
});
