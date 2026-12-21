import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlCollapse, GlIcon, GlSkeletonLoader, GlSprintf } from '@gitlab/ui';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import DuoQuestionDescriptionDiff from 'ee/work_items/components/notes/duo_question_description_diff.vue';
import descriptionVersionDiffQuery from 'ee/work_items/graphql/notes/description_version_diff.query.graphql';

Vue.use(VueApollo);

const NOTE_ID = 'gid://gitlab/Note/2428';
const DIFF = '<span class="idiff">Seeded.</span><span class="idiff addition">↵\nThe chart.</span>';

const diffResponse = (diff = DIFF) => ({
  data: {
    note: {
      __typename: 'Note',
      id: NOTE_ID,
      systemNoteMetadata: {
        __typename: 'SystemNoteMetadata',
        id: 'gid://gitlab/SystemNoteMetadata/72',
        descriptionVersion: {
          __typename: 'DescriptionVersion',
          id: 'gid://gitlab/DescriptionVersion/9',
          diff,
        },
      },
    },
  },
});

describe('DuoQuestionDescriptionDiff', () => {
  let wrapper;
  let diffHandler;

  const createComponent = ({ handler = jest.fn().mockResolvedValue(diffResponse()) } = {}) => {
    diffHandler = handler;

    wrapper = shallowMountExtended(DuoQuestionDescriptionDiff, {
      apolloProvider: createMockApollo([[descriptionVersionDiffQuery, diffHandler]]),
      propsData: { noteId: NOTE_ID },
      stubs: { GlSprintf },
    });
  };

  const findToggle = () => wrapper.findComponentByTestId('duo-question-description-diff-toggle');
  const findCollapse = () => wrapper.findComponent(GlCollapse);
  const findDiff = () => wrapper.findByTestId('duo-question-description-diff');
  const expand = async () => {
    findToggle().vm.$emit('click');
    await nextTick();
  };

  describe('when collapsed', () => {
    beforeEach(() => createComponent());

    it('says that GitLab Duo changed the description', () => {
      expect(wrapper.findComponent(GlIcon).props('name')).toBe('doc-text');
      expect(wrapper.findByTestId('duo-question-description-diff-note').text()).toBe(
        'GitLab Duo changed the description to reflect this decision',
      );
    });

    it('offers to show the description changes', () => {
      expect(findToggle().text()).toBe('Show changes');
      expect(findToggle().attributes('aria-expanded')).toBe('false');
      expect(findToggle().attributes('aria-controls')).toBe('duo-question-description-diff-2428');
      expect(findCollapse().props('visible')).toBe(false);
    });

    it('does not fetch the diff', () => {
      expect(diffHandler).not.toHaveBeenCalled();
    });
  });

  describe('when expanded', () => {
    beforeEach(async () => {
      createComponent();
      await expand();
    });

    it('fetches the diff of the system note', () => {
      expect(diffHandler).toHaveBeenCalledWith({ noteId: NOTE_ID });
    });

    it('renders only the changed lines of the diff', async () => {
      await waitForPromises();

      expect(findCollapse().props('visible')).toBe(true);
      expect(findToggle().text()).toBe('Hide changes');
      expect(findDiff().html()).toContain(
        '<span class="idiff">Seeded.</span><span class="idiff addition">↵</span>\n<span class="idiff addition">The chart.</span>',
      );
    });

    describe('and expanded again', () => {
      beforeEach(async () => {
        await waitForPromises();
        await expand();
        await expand();
        await waitForPromises();
      });

      it('does not fetch the diff again', () => {
        expect(diffHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('when the diff is loading', () => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockReturnValue(new Promise(() => {})) });
      await expand();
    });

    it('shows a skeleton', () => {
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
      expect(findDiff().exists()).toBe(false);
    });
  });

  describe('when the version has no diff', () => {
    beforeEach(async () => {
      createComponent({ handler: jest.fn().mockResolvedValue(diffResponse(null)) });
      await expand();
      await waitForPromises();
    });

    it('says the changes are no longer available', () => {
      expect(findDiff().exists()).toBe(false);
      expect(findCollapse().text()).toBe('The description changes are no longer available.');
    });
  });

  describe('when fetching the diff fails', () => {
    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      createComponent({ handler: jest.fn().mockRejectedValue(new Error('Network error')) });
      await expand();
      await waitForPromises();
    });

    it('reports the error', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
    });

    it('emits an error', () => {
      expect(wrapper.emitted('error')).toEqual([
        ['Something went wrong while fetching description changes. Please try again.'],
      ]);
    });

    it('collapses the changes again', () => {
      expect(findCollapse().props('visible')).toBe(false);
      expect(findToggle().text()).toBe('Show changes');
    });

    describe('and expanded again', () => {
      beforeEach(async () => {
        diffHandler.mockResolvedValue(diffResponse());
        await expand();
        await waitForPromises();
      });

      it('fetches the diff again', () => {
        expect(diffHandler).toHaveBeenCalledTimes(2);
        expect(findDiff().exists()).toBe(true);
      });
    });
  });
});
