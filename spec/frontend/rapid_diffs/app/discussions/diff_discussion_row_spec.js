import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import { defineStore } from 'pinia';
import { createTestingPinia } from '@pinia/testing';
import setWindowLocation from 'helpers/set_window_location_helper';
import DiffDiscussionRow from '~/rapid_diffs/app/discussions/diff_discussion_row.vue';
import DiffGutterToggle from '~/rapid_diffs/app/discussions/diff_gutter_toggle.vue';
import DiffLineDiscussions from '~/rapid_diffs/app/discussions/diff_line_discussions.vue';

const useMockStore = defineStore('discussionRowTestStore', {
  state: () => ({
    discussions: [],
  }),
  actions: {
    findLineDiscussionsForPosition() {
      return this.discussions;
    },
    collapseDiscussion(discussion) {
      Object.assign(discussion, { hidden: true });
    },
    expandDiscussion(discussion) {
      Object.assign(discussion, { hidden: false });
    },
    addNewLineDiscussionForm() {},
  },
});

describe('DiffDiscussionRow', () => {
  let wrapper;
  let store;

  const oldPath = 'file.js';
  const newPath = 'file.js';
  const diffRefs = { base_sha: 'base', start_sha: 'start', head_sha: 'head' };

  const createDiscussion = (overrides = {}) => ({
    id: '1',
    diff_discussion: true,
    hidden: false,
    position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
    notes: [{ id: 'note-1', author: { id: 1 } }],
    ...overrides,
  });

  const createDraft = (overrides = {}) => ({
    id: 'draft_1',
    isDraft: true,
    draft: { id: 'draft-1', author: { id: 1 } },
    diff_discussion: true,
    position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
    ...overrides,
  });

  const createComponent = (props = {}) => {
    wrapper = shallowMount(DiffDiscussionRow, {
      propsData: {
        oldLine: 5,
        newLine: null,
        parallel: false,
        ...props,
      },
      provide: { store, filePaths: { oldPath, newPath }, diffRefs },
    });
  };

  const findCells = () => wrapper.findAll('td');
  const findDiscussions = () => wrapper.findAllComponents(DiffLineDiscussions);
  const findGutterToggles = () => wrapper.findAllComponents(DiffGutterToggle);

  beforeEach(() => {
    createTestingPinia({ stubActions: false });
    store = useMockStore();
  });

  describe('per-file diffRefs', () => {
    it('passes the injected diffRefs to findLineDiscussionsForPosition', () => {
      store.discussions = [createDiscussion()];
      wrapper = shallowMount(DiffDiscussionRow, {
        propsData: { oldLine: 5, newLine: null, parallel: false },
        provide: { store, filePaths: { oldPath, newPath }, diffRefs },
      });
      expect(store.findLineDiscussionsForPosition).toHaveBeenCalledWith({
        oldPath,
        newPath,
        oldLine: 5,
        newLine: null,
        diffRefs,
      });
    });
  });

  describe('without per-file diffRefs', () => {
    const createWithoutDiffRefs = () => {
      wrapper = shallowMount(DiffDiscussionRow, {
        propsData: { oldLine: 5, newLine: null, parallel: false },
        provide: { store, filePaths: { oldPath, newPath } },
      });
    };

    it('collapses and expands the row through the gutter', async () => {
      store.discussions = [createDiscussion()];
      createWithoutDiffRefs();

      findGutterToggles().at(0).vm.$emit('toggle', true);
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');

      findGutterToggles().at(0).vm.$emit('toggle', false);
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
    });
  });

  describe('inline view', () => {
    it('renders one cell with colspan 3', () => {
      store.discussions = [createDiscussion()];
      createComponent();
      expect(findCells()).toHaveLength(1);
      expect(findCells().at(0).attributes('colspan')).toBe('3');
    });

    it('passes visible discussions to DiffLineDiscussions', () => {
      store.discussions = [createDiscussion()];
      createComponent();
      expect(findDiscussions().at(0).props('discussions')).toHaveLength(1);
    });
  });

  describe('parallel view', () => {
    it('renders two cells with colspan 2 for side-specific discussions', () => {
      store.discussions = [createDiscussion()];
      createComponent({ parallel: true, oldLine: 5, newLine: null });
      expect(findCells()).toHaveLength(2);
      expect(findCells().at(0).attributes('colspan')).toBe('2');
      expect(findCells().at(1).attributes('colspan')).toBe('2');
    });

    it('renders one cell with colspan 4 for spanning discussions', () => {
      store.discussions = [
        createDiscussion({
          position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: 3 },
        }),
      ];
      createComponent({ parallel: true, oldLine: 5, newLine: 3 });
      expect(findCells()).toHaveLength(1);
      expect(findCells().at(0).attributes('colspan')).toBe('4');
    });

    it('renders two cells with colspan 2 for a changed row with both lines set', () => {
      store.discussions = [createDiscussion()];
      createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      expect(findCells()).toHaveLength(2);
      expect(findCells().at(0).attributes('colspan')).toBe('2');
      expect(findCells().at(1).attributes('colspan')).toBe('2');
    });

    it('collapses the rendered discussions on spanning row toggle', () => {
      store.discussions = [
        createDiscussion({
          position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: 3 },
        }),
      ];
      createComponent({ parallel: true, oldLine: 5, newLine: 3 });
      findGutterToggles().at(0).vm.$emit('toggle', true);
      expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
    });
  });

  describe('collapsed state', () => {
    describe('when not all hidden', () => {
      beforeEach(() => {
        store.discussions = [createDiscussion()];
        createComponent();
      });

      it('passes expanded true to gutter toggle', () => {
        expect(findGutterToggles().at(0).props('expanded')).toBe(true);
      });
    });

    describe('when all discussions are hidden', () => {
      beforeEach(() => {
        store.discussions = [createDiscussion({ hidden: true })];
        createComponent();
      });

      it('passes expanded false to gutter toggle', () => {
        expect(findGutterToggles().at(0).props('expanded')).toBe(false);
      });

      it('collapses', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');
        expect(findDiscussions()).toHaveLength(0);
      });
    });

    describe('when at least one discussion is not hidden', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({ hidden: true }),
          createDiscussion({
            id: '2',
            hidden: false,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
        ];
        createComponent();
      });

      it('does not collapse', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
      });

      it('shows all discussions', () => {
        expect(findDiscussions().at(0).props('discussions')).toHaveLength(2);
      });
    });

    it('collapses the rendered discussion on manual toggle via gutter', () => {
      store.discussions = [createDiscussion()];
      createComponent();
      findGutterToggles().at(0).vm.$emit('toggle', true);
      expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
    });

    describe('when the gutter reports it collapsed', () => {
      beforeEach(() => {
        store.discussions = [createDiscussion({ hidden: true })];
        createComponent();
        findGutterToggles().at(0).vm.$emit('toggle', false);
      });

      it('expands the rendered discussion', () => {
        expect(store.expandDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
      });
    });

    it('collapses and expands the row through the gutter', async () => {
      store.discussions = [createDiscussion()];
      createComponent();

      findGutterToggles().at(0).vm.$emit('toggle', true);
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');

      findGutterToggles().at(0).vm.$emit('toggle', false);
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
      expect(findDiscussions().at(0).props('collapsed')).toBe(false);
    });

    it('expands a discussion that was already collapsed on mount', async () => {
      store.discussions = [createDiscussion({ hidden: true })];
      createComponent();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');

      findGutterToggles().at(0).vm.$emit('toggle', false);
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
    });

    it('keeps a resolved discussion expanded after it is shown again', async () => {
      store.discussions = [createDiscussion({ resolvable: true, resolved: true, hidden: true })];
      createComponent();

      findGutterToggles().at(0).vm.$emit('toggle', false);
      await nextTick();
      await nextTick();

      expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
      expect(store.collapseDiscussion).not.toHaveBeenCalled();
    });

    it('leaves a discussion form untouched on toggle', () => {
      store.discussions = [
        createDiscussion(),
        { id: 'form', isForm: true, diff_discussion: true, position: {} },
      ];
      createComponent();
      findGutterToggles().at(0).vm.$emit('toggle', true);
      expect(store.collapseDiscussion).not.toHaveBeenCalledWith(
        expect.objectContaining({ isForm: true }),
      );
    });
  });

  describe('resolve-driven collapse', () => {
    describe('when last one is resolved', () => {
      beforeEach(async () => {
        store.discussions = [createDiscussion({ resolvable: true, resolved: false })];
        createComponent();
        store.discussions[0].resolved = true;
        await nextTick();
      });

      it('hides all discussions', () => {
        expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
      });
    });

    describe('when one is unresolved', () => {
      beforeEach(async () => {
        store.discussions = [createDiscussion({ resolvable: true, resolved: true })];
        createComponent();
        store.discussions[0].resolved = false;
        await nextTick();
      });

      it('unhides all discussions', () => {
        expect(store.expandDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
      });
    });

    describe('when all discussions at position are resolved', () => {
      beforeEach(async () => {
        store.discussions = [
          createDiscussion({ resolvable: true, resolved: false }),
          createDiscussion({
            id: '2',
            resolvable: true,
            resolved: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
        ];
        createComponent();
        store.discussions[0].resolved = true;
        await nextTick();
      });

      it('hides', () => {
        expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
        expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '2' }));
      });
    });
  });

  describe('hide event', () => {
    describe('when all discussions get hidden', () => {
      beforeEach(async () => {
        store.discussions = [createDiscussion({ resolvable: true, resolved: false })];
        createComponent();
        store.discussions[0].resolved = true;
        await nextTick();
      });

      it('emits hide', () => {
        expect(wrapper.emitted('hide')).toHaveLength(1);
      });
    });

    describe('when discussions get shown', () => {
      beforeEach(async () => {
        store.discussions = [createDiscussion({ hidden: true })];
        createComponent();
        store.discussions[0].hidden = false;
        await nextTick();
      });

      it('does not emit hide', () => {
        expect(wrapper.emitted('hide')).toBeUndefined();
      });
    });
  });

  describe('parallel collapsed state', () => {
    describe('when only one side has all discussions hidden', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
          createDiscussion({
            id: '2',
            hidden: false,
            position: { old_path: oldPath, new_path: newPath, old_line: null, new_line: 3 },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      });

      it('does not collapse', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
      });
    });

    describe('when one side is hidden but the other is not', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
          createDiscussion({
            id: '2',
            hidden: false,
            position: { old_path: oldPath, new_path: newPath, old_line: null, new_line: 3 },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      });

      it('passes expanded true to both gutter toggles', () => {
        expect(findGutterToggles().at(0).props('expanded')).toBe(true);
        expect(findGutterToggles().at(1).props('expanded')).toBe(true);
      });
    });

    describe('when only one side has discussions and they are all hidden', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      });

      it('collapses', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');
      });
    });

    describe('when all are resolved', () => {
      beforeEach(async () => {
        store.discussions = [
          createDiscussion({
            resolvable: true,
            resolved: false,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
        store.discussions[0].resolved = true;
        await nextTick();
      });

      it('auto-collapses one-sided discussions', () => {
        expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
      });
    });

    describe('when both sides have all discussions hidden', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
          createDiscussion({
            id: '2',
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: null, new_line: 3 },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      });

      it('collapses', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBe('');
      });
    });
  });

  describe('draft notes behaviour', () => {
    it('excludes drafts from gutter toggle discussions', () => {
      store.discussions = [createDiscussion(), createDraft()];
      createComponent();
      const gutterDiscussions = findGutterToggles().at(0).props('discussions');
      expect(gutterDiscussions).toHaveLength(1);
      expect(gutterDiscussions[0].isDraft).toBeUndefined();
    });

    describe('when all regular discussions are hidden and drafts exist', () => {
      beforeEach(() => {
        store.discussions = [createDiscussion({ hidden: true }), createDraft()];
        createComponent();
      });

      it('keeps drafts visible', () => {
        expect(findDiscussions()).toHaveLength(1);
        expect(findDiscussions().at(0).props('discussions')).toEqual([
          expect.objectContaining({ isDraft: true }),
        ]);
      });

      it('passes collapsed true', () => {
        expect(findDiscussions().at(0).props('collapsed')).toBe(true);
      });

      it('does not set data-collapsed', () => {
        expect(wrapper.find('tr').attributes('data-collapsed')).toBeUndefined();
      });
    });

    describe('when drafts are present', () => {
      beforeEach(async () => {
        store.discussions = [
          createDiscussion({ resolvable: true, resolved: false }),
          createDraft(),
        ];
        createComponent();
        store.discussions[0].resolved = true;
        await nextTick();
      });

      it('does not block resolve-driven collapse', () => {
        expect(store.collapseDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
        expect(store.collapseDiscussion).not.toHaveBeenCalledWith(
          expect.objectContaining({ isDraft: true }),
        );
      });
    });

    describe('when one side has only drafts', () => {
      beforeEach(() => {
        store.discussions = [
          createDiscussion({
            hidden: true,
            position: { old_path: oldPath, new_path: newPath, old_line: 5, new_line: null },
          }),
          createDraft({
            position: { old_path: oldPath, new_path: newPath, old_line: null, new_line: 3 },
          }),
        ];
        createComponent({ parallel: true, oldLine: 5, newLine: 3, changed: true });
      });

      it('allows collapsing in parallel view', () => {
        expect(findGutterToggles().at(0).props('expanded')).toBe(false);
      });
    });
  });

  describe('when DiffLineDiscussions emits start-thread', () => {
    beforeEach(() => {
      store.discussions = [createDiscussion()];
      createComponent();
      findDiscussions().at(0).vm.$emit('start-thread');
    });

    it('emits start-thread with position', () => {
      expect(wrapper.emitted('start-thread')).toStrictEqual([
        [{ oldPath, newPath, oldLine: 5, newLine: null }],
      ]);
    });
  });

  describe('when all discussions are removed', () => {
    beforeEach(async () => {
      store.discussions = [createDiscussion()];
      createComponent();
      store.discussions = [];
      await nextTick();
    });

    it('emits empty', () => {
      expect(wrapper.emitted('empty')).toStrictEqual([[]]);
    });
  });

  describe('expandDiscussionForNoteFragment', () => {
    describe('when hash matches a note', () => {
      beforeEach(() => {
        setWindowLocation('https://example.com/diffs#note_100');
        store.discussions = [
          createDiscussion({ hidden: true, notes: [{ id: 100, author: { id: 1 } }] }),
        ];
        createComponent();
      });

      it('expands collapsed discussions', () => {
        expect(store.expandDiscussion).toHaveBeenCalledWith(expect.objectContaining({ id: '1' }));
      });
    });

    describe('when hash does not match any note', () => {
      beforeEach(() => {
        setWindowLocation('https://example.com/diffs#note_999');
        store.discussions = [createDiscussion({ hidden: true })];
        createComponent();
      });

      it('does not expand', () => {
        expect(store.expandDiscussion).not.toHaveBeenCalled();
      });
    });

    describe('when there is no note hash', () => {
      beforeEach(() => {
        setWindowLocation('https://example.com/diffs#diff_abc');
        store.discussions = [createDiscussion({ hidden: true })];
        createComponent();
      });

      it('does not expand', () => {
        expect(store.expandDiscussion).not.toHaveBeenCalled();
      });
    });
  });
});
