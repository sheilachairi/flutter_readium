/**
 * Which page of the resource is on screen, and how many it has: the pure half of
 * `#findResourcePagination()`, without the DOM (Mundibook ADR 0184).
 */
export function resourcePagination(
  scrollLeft: number,
  width: number,
  scrollWidth: number,
): { currentPage: number; totalPages: number } {
  const totalPages = Math.max(1, Math.round(scrollWidth / width));
  // Rounded, not floored: the page is laid out on a fractional width and the scroll snaps to device
  // pixels, so the second page of 427 can sit at 426.33 (seen on Android at 3x) and floor read page 1.
  // In RTL the scroll runs negative from the start of the resource, so it is the distance that counts.
  const currentPage = Math.min(totalPages, Math.round(Math.abs(scrollLeft) / width) + 1);
  return { currentPage, totalPages };
}
