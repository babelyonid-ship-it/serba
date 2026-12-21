import Vue, { nextTick } from 'vue';
import { GlIcon } from '@gitlab/ui';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DiffFileOptionsDropdown from '~/rapid_diffs/app/options_menu/diff_file_options_dropdown.vue';
import { useDiffDiscussions } from '~/rapid_diffs/stores/diff_discussions';
import { useDiscussions } from '~/notes/store/discussions';
import CommitDiffFileOptionsDropdown from '~/rapid_diffs/app/options_menu/commit_diffs_file_options_dropdown.vue';

Vue.use(PiniaVuePlugin);

describe('CommitDiffFileOptionsDropdown', () => {
  let wrapper;
  let pinia;
  let store;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(CommitDiffFileOptionsDropdown, {
      propsData: {
        items: [{ text: 'View file', href: '/file' }],
        fileId: 'file-abc123',
        oldPath: 'file.js',
        newPath: 'file.js',
        ...props,
      },
      global: { plugins: [pinia] },
      provide: { store },
    });
  };

  const findToggleCommentButton = () => wrapper.findByTestId('toggle-comment-button');
  const findToggleCommentIcon = () => findToggleCommentButton().findComponent(GlIcon);

  beforeEach(() => {
    pinia = createTestingPinia({ stubActions: false });
    store = useDiffDiscussions();
  });

  it('passes fileId, oldPath, and newPath to dropdown', () => {
    createComponent();
    const dropdown = wrapper.findComponent(DiffFileOptionsDropdown);
    expect(dropdown.props('fileId')).toBe('file-abc123');
    expect(dropdown.props('oldPath')).toBe('file.js');
    expect(dropdown.props('newPath')).toBe('file.js');
  });

  describe('when file has no discussions', () => {
    it('passes groups with only base items', () => {
      createComponent();
      const dropdown = wrapper.findComponent(DiffFileOptionsDropdown);
      expect(dropdown.props('items')).toHaveLength(1);
      expect(dropdown.props('items')[0].items).toEqual([{ text: 'View file', href: '/file' }]);
    });
  });

  describe('when file has discussions', () => {
    beforeEach(() => {
      store.setInitialDiscussions([
        {
          id: '1',
          diff_discussion: true,
          position: { old_path: 'file.js', new_path: 'file.js' },
          notes: [],
          hidden: false,
        },
      ]);
      createComponent();
    });

    it('includes toggle comments item in a bordered group', () => {
      const dropdown = wrapper.findComponent(DiffFileOptionsDropdown);
      expect(dropdown.props('items')).toHaveLength(2);
      expect(findToggleCommentButton().exists()).toBe(true);
      expect(findToggleCommentButton().text()).toBe('Hide comments on this file');
    });

    describe('when discussions are visible', () => {
      it('shows "Hide comments"', () => {
        expect(findToggleCommentButton().text()).toBe('Hide comments on this file');
        expect(findToggleCommentIcon().props('name')).toBe('eye-slash');
      });
    });

    describe('when discussions are hidden', () => {
      beforeEach(async () => {
        useDiscussions().discussions[0].hidden = true;

        await nextTick();
      });

      it('shows "Show comments"', () => {
        expect(findToggleCommentButton().text()).toBe('Show comments on this file');
        expect(findToggleCommentIcon().props('name')).toBe('comments');
      });
    });
  });

  describe('toggleComments', () => {
    beforeEach(() => {
      store.setInitialDiscussions([
        {
          id: '1',
          diff_discussion: true,
          position: { old_path: 'file.js', new_path: 'file.js' },
          notes: [],
          hidden: false,
        },
      ]);
      createComponent();
    });

    describe('when currently visible', () => {
      beforeEach(() => {
        jest.spyOn(store, 'setFileDiscussionsHidden');

        findToggleCommentButton().trigger('click');
      });

      it('calls store action to hide discussions', () => {
        expect(store.setFileDiscussionsHidden).toHaveBeenCalledWith('file.js', 'file.js', true);
      });
    });

    describe('when currently hidden', () => {
      beforeEach(async () => {
        useDiscussions().discussions[0].hidden = true;
        await nextTick();

        jest.spyOn(store, 'setFileDiscussionsHidden');

        findToggleCommentButton().trigger('click');
      });

      it('calls store action to show discussions', () => {
        expect(store.setFileDiscussionsHidden).toHaveBeenCalledWith('file.js', 'file.js', false);
      });
    });

    it('calls to close dropdown', () => {
      const closeAndFocusSpy = jest.spyOn(
        wrapper.findComponent(DiffFileOptionsDropdown).vm,
        'closeAndFocus',
      );

      findToggleCommentButton().trigger('click');

      expect(closeAndFocusSpy).toHaveBeenCalled();
    });
  });
});
