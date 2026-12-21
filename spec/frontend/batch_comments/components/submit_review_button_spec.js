import Vue from 'vue';
import { GlButton } from '@gitlab/ui';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SubmitReviewButton from '~/batch_comments/components/submit_review_button.vue';
import { globalAccessorPlugin } from '~/pinia/plugins';
import { useLegacyDiffs } from '~/diffs/stores/legacy_diffs';
import { useNotes } from '~/notes/store/legacy_notes';
import { useBatchComments } from '~/batch_comments/store';

Vue.use(PiniaVuePlugin);

describe('SubmitReviewButton', () => {
  let wrapper;
  let pinia;

  const findButton = () => wrapper.findComponent(GlButton);

  const createComponent = () => {
    wrapper = shallowMountExtended(SubmitReviewButton, {
      global: { plugins: [pinia] },
    });
  };

  beforeEach(() => {
    pinia = createTestingPinia({
      plugins: [globalAccessorPlugin],
    });
    useLegacyDiffs();
    useNotes();
    useNotes().isNotesFetched = true;
    useBatchComments();
    useBatchComments().fetchDrafts.mockResolvedValue();
    useBatchComments().isDraftsFetched = true;
    useBatchComments().isReviewer = true;
  });

  describe('when drafts are not empty', () => {
    beforeEach(() => {
      useBatchComments().drafts = [{}];
      useBatchComments().isReviewer = false;
      createComponent();
    });

    it('shows toggle button', () => {
      expect(findButton().exists()).toBe(true);
    });
  });

  describe('when user is a reviewer', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows toggle button', () => {
      expect(findButton().exists()).toBe(true);
    });
  });

  describe('when user is not a reviewer and there are no drafts', () => {
    beforeEach(() => {
      useBatchComments().isReviewer = false;
      createComponent();
    });

    it('hides toggle button', () => {
      expect(findButton().exists()).toBe(false);
    });
  });

  it('shows button in loading state while notes are loading', () => {
    useNotes().isNotesFetched = false;
    createComponent();
    expect(findButton().exists()).toBe(true);
    expect(findButton().props('loading')).toBe(true);
    expect(findButton().props('disabled')).toBe(true);
  });

  it('shows button in loading state while drafts are loading', () => {
    useBatchComments().isDraftsFetched = false;
    createComponent();
    expect(findButton().exists()).toBe(true);
    expect(findButton().props('loading')).toBe(true);
    expect(findButton().props('disabled')).toBe(true);
  });

  describe('when all data is loaded', () => {
    beforeEach(() => {
      createComponent();
    });

    it('shows button as interactive', () => {
      expect(findButton().props('loading')).toBe(false);
      expect(findButton().props('disabled')).toBe(false);
    });
  });

  it('shows drafts count', () => {
    useBatchComments().drafts = [{}];
    createComponent();
    expect(findButton().props('count')).toBe(1);
  });

  it('hides drafts count', () => {
    createComponent();
    expect(findButton().props('count')).toBeNull();
  });

  it('opens drawer', async () => {
    createComponent();
    await findButton().vm.$emit('click');
    expect(useBatchComments().setDrawerOpened).toHaveBeenCalledWith(true);
  });
});
