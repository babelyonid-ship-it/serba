// The pages a GLQL view has fetched, and which one is on screen. Plain objects in, new plain
// objects out, so the resolver's reactive state never holds a class instance.

export const emptyPageList = () => ({ pages: [], index: 0 });

export const startPageList = (page) => ({ pages: [page], index: 0 });

export const currentPage = ({ pages, index }) => pages[index];

export const lastPage = ({ pages }) => pages.at(-1);

export const hasPreviousPage = ({ index }) => index > 0;

export const hasCachedNextPage = ({ pages, index }) => index + 1 < pages.length;

export const goToPage = (list, index) => ({ ...list, index });

export const appendPage = ({ pages }, page) => ({ pages: [...pages, page], index: pages.length });

export const markCurrentPageAsLast = ({ pages, index }) => ({
  pages: pages.map((page, i) =>
    i === index ? { ...page, pageInfo: { ...page.pageInfo, hasNextPage: false } } : page,
  ),
  index,
});

// A page without rows counts as empty.
export const rowCount = ({ pages }) =>
  pages.reduce((count, { nodes }) => count + (nodes?.length ?? 0), 0);

// `result` with the rows of `pages` in order and the page info of the last one. A single page
// keeps its rows as they came, so a response with no rows still has none. A later page without
// rows adds none.
export const withPages = (result, pages) => ({
  ...result,
  nodes: pages.length === 1 ? pages[0].nodes : pages.flatMap(({ nodes }) => nodes ?? []),
  pageInfo: pages.at(-1).pageInfo,
});
