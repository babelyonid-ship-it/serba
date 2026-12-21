import {
  normalizePath,
  dedupeByFlatPathAndId,
  generateShowMoreItem,
  findChild,
  shouldStopPagination,
  hasMorePages,
  isExpandable,
  generateSkeletonItem,
} from '~/repository/file_tree_browser/utils';
import { FTB_MAX_PAGES, FTB_MAX_DEPTH } from '~/repository/constants';

describe('File tree browser utilities', () => {
  describe('normalizePath', () => {
    it.each`
      input                    | expected
      ${'path/to/file'}        | ${'/path/to/file'}
      ${'/path/to/file'}       | ${'/path/to/file'}
      ${'/path/to/directory/'} | ${'/path/to/directory'}
      ${'/'}                   | ${'/'}
      ${'path/to/directory/'}  | ${'/path/to/directory'}
      ${''}                    | ${'/'}
    `('normalizes "$input" to "$expected"', ({ input, expected }) => {
      expect(normalizePath(input)).toBe(expected);
    });
  });

  describe('dedupeByFlatPathAndId', () => {
    const createItems = (...specs) =>
      specs.map(([flatPath, id, extras = {}]) => ({ flatPath, id, ...extras }));

    it('removes duplicates based on flatPath and id', () => {
      const items = createItems(
        ['path/file.js', '123'],
        ['path/file.js', '123'], // Duplicate
        ['path/other.js', '456'],
      );

      const result = dedupeByFlatPathAndId(items);
      expect(result).toHaveLength(2);
      expect(result.map((i) => i.flatPath)).toEqual(['path/file.js', 'path/other.js']);
    });

    it.each`
      scenario                             | input                                                              | expectedLength
      ${'same flatPath but different ids'} | ${createItems(['path/file.js', '123'], ['path/file.js', '456'])}   | ${2}
      ${'same id but different flatPaths'} | ${createItems(['path/file1.js', '123'], ['path/file2.js', '123'])} | ${2}
      ${'empty array'}                     | ${[]}                                                              | ${0}
    `('handles $scenario', ({ input, expectedLength }) => {
      expect(dedupeByFlatPathAndId(input)).toHaveLength(expectedLength);
    });

    it('preserves additional properties', () => {
      const items = createItems(['path/file.js', '123', { name: 'file.js', size: 1000 }]);
      const result = dedupeByFlatPathAndId(items);

      expect(result[0]).toMatchObject({
        flatPath: 'path/file.js',
        id: '123',
        name: 'file.js',
        size: 1000,
      });
    });
  });

  describe('generateShowMoreItem', () => {
    it('generates show more item with correct structure', () => {
      const result = generateShowMoreItem('file-123', '/path/to/directory', 2);

      expect(result).toEqual({
        id: '/path/to/directory-file-123-show-more',
        level: 2,
        parentPath: '/path/to/directory',
        isShowMore: true,
      });
    });

    it.each`
      id            | parentPath   | level | expectedId
      ${''}         | ${'/'}       | ${0}  | ${'/--show-more'}
      ${'abc'}      | ${'/root'}   | ${1}  | ${'/root-abc-show-more'}
      ${'file-456'} | ${'/nested'} | ${3}  | ${'/nested-file-456-show-more'}
    `('creates id "$expectedId" from "$id"', ({ id, parentPath, level, expectedId }) => {
      const result = generateShowMoreItem(id, parentPath, level);
      expect(result.id).toBe(expectedId);
      expect(result.level).toBe(level);
      expect(result.parentPath).toBe(parentPath);
      expect(result.isShowMore).toBe(true);
    });
  });

  describe('generateSkeletonItem', () => {
    it('generates skeleton item with correct structure', () => {
      const result = generateSkeletonItem('/path/to/directory', 2);

      expect(result).toEqual({
        id: `/path/to/directory-skeleton`,
        level: 2,
        parentPath: '/path/to/directory',
        isSkeleton: true,
      });
    });
  });

  describe('findChild', () => {
    const tree = { name: 'src', type: 'tree' };
    const submodule = { name: 'vendor', type: 'commit' };
    const blob = { name: 'README.md', type: 'blob' };
    const directoryContents = { trees: [tree], submodules: [submodule], blobs: [blob] };

    it.each`
      childName      | expected     | description
      ${'src'}       | ${tree}      | ${'the tree'}
      ${'vendor'}    | ${submodule} | ${'the submodule'}
      ${'README.md'} | ${blob}      | ${'the blob'}
      ${'readme.md'} | ${undefined} | ${'nothing'}
      ${'lib'}       | ${undefined} | ${'nothing'}
    `('returns $description for "$childName"', ({ childName, expected }) => {
      expect(findChild(directoryContents, childName)).toBe(expected);
    });

    it('returns nothing for an empty folder', () => {
      expect(findChild({ trees: [], submodules: [], blobs: [] }, 'src')).toBeUndefined();
    });
  });

  describe('shouldStopPagination', () => {
    it.each`
      page                 | expected
      ${FTB_MAX_PAGES}     | ${true}
      ${FTB_MAX_PAGES - 1} | ${false}
    `('returns $expected for page=$page', ({ page, expected }) => {
      expect(shouldStopPagination(page)).toBe(expected);
    });
  });

  describe('hasMorePages', () => {
    it.each`
      pageInfo                  | expected
      ${{ hasNextPage: true }}  | ${true}
      ${{ hasNextPage: false }} | ${false}
      ${undefined}              | ${false}
      ${null}                   | ${false}
    `('returns $expected for pageInfo=$pageInfo', ({ pageInfo, expected }) => {
      expect(hasMorePages({ pageInfo })).toBe(expected);
    });
  });

  describe('isExpandable', () => {
    it.each`
      segments                                       | expected
      ${['src', 'components']}                       | ${true}
      ${['a']}                                       | ${true}
      ${[]}                                          | ${false}
      ${new Array(FTB_MAX_DEPTH + 1).fill('folder')} | ${false}
      ${new Array(FTB_MAX_DEPTH).fill('folder')}     | ${true}
    `('returns $expected for segments length $segments.length', ({ segments, expected }) => {
      expect(isExpandable(segments)).toBe(expected);
    });
  });
});
