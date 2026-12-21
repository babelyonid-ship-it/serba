import {
  appendPage,
  currentPage,
  emptyPageList,
  goToPage,
  hasCachedNextPage,
  hasPreviousPage,
  lastPage,
  markCurrentPageAsLast,
  rowCount,
  startPageList,
  withPages,
} from '~/glql/utils/page_list';

const page = (id, hasNextPage = true) => ({
  nodes: [{ id }],
  pageInfo: { endCursor: `cursor-${id}`, hasNextPage },
});

describe('GLQL page list', () => {
  const first = page(1);
  const second = page(2);

  it('starts empty, with no page and nothing behind it', () => {
    const list = emptyPageList();

    expect(currentPage(list)).toBeUndefined();
    expect(hasPreviousPage(list)).toBe(false);
    expect(hasCachedNextPage(list)).toBe(false);
  });

  it('starts on the first page', () => {
    const list = startPageList(first);

    expect(currentPage(list)).toBe(first);
    expect(hasPreviousPage(list)).toBe(false);
    expect(hasCachedNextPage(list)).toBe(false);
  });

  it('shows an appended page and keeps the earlier one cached', () => {
    const list = appendPage(startPageList(first), second);

    expect(currentPage(list)).toBe(second);
    expect(hasPreviousPage(list)).toBe(true);
    expect(hasCachedNextPage(goToPage(list, 0))).toBe(true);
  });

  it('returns to a cached page without changing the cache', () => {
    const list = appendPage(startPageList(first), second);
    const back = goToPage(list, 0);

    expect(currentPage(back)).toBe(first);
    expect(back.pages).toBe(list.pages);
  });

  it('marks only the page on screen as the last one', () => {
    const list = markCurrentPageAsLast(goToPage(appendPage(startPageList(first), second), 0));

    expect(currentPage(list).pageInfo).toEqual({ endCursor: 'cursor-1', hasNextPage: false });
    expect(list.pages[1]).toBe(second);
  });

  it('knows the last page fetched, wherever the list is', () => {
    const list = goToPage(appendPage(startPageList(first), second), 0);

    expect(lastPage(list)).toBe(second);
  });

  it('counts the rows of every page, and a page without rows as empty', () => {
    const list = appendPage(startPageList(first), page(2));

    expect(rowCount(list)).toBe(2);
    expect(rowCount(appendPage(list, { pageInfo: {} }))).toBe(2);
  });

  describe('withPages', () => {
    const result = { count: 7 };

    it('puts the rows of the pages in order, with the page info of the last one', () => {
      expect(withPages(result, [first, second])).toEqual({
        count: 7,
        nodes: [{ id: 1 }, { id: 2 }],
        pageInfo: second.pageInfo,
      });
    });

    it('keeps a single page as it came, even with no rows', () => {
      const noRows = { pageInfo: first.pageInfo };

      expect(withPages(result, [first]).nodes).toBe(first.nodes);
      expect(withPages(result, [noRows]).nodes).toBeUndefined();
    });

    it('adds no rows for a later page without any', () => {
      expect(withPages(result, [first, { pageInfo: second.pageInfo }]).nodes).toEqual([{ id: 1 }]);
    });
  });

  it('does not mutate the list it was given', () => {
    const list = startPageList(first);

    appendPage(list, second);
    markCurrentPageAsLast(list);

    expect(list).toEqual({ pages: [first], index: 0 });
    expect(first.pageInfo.hasNextPage).toBe(true);
  });
});
