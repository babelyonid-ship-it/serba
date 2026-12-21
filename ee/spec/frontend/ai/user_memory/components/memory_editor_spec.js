import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlFormCharacterCount, GlFormTextarea, GlIcon, GlLoadingIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import MemoryEditor, { AUTOSAVE_DELAY_MS } from 'ee/ai/user_memory/components/memory_editor.vue';
import MemoryEmptyState from 'ee/ai/user_memory/components/memory_empty_state.vue';
import { USER_MEMORY_DISABLED_ERROR } from 'ee/ai/user_memory/constants';
import getAiUserMemory from 'ee/ai/user_memory/graphql/queries/user_memory.query.graphql';
import aiUserMemoryUpdate from 'ee/ai/user_memory/graphql/mutations/update_user_memory.mutation.graphql';

jest.mock('~/alert');
jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const SCOPE = { namespaceId: 'gid://gitlab/Group/22' };
const MAX_LENGTH = 5000;
const SAVED = 'Use tabs.';
const GROUP_NAME = 'Acme Corp';
const TWO_DAYS_AGO = new Date(Date.now() - 2 * 24 * 60 * 60 * 1000).toISOString();

const versionOf = (content) => `version-of-${content}`;

const memoryRecord = (content) => ({
  __typename: 'AiUserMemory',
  content,
  version: versionOf(content),
  updatedAt: TWO_DAYS_AGO,
});

const memoryResponse = (content) => ({
  data: {
    currentUser: {
      __typename: 'CurrentUser',
      id: 'gid://gitlab/User/1',
      aiUserMemory: content === null ? null : memoryRecord(content),
    },
  },
});

const updateResponse = (errors = [], content = null, conflict = false) => ({
  data: {
    aiUserMemoryUpdate: {
      __typename: 'AiUserMemoryUpdatePayload',
      userMemory: content && memoryRecord(content),
      conflict,
      errors,
    },
  },
});
const conflictResponse = (content = null) =>
  updateResponse(['The memory changed since you last loaded it.'], content, true);
const saveHandler = () => jest.fn(({ content }) => Promise.resolve(updateResponse([], content)));

describe('MemoryEditor', () => {
  let wrapper;
  let queryHandler;
  let mutationHandler;

  const createComponent = ({
    content = SAVED,
    mutation,
    groupName = GROUP_NAME,
    scope = SCOPE,
    handler = jest.fn().mockResolvedValue(memoryResponse(content)),
    attachTo,
    stubs = { MemoryEmptyState: true },
  } = {}) => {
    queryHandler = handler;
    mutationHandler = mutation ? jest.fn().mockResolvedValue(mutation) : saveHandler();

    wrapper = mountExtended(MemoryEditor, {
      apolloProvider: createMockApollo([
        [getAiUserMemory, queryHandler],
        [aiUserMemoryUpdate, mutationHandler],
      ]),
      propsData: { scope, groupName, maxLength: MAX_LENGTH },
      stubs,
      attachTo,
    });
  };

  const findTextarea = () => wrapper.findComponent(GlFormTextarea);
  const findCount = () => wrapper.findComponent(GlFormCharacterCount);
  const findSaveStatus = () => wrapper.findByTestId('save-status');
  const findSavedStatus = () => wrapper.findByTestId('saved-status');
  const findUndoButton = () => wrapper.findComponentByTestId('undo-button');
  const findHeading = () => wrapper.findByTestId('memory-heading');
  const findOverLimitStatus = () => wrapper.findByTestId('over-limit-status');
  const findConflictAlert = () => wrapper.findByTestId('conflict-alert');
  const findOverwriteButton = () => wrapper.findComponentByTestId('overwrite-button');
  const findDiscardButton = () => wrapper.findComponentByTestId('discard-button');
  const findEmptyState = () => wrapper.findComponent(MemoryEmptyState);
  const type = async (value) => {
    findTextarea().vm.$emit('input', value);
    await nextTick();
  };
  const autosave = async () => {
    jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
    await waitForPromises();
  };
  const holdNextSave = () => {
    let finish;
    mutationHandler.mockImplementationOnce(
      () =>
        new Promise((resolve) => {
          finish = resolve;
        }),
    );
    return (content) => finish(updateResponse([], content));
  };

  describe('when memory loads', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('queries memory for the namespace and shows it', () => {
      expect(queryHandler).toHaveBeenCalledWith(SCOPE);
      expect(findTextarea().props('value')).toBe(SAVED);
    });

    it('labels the textarea with a heading that names the group', () => {
      expect(findHeading().text()).toBe('What GitLab Duo remembers in Acme Corp');
      expect(findTextarea().attributes('aria-labelledby')).toBe(findHeading().attributes('id'));
    });

    it('shows the last saved time, with no Undo', () => {
      expect(findSavedStatus().text()).toBe('Saved 2 days ago');
      expect(findUndoButton().exists()).toBe(false);
    });

    it('counts characters against the limit from the prop, with a thousands separator', () => {
      expect(findCount().props('limit')).toBe(MAX_LENGTH);
      expect(findCount().text()).toContain('4,991 characters remaining');
    });

    it('counts characters over the limit for text that is too long', async () => {
      await type('a'.repeat(MAX_LENGTH + 10));

      expect(findCount().text()).toContain('10 characters over limit');
    });

    describe('counts code points, as the backend does', () => {
      it('counts an emoji as 1 character', async () => {
        await type('😀'.repeat(10));

        expect(findCount().text()).toContain('4,990 characters remaining');
      });

      it('counts each code point of a joined emoji', async () => {
        await type('👨‍👩‍👧');

        expect(findCount().text()).toContain('4,995 characters remaining');
      });

      it('counts emoji over the limit by code points', async () => {
        await type('😀'.repeat(MAX_LENGTH + 1));

        expect(findCount().text()).toContain('1 character over limit');
      });

      it('shows no characters remaining at the limit', async () => {
        await type(`${'😀'.repeat(MAX_LENGTH - 1)}a`);

        expect(findCount().text()).toContain('0 characters remaining');
      });
    });
  });

  describe('autosave', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('saves after the user stops typing', async () => {
      await type('Use spaces.');

      expect(findSavedStatus().exists()).toBe(false);
      expect(mutationHandler).not.toHaveBeenCalled();

      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(1);
      expect(mutationHandler).toHaveBeenCalledWith({
        ...SCOPE,
        content: 'Use spaces.',
        version: versionOf(SAVED),
      });
      expect(findSavedStatus().text()).toMatch(/^Saved just now\s+·\s+Undo$/);
      expect(createAlert).not.toHaveBeenCalled();
      expect(wrapper.emitted('save')).toHaveLength(1);
    });

    it('announces the save status to assistive technology', async () => {
      await type('Use spaces.');
      await autosave();

      expect(findSaveStatus().attributes('role')).toBe('status');
      expect(findSaveStatus().text()).toContain('Saved just now');
    });

    it('shows a green check and an Undo link', async () => {
      await type('Use spaces.');
      await autosave();

      expect(findSavedStatus().findComponent(GlIcon).props()).toMatchObject({
        name: 'check',
        variant: 'success',
      });
      expect(findUndoButton().props('variant')).toBe('link');
    });

    it('sends null once for whitespace-only text and does not loop', async () => {
      await type('   ');
      await autosave();
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(1);
      expect(mutationHandler).toHaveBeenCalledWith({
        ...SCOPE,
        content: null,
        version: versionOf(SAVED),
      });
    });

    it('does not save content over the limit and marks the field', async () => {
      await type('x'.repeat(MAX_LENGTH + 1));
      await autosave();

      expect(mutationHandler).not.toHaveBeenCalled();
      expect(findTextarea().props('state')).toBe(false);
      expect(findCount().text()).toContain('1 character over limit');
      expect(findOverLimitStatus().text()).toBe(
        'Not saved. Remove 1 character to save your changes.',
      );
      expect(findSavedStatus().exists()).toBe(false);
    });

    describe('counts code points, as the backend does', () => {
      it('saves emoji text at the limit', async () => {
        const content = '😀'.repeat(MAX_LENGTH);
        await type(content);
        await autosave();

        expect(mutationHandler).toHaveBeenCalledWith({
          ...SCOPE,
          content,
          version: versionOf(SAVED),
        });
        expect(findTextarea().props('state')).toBe(null);
        expect(findOverLimitStatus().exists()).toBe(false);
      });

      it('does not save emoji text over the limit and counts the extra code points', async () => {
        await type('😀'.repeat(MAX_LENGTH + 1));
        await autosave();

        expect(mutationHandler).not.toHaveBeenCalled();
        expect(findTextarea().props('state')).toBe(false);
        expect(findOverLimitStatus().text()).toBe(
          'Not saved. Remove 1 character to save your changes.',
        );
      });
    });

    it('saves pending edits as the editor closes', async () => {
      await type('Unsaved');

      wrapper.destroy();
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledWith({
        ...SCOPE,
        content: 'Unsaved',
        version: versionOf(SAVED),
      });
    });

    it('keeps the editor and Undo visible after the user clears all text', async () => {
      await type('');
      await autosave();

      expect(findTextarea().exists()).toBe(true);
      expect(findEmptyState().exists()).toBe(false);
      expect(findUndoButton().exists()).toBe(true);
    });

    it('reschedules a save after the draft diverged while a save was in flight', async () => {
      const resolveSave = holdNextSave();

      await type('B');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();
      await type('A');

      resolveSave('B');
      await waitForPromises();
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'A',
        version: versionOf('B'),
      });
    });

    it('does not save early while the user is still typing after a save returns', async () => {
      const resolveFirst = holdNextSave();

      await type('B');
      await autosave();
      await type('BC');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS / 2);
      resolveFirst('B');
      await waitForPromises();
      await type('BCD');

      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS / 2);
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(1);

      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'BCD',
        version: versionOf('B'),
      });
    });

    it('does not re-save or lose the undo target after a raced-ahead save catches up', async () => {
      const resolveFirst = holdNextSave();

      await type('B');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();
      await type('A');
      await autosave();

      resolveFirst('B');
      await waitForPromises();
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(findUndoButton().exists()).toBe(true);
    });

    it('does not re-save or lose the undo target after the draft returns to the in-flight content', async () => {
      const resolveFirst = holdNextSave();

      await type('A');
      await autosave();
      await type('AB');
      await type('A');

      resolveFirst('A');
      await waitForPromises();
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(1);

      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: SAVED,
        version: versionOf('A'),
      });
    });

    it('does not duplicate a queued save after the first save finishes and the second is slow', async () => {
      const resolveFirst = holdNextSave();

      await type('A');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();
      await type('B');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();

      expect(mutationHandler).toHaveBeenCalledTimes(1);

      let resolveSecond;
      mutationHandler.mockImplementationOnce(
        () =>
          new Promise((resolve) => {
            resolveSecond = resolve;
          }),
      );

      resolveFirst('A');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(2);

      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS + 1);
      await nextTick();

      expect(mutationHandler).toHaveBeenCalledTimes(2);

      resolveSecond(updateResponse([], 'B'));
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(findUndoButton().exists()).toBe(true);

      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'A',
        version: versionOf('B'),
      });
    });

    it('skips a queued save after the draft returns to the saved content', async () => {
      const resolveFirst = holdNextSave();

      await type('A');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();
      await type('AB');
      await type('A');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();

      resolveFirst('A');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(1);
      expect(findUndoButton().exists()).toBe(true);
    });
  });

  describe('when the page unloads', () => {
    const unloadPage = () => {
      const event = new Event('beforeunload', { cancelable: true });
      window.dispatchEvent(event);
      return event;
    };

    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('does nothing if there is nothing to save', () => {
      expect(unloadPage().defaultPrevented).toBe(false);
      expect(mutationHandler).not.toHaveBeenCalled();
    });

    it('saves pending edits and warns the user', async () => {
      await type('Unsaved');

      expect(unloadPage().defaultPrevented).toBe(true);

      await waitForPromises();
      expect(mutationHandler).toHaveBeenCalledWith({
        ...SCOPE,
        content: 'Unsaved',
        version: versionOf(SAVED),
      });
    });

    it('warns about unsaved over-limit text without trying to save it', async () => {
      await type('a'.repeat(MAX_LENGTH + 10));

      expect(unloadPage().defaultPrevented).toBe(true);

      await waitForPromises();
      expect(mutationHandler).not.toHaveBeenCalled();
    });

    it('warns about text left dirty by a failed save', async () => {
      mutationHandler.mockResolvedValue(updateResponse(['Content is too long']));
      await type('Unsaved');
      await autosave();
      expect(findTextarea().props('value')).toBe('Unsaved');

      expect(unloadPage().defaultPrevented).toBe(true);
    });
  });

  describe('when a save fails', () => {
    it('shows the payload error, keeps the draft and emits save-error', async () => {
      createComponent({ mutation: updateResponse(['Content is too long']) });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Content is too long' }),
      );
      expect(findTextarea().props('value')).toBe('Use spaces.');
      expect(findSavedStatus().exists()).toBe(false);
      expect(wrapper.emitted('save-error')).toEqual([['Content is too long']]);
      expect(wrapper.emitted('save')).toBeUndefined();
    });

    it('emits the GraphQL error message and shows a generic alert', async () => {
      createComponent({ mutation: { errors: [{ message: 'Internal error' }] } });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();

      expect(wrapper.emitted('save-error')).toEqual([['Internal error']]);
      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Could not save your memory. Try again.' }),
      );
    });

    it.each`
      case                 | mutation
      ${'a payload error'} | ${updateResponse([USER_MEMORY_DISABLED_ERROR])}
      ${'a GraphQL error'} | ${{ errors: [{ message: USER_MEMORY_DISABLED_ERROR }] }}
    `('emits memory-off as $case and leaves the alert to the page', async ({ mutation }) => {
      createComponent({ mutation });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();

      expect(wrapper.emitted('save-error')).toEqual([[USER_MEMORY_DISABLED_ERROR]]);
      expect(createAlert).not.toHaveBeenCalled();
      expect(findTextarea().props('value')).toBe('Use spaces.');
    });

    it('dismisses the alert after the next save works', async () => {
      const dismiss = jest.fn();
      createAlert.mockReturnValue({ dismiss });
      createComponent({ mutation: updateResponse(['Content is too long']) });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();

      mutationHandler.mockResolvedValue(updateResponse([], 'Use spaces!'));
      await type('Use spaces!');
      await autosave();

      expect(dismiss).toHaveBeenCalled();
      expect(findSavedStatus().exists()).toBe(true);
    });

    it('dismisses the previous alert after a second save also fails', async () => {
      const dismiss = jest.fn();
      createAlert.mockReturnValue({ dismiss });
      createComponent({ mutation: updateResponse(['Content is too long']) });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();

      await type('Use spaces!');
      await autosave();

      expect(dismiss).toHaveBeenCalledTimes(1);
      expect(createAlert).toHaveBeenCalledTimes(2);
    });
  });

  describe('when there is no memory', () => {
    beforeEach(async () => {
      createComponent({ content: null });
      await waitForPromises();
    });

    it('shows the empty state and no textarea', () => {
      expect(findEmptyState().exists()).toBe(true);
      expect(findTextarea().exists()).toBe(false);
    });

    it('opens a focused, empty textarea after the user adds memory', async () => {
      findEmptyState().vm.$emit('add');
      await nextTick();

      expect(findEmptyState().exists()).toBe(false);
      expect(findTextarea().props()).toMatchObject({ value: '', autofocus: true });
      expect(findSavedStatus().exists()).toBe(false);
    });

    it('sends null as the version', async () => {
      findEmptyState().vm.$emit('add');
      await nextTick();
      await type('First');
      await autosave();

      expect(mutationHandler).toHaveBeenCalledWith({ ...SCOPE, content: 'First', version: null });
    });
  });

  describe('undo', () => {
    beforeEach(async () => {
      createComponent({ attachTo: document.body });
      await waitForPromises();
      await type('Use spaces.');
      await autosave();
    });

    it('restores and saves the content from before the last save', async () => {
      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: SAVED,
        version: versionOf('Use spaces.'),
      });
      expect(findTextarea().props('value')).toBe(SAVED);
      expect(findSavedStatus().text()).toBe('Saved just now');
      expect(findUndoButton().exists()).toBe(false);
    });

    it('moves focus to the textarea, because the Undo button goes away', async () => {
      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(document.activeElement).toBe(findTextarea().element);
    });

    it('does not queue a second save', async () => {
      findUndoButton().vm.$emit('click');
      await waitForPromises();
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
    });

    it('shows the error and leaves the restored text unsaved if the undo fails', async () => {
      mutationHandler.mockResolvedValue(updateResponse(['Something went wrong']));

      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Something went wrong' }),
      );
      expect(findTextarea().props('value')).toBe(SAVED);
      expect(findSavedStatus().exists()).toBe(false);
    });
  });

  describe('versions', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('sends the version of the previous save on the next save', async () => {
      await type('A');
      await autosave();
      await type('AB');
      await autosave();

      expect(mutationHandler).toHaveBeenNthCalledWith(1, {
        ...SCOPE,
        content: 'A',
        version: versionOf(SAVED),
      });
      expect(mutationHandler).toHaveBeenNthCalledWith(2, {
        ...SCOPE,
        content: 'AB',
        version: versionOf('A'),
      });
    });

    it('sends a null version after the memory was cleared', async () => {
      await type('');
      await autosave();
      await type('Again');
      await autosave();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'Again',
        version: null,
      });
    });

    it('waits for a save in flight, so a queued save sends the latest version', async () => {
      const resolveFirst = holdNextSave();

      await type('B');
      await autosave();
      await type('BC');
      jest.advanceTimersByTime(AUTOSAVE_DELAY_MS);
      await nextTick();

      expect(mutationHandler).toHaveBeenCalledTimes(1);

      resolveFirst('B');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenCalledTimes(2);
      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'BC',
        version: versionOf('B'),
      });
    });
  });

  describe('when the memory changed elsewhere', () => {
    const LATEST = 'Changed by an agent.';

    beforeEach(async () => {
      createComponent({ mutation: conflictResponse(LATEST), attachTo: document.body });
      await waitForPromises();
      await type('My edit');
      await autosave();
    });

    it('keeps the draft, shows the conflict alert and no error alert', () => {
      expect(findTextarea().props('value')).toBe('My edit');
      expect(findConflictAlert().exists()).toBe(true);
      expect(createAlert).not.toHaveBeenCalled();
      expect(wrapper.emitted('save-error')).toBeUndefined();
      expect(findSavedStatus().exists()).toBe(false);
    });

    it('pauses autosave', async () => {
      await type('My edit, more');
      await autosave();

      expect(mutationHandler).toHaveBeenCalledTimes(1);
    });

    it('discards the draft and shows the latest memory', async () => {
      findDiscardButton().vm.$emit('click');
      await waitForPromises();

      expect(findConflictAlert().exists()).toBe(false);
      expect(findTextarea().props('value')).toBe(LATEST);
      expect(mutationHandler).toHaveBeenCalledTimes(1);

      await type('Next');
      await autosave();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'Next',
        version: versionOf(LATEST),
      });
    });

    it('moves focus to the textarea after discarding, because the alert goes away', async () => {
      findDiscardButton().vm.$emit('click');
      await waitForPromises();

      expect(document.activeElement).toBe(findTextarea().element);
    });

    it('moves focus to the textarea after overwriting, because the alert goes away', async () => {
      findOverwriteButton().vm.$emit('click');
      await waitForPromises();

      expect(document.activeElement).toBe(findTextarea().element);
    });

    it('saves the draft over the latest memory after the user chooses to overwrite', async () => {
      mutationHandler.mockResolvedValue(updateResponse([], 'My edit'));

      findOverwriteButton().vm.$emit('click');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'My edit',
        version: versionOf(LATEST),
      });
      expect(findConflictAlert().exists()).toBe(false);
      expect(findTextarea().props('value')).toBe('My edit');
      expect(findUndoButton().exists()).toBe(true);
    });

    it('shows the alert again if the overwrite conflicts too', async () => {
      findOverwriteButton().vm.$emit('click');
      await waitForPromises();

      expect(findConflictAlert().exists()).toBe(true);
      expect(findTextarea().props('value')).toBe('My edit');
    });

    describe('when over the character limit', () => {
      beforeEach(async () => {
        await type('x'.repeat(MAX_LENGTH + 1));
      });

      it('disables the overwrite button', () => {
        expect(findOverwriteButton().props('disabled')).toBe(true);
      });

      it('does not send the overwrite', async () => {
        mutationHandler.mockClear();

        findOverwriteButton().vm.$emit('click');
        await waitForPromises();

        expect(mutationHandler).not.toHaveBeenCalled();
      });
    });
  });

  describe('when the saved memory was cleared', () => {
    beforeEach(async () => {
      createComponent({ mutation: updateResponse([], null) });
      await waitForPromises();
      await type('');
      await autosave();

      mutationHandler.mockResolvedValue(conflictResponse('Agent wrote this'));
      await type('My new edit');
      await autosave();
    });

    it('keeps the conflict alert visible instead of showing the empty state', async () => {
      expect(findConflictAlert().exists()).toBe(true);

      await type('');

      expect(findConflictAlert().exists()).toBe(true);
      expect(findEmptyState().exists()).toBe(false);
    });
  });

  describe('when the memory was deleted elsewhere', () => {
    beforeEach(async () => {
      createComponent({ mutation: conflictResponse(null), stubs: {}, attachTo: document.body });
      await waitForPromises();
      await type('My edit');
      await autosave();
    });

    it('discards to an empty draft', async () => {
      expect(findConflictAlert().exists()).toBe(true);

      findDiscardButton().vm.$emit('click');
      await waitForPromises();

      expect(findTextarea().exists()).toBe(false);
      expect(findEmptyState().exists()).toBe(true);
    });

    it('moves focus to the Add memory button after discarding, because the editor goes away', async () => {
      findDiscardButton().vm.$emit('click');
      await waitForPromises();

      expect(document.activeElement).toBe(wrapper.findByTestId('add-memory-button').element);
    });

    it('overwrites with a null version', async () => {
      mutationHandler.mockResolvedValue(updateResponse([], 'My edit'));

      findOverwriteButton().vm.$emit('click');
      await waitForPromises();

      expect(mutationHandler).toHaveBeenLastCalledWith({
        ...SCOPE,
        content: 'My edit',
        version: null,
      });
    });
  });

  describe('when undo conflicts', () => {
    it('shows the conflict alert and keeps the restored text', async () => {
      createComponent();
      await waitForPromises();
      await type('Use spaces.');
      await autosave();
      mutationHandler.mockResolvedValue(conflictResponse('Changed elsewhere'));

      findUndoButton().vm.$emit('click');
      await waitForPromises();

      expect(findConflictAlert().exists()).toBe(true);
      expect(findTextarea().props('value')).toBe(SAVED);
    });
  });

  describe('when clearing the text conflicts', () => {
    it('keeps the cleared draft and shows the conflict alert', async () => {
      createComponent({ mutation: conflictResponse('Changed elsewhere') });
      await waitForPromises();
      await type('');
      await autosave();

      expect(findConflictAlert().exists()).toBe(true);
      expect(findTextarea().props('value')).toBe('');
      expect(createAlert).not.toHaveBeenCalled();
    });
  });

  describe('when the tab becomes visible', () => {
    const showTab = () => {
      document.dispatchEvent(new Event('visibilitychange'));
      return waitForPromises();
    };

    beforeEach(async () => {
      createComponent();
      await waitForPromises();
      queryHandler.mockResolvedValue(memoryResponse('Changed by an agent.'));
    });

    it('loads the latest memory if the draft is clean', async () => {
      await showTab();

      expect(queryHandler).toHaveBeenCalledTimes(2);
      expect(findTextarea().props('value')).toBe('Changed by an agent.');
    });

    it('does not replace a dirty draft', async () => {
      await type('My edit');
      await showTab();

      expect(queryHandler).toHaveBeenCalledTimes(1);
      expect(findTextarea().props('value')).toBe('My edit');
    });

    it('preserves the saved-just-now state if the memory did not change', async () => {
      await type('Use spaces.');
      await autosave();

      expect(findUndoButton().exists()).toBe(true);

      queryHandler.mockResolvedValue(memoryResponse('Use spaces.'));
      await showTab();

      expect(findTextarea().props('value')).toBe('Use spaces.');
      expect(findUndoButton().exists()).toBe(true);
    });

    it('does not replace a draft the user edits while the refresh is loading', async () => {
      let resolveRefresh;
      queryHandler.mockReturnValueOnce(
        new Promise((resolve) => {
          resolveRefresh = resolve;
        }),
      );

      document.dispatchEvent(new Event('visibilitychange'));
      await nextTick();

      await type('My edit');

      resolveRefresh({
        data: { currentUser: { aiUserMemory: memoryRecord('Changed by an agent.') } },
      });
      await waitForPromises();

      expect(findTextarea().props('value')).toBe('My edit');
    });

    it('reports a failed refresh to Sentry without showing an alert', async () => {
      const error = new Error('Network error');
      queryHandler.mockRejectedValueOnce(error);
      await showTab();

      expect(Sentry.captureException).toHaveBeenCalledWith(error);
      expect(createAlert).not.toHaveBeenCalled();
      expect(findTextarea().props('value')).toBe(SAVED);
    });

    it('stops listening after unmount', async () => {
      wrapper.destroy();
      await showTab();

      expect(queryHandler).toHaveBeenCalledTimes(1);
    });
  });

  it('passes the group name to the empty state', async () => {
    createComponent({ content: null });
    await waitForPromises();

    expect(findEmptyState().props('groupName')).toBe(GROUP_NAME);
    expect(findHeading().exists()).toBe(false);
  });

  it('shows a loading icon and no editor while loading', () => {
    createComponent();

    expect(wrapper.findComponent(GlLoadingIcon).exists()).toBe(true);
    expect(findTextarea().exists()).toBe(false);
  });

  it('shows an error and hides the editor if loading fails, so autosave cannot overwrite unseen memory', async () => {
    createComponent({ handler: jest.fn().mockRejectedValue(new Error('boom')) });
    await waitForPromises();

    expect(createAlert).toHaveBeenCalledWith(
      expect.objectContaining({ message: 'Could not load your memory. Refresh the page.' }),
    );
    expect(findTextarea().exists()).toBe(false);
  });

  it('queries and saves memory for the organization scope', async () => {
    const scope = { organizationId: 'gid://gitlab/Organizations::Organization/1' };
    createComponent({ scope, groupName: '' });
    await waitForPromises();

    expect(queryHandler).toHaveBeenCalledWith(scope);
    expect(findTextarea().props('value')).toBe(SAVED);

    await type('Use spaces.');
    await autosave();

    expect(mutationHandler).toHaveBeenCalledWith({
      ...scope,
      content: 'Use spaces.',
      version: versionOf(SAVED),
    });
  });

  it('shows a generic heading without a group name', async () => {
    createComponent({ groupName: '' });
    await waitForPromises();

    expect(findHeading().text()).toBe('What GitLab Duo remembers');
  });
});
