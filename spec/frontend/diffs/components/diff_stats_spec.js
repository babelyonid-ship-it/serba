import { GlIcon, GlSprintf } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';

import DiffStats from '~/diffs/components/diff_stats.vue';
import { getDiffFileMock } from '../mock_data/diff_file';

const TEST_ADDED_LINES = 100;
const TEST_REMOVED_LINES = 200;
const DIFF_FILES_COUNT = '300';
const DIFF_FILES_COUNT_TRUNCATED = '300+';

describe('diff_stats', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = extendedWrapper(
      shallowMount(DiffStats, {
        propsData: {
          addedLines: TEST_ADDED_LINES,
          removedLines: TEST_REMOVED_LINES,
          ...props,
        },
        stubs: {
          GlSprintf,
        },
      }),
    );
  };

  describe('diff stats group', () => {
    const findDiffStatsGroup = () => wrapper.findAll('.diff-stats-group');

    it('is not rendered if diffsCount is empty', () => {
      createComponent();

      expect(findDiffStatsGroup()).toHaveLength(2);
    });

    it('is not rendered if diffsCount is not a number', () => {
      createComponent({
        diffsCount: null,
      });

      expect(findDiffStatsGroup()).toHaveLength(2);
    });
  });

  describe('bytes changes', () => {
    let file;
    const getBytesContainer = () => wrapper.find('.diff-stats > div:first-child');

    beforeEach(() => {
      const mockDiffFile = getDiffFileMock();
      file = {
        ...mockDiffFile,
        viewer: {
          ...mockDiffFile.viewer,
          name: 'not_diffable',
        },
      };

      createComponent({ diffFile: file });
    });

    describe("when the file isn't diffable", () => {
      it('renders the bytes changes instead of line changes', () => {
        const content = getBytesContainer();

        expect(content.classes('gl-text-success')).toBe(true);
        expect(content.text()).toBe('+1.00 KiB (+100%)');
      });
    });
  });

  describe('line changes', () => {
    const findFileLine = (name) => wrapper.findByTestId(name);

    beforeEach(() => {
      createComponent();
    });

    it('shows the amount of lines added', () => {
      expect(findFileLine('js-file-addition-line').text()).toBe(TEST_ADDED_LINES.toString());
    });

    it('shows the amount of lines removed', () => {
      expect(findFileLine('js-file-deletion-line').text()).toBe(TEST_REMOVED_LINES.toString());
    });

    it('labels stats', () => {
      expect(
        wrapper
          .find(
            `[aria-label="Added ${TEST_ADDED_LINES} lines. Removed ${TEST_REMOVED_LINES} lines."]`,
          )
          .exists(),
      ).toBe(true);
    });
  });

  describe('compare versions header', () => {
    it.each`
      addedLines | removedLines | added    | removed
      ${0}       | ${5}         | ${false} | ${true}
      ${5}       | ${0}         | ${true}  | ${false}
      ${5}       | ${3}         | ${true}  | ${true}
      ${0}       | ${0}         | ${false} | ${false}
    `(
      'shows only non-zero line changes for $addedLines added and $removedLines removed',
      ({ addedLines, removedLines, added, removed }) => {
        createComponent({ addedLines, removedLines, diffsCount: DIFF_FILES_COUNT });

        expect(wrapper.findByTestId('js-file-addition-line').exists()).toBe(added);
        expect(wrapper.findByTestId('js-file-deletion-line').exists()).toBe(removed);
      },
    );
  });

  it('shows zero line changes in the file header', () => {
    createComponent({ addedLines: 0, removedLines: 0 });

    expect(wrapper.findByTestId('js-file-addition-line').text()).toBe('0');
    expect(wrapper.findByTestId('js-file-deletion-line').text()).toBe('0');
  });

  describe('files changes', () => {
    const findIcon = (name) =>
      wrapper
        .findAllComponents(GlIcon)
        .filter((c) => c.attributes('name') === name)
        .at(0).element.parentNode;

    describe('when 0 files has changed', () => {
      let oneFileChanged;

      beforeEach(() => {
        oneFileChanged = '0';

        createComponent({
          diffsCount: oneFileChanged,
        });
      });

      it('shows amount of file changed with plural "files"', () => {
        expect(findIcon('doc-code').textContent.trim()).toBe(`${oneFileChanged} files`);
      });
    });

    describe('when 1 file is changed', () => {
      let oneFileChanged;

      beforeEach(() => {
        oneFileChanged = '1';

        createComponent({
          diffsCount: oneFileChanged,
        });
      });

      it('shows amount of file changed with singular "file"', () => {
        expect(findIcon('doc-code').textContent.trim()).toBe(`${oneFileChanged} file`);
      });
    });

    describe('when multiple files are changed', () => {
      beforeEach(() => {
        createComponent({
          diffsCount: DIFF_FILES_COUNT,
        });
      });

      it('shows amount of files change with plural "files"', () => {
        expect(findIcon('doc-code').textContent.trim()).toContain(`${DIFF_FILES_COUNT} files`);
      });
    });

    describe('when files changed is truncated', () => {
      beforeEach(() => {
        createComponent({
          diffsCount: DIFF_FILES_COUNT_TRUNCATED,
        });
      });

      it('shows amount of files change with plural "files"', () => {
        expect(findIcon('doc-code').textContent.trim()).toContain(
          `${DIFF_FILES_COUNT_TRUNCATED} files`,
        );
      });
    });
  });
});
