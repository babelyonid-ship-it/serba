import { GlDrawer, GlModal } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import { mockTracking } from 'helpers/tracking_helper';
import ReviewDrawer from '~/batch_comments/components/review_drawer.vue';
import PreviewItem from '~/batch_comments/components/preview_item.vue';
import { globalAccessorPlugin } from '~/pinia/plugins';
import { useLegacyDiffs } from '~/diffs/stores/legacy_diffs';
import diffsEventHub from '~/diffs/event_hub';
import { useNotes } from '~/notes/store/legacy_notes';
import { useDiscussions } from '~/notes/store/discussions';
import { useBatchComments } from '~/batch_comments/store';
import markdownEditorEventHub from '~/vue_shared/components/markdown/eventhub';
import MarkdownField from '~/vue_shared/components/markdown/field.vue';
import { CLEAR_AUTOSAVE_ENTRY_EVENT } from '~/vue_shared/constants';
import reviewDrawerQuery from '~/batch_comments/queries/review_drawer.query.graphql';
import toast from '~/vue_shared/plugins/global_toast';
import { createAlert } from '~/alert';

jest.mock('~/vue_shared/plugins/global_toast');
jest.mock('~/alert');

jest.mock('~/autosave');
jest.mock('~/vue_shared/components/markdown/eventhub');

Vue.use(PiniaVuePlugin);
Vue.use(VueApollo);

describe('ReviewDrawer', () => {
  let wrapper;
  let pinia;
  let trackingSpy;

  const findDrawer = () => wrapper.findComponent(GlDrawer);
  const findDrawerHeading = () => wrapper.findByTestId('reviewer-drawer-heading');
  const findCommentTextarea = () => wrapper.findByTestId('comment-textarea');
  const findSubmitButton = () => wrapper.findComponentByTestId('submit-review-button');
  const findForm = () => wrapper.findComponentByTestId('submit-gl-form');
  const findPlaceholderField = () => wrapper.findComponentByTestId('placeholder-input-field');
  const findDiscardReviewButton = () => wrapper.findComponentByTestId('discard-review-btn');
  const findDiscardReviewModal = () =>
    wrapper
      .findAllComponents(GlModal)
      .wrappers.find((modal) => modal.props('modalId') === 'discard-review-modal');
  const findMarkdownField = () => wrapper.findComponent(MarkdownField);
  const findAssignReviewerHint = () => wrapper.findByTestId('assign-reviewer-hint');

  const submitForm = async () => {
    await findPlaceholderField().vm.$emit('focus');

    await findCommentTextarea().setValue('Hello world');

    await findForm().vm.$emit('submit', { preventDefault: jest.fn() });
  };

  const submitDrawerForm = () => findForm().vm.$emit('submit', { preventDefault: jest.fn() });

  const createComponent = ({
    canApprove = true,
    canUpdate = true,
    reviewers = [],
    approvedBy = [],
    allowsMultipleReviewers = true,
    author = { id: 'gid://gitlab/User/99' },
    attachTo,
  } = {}) => {
    const requestHandlers = [
      [
        reviewDrawerQuery,
        () =>
          Promise.resolve({
            data: {
              project: {
                id: 1,
                mergeRequest: {
                  id: 1,
                  allowsMultipleReviewers,
                  author,
                  userPermissions: {
                    canApprove,
                    updateMergeRequest: canUpdate,
                  },
                  reviewers: {
                    nodes: reviewers,
                  },
                  approvedBy: {
                    nodes: approvedBy,
                  },
                },
              },
            },
          }),
      ],
    ];
    const apolloProvider = createMockApollo(requestHandlers);

    trackingSpy = mockTracking(undefined, null, jest.spyOn);
    wrapper = mountExtended(ReviewDrawer, {
      global: { plugins: [pinia] },
      apolloProvider,
      attachTo,
      stubs: { PreviewItem: stubComponent(PreviewItem) },
    });
  };

  beforeEach(() => {
    pinia = createTestingPinia({
      plugins: [globalAccessorPlugin],
    });
    useLegacyDiffs().projectPath = 'gitlab-org/gitlab';
    useNotes().noteableData.id = 1;
    useNotes().noteableData.preview_note_path = '/preview';
    useNotes().noteableData.noteableType = 'merge_request';
    useNotes().noteableData.diff_head_sha = 'abc123def456';
    useNotes().notesData.markdownDocsPath = '/markdown/docs';
    useNotes().notesData.quickActionsDocsPath = '/quickactions/docs';
    useBatchComments();
  });

  it('shows drawer', () => {
    useBatchComments().drawerOpened = true;
    createComponent();
    expect(findDrawer().props('open')).toBe(true);
  });

  it('hides drawer', () => {
    createComponent();
    findDrawer().vm.$emit('close');
    expect(useBatchComments().setDrawerOpened).toHaveBeenCalledWith(false);
  });

  describe('when Escape is pressed', () => {
    const pressEscape = (element) => {
      // Vue skips listeners attached at the same Date.now() as the event, and the test clock is frozen.
      jest.spyOn(Date, 'now').mockReturnValue(Date.now() + 1);

      element.dispatchEvent(
        new KeyboardEvent('keydown', {
          key: 'Escape',
          keyCode: 27,
          bubbles: true,
          cancelable: true,
        }),
      );
    };
    const preventEscape = (element) =>
      element.addEventListener('keydown', (e) => e.preventDefault(), { once: true });

    beforeEach(async () => {
      useBatchComments().drawerOpened = true;
      createComponent({ attachTo: document.body });
      await findPlaceholderField().vm.$emit('focus');
    });

    describe('when a suggestion list is open in the comment field', () => {
      beforeEach(() => {
        preventEscape(findCommentTextarea().element);
      });

      it('closes only the list, then closes the drawer on the next Escape', () => {
        pressEscape(findCommentTextarea().element);

        expect(useBatchComments().setDrawerOpened).not.toHaveBeenCalled();

        pressEscape(findCommentTextarea().element);

        expect(useBatchComments().setDrawerOpened).toHaveBeenCalledWith(false);
      });
    });

    describe('when an element that is not a textarea handles the Escape', () => {
      beforeEach(() => {
        preventEscape(findDrawerHeading().element);
      });

      it('closes the drawer', () => {
        pressEscape(findDrawerHeading().element);

        expect(useBatchComments().setDrawerOpened).toHaveBeenCalledWith(false);
      });
    });
  });

  describe.each`
    draftsCount | heading
    ${0}        | ${'No pending comments'}
    ${1}        | ${'1 pending comment'}
    ${2}        | ${'2 pending comments'}
  `('with draftsCount as $draftsCount', ({ draftsCount, heading }) => {
    it(`renders heading as ${heading}`, () => {
      useBatchComments().drafts = new Array(draftsCount).fill({});
      useBatchComments().drawerOpened = true;
      createComponent();
      expect(findDrawerHeading().text()).toBe(heading);
    });
  });

  describe('assign reviewer hint', () => {
    beforeEach(() => {
      useNotes().userData = { id: 1 };
      useBatchComments().drawerOpened = true;
    });

    describe('when the current user is not a reviewer', () => {
      beforeEach(async () => {
        createComponent({
          reviewers: [{ id: 'gid://gitlab/User/2' }],
        });
        await waitForPromises();
      });

      it('shows the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(true);
        expect(findAssignReviewerHint().text()).toBe('You will be added as a reviewer.');
      });
    });

    it('does not show the hint until the reviewers query resolves', async () => {
      createComponent({
        reviewers: [{ id: 'gid://gitlab/User/2' }],
      });

      expect(findAssignReviewerHint().exists()).toBe(false);

      await waitForPromises();

      expect(findAssignReviewerHint().exists()).toBe(true);
    });

    describe('when the current user is already a reviewer', () => {
      beforeEach(async () => {
        createComponent({
          reviewers: [{ id: 'gid://gitlab/User/1' }],
        });
        await waitForPromises();
      });

      it('hides the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(false);
      });
    });

    describe('when multiple reviewers are not allowed and one is already assigned', () => {
      beforeEach(async () => {
        createComponent({
          allowsMultipleReviewers: false,
          reviewers: [{ id: 'gid://gitlab/User/2' }],
        });
        await waitForPromises();
      });

      it('hides the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(false);
      });
    });

    describe('when multiple reviewers are not allowed but none is assigned yet', () => {
      beforeEach(async () => {
        createComponent({
          allowsMultipleReviewers: false,
          reviewers: [],
        });
        await waitForPromises();
      });

      it('shows the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(true);
      });
    });

    describe('when the current user is the merge request author', () => {
      beforeEach(async () => {
        createComponent({
          author: { id: 'gid://gitlab/User/1' },
          reviewers: [],
        });
        await waitForPromises();
      });

      it('hides the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(false);
      });
    });

    describe('when the user cannot update the merge request', () => {
      beforeEach(async () => {
        createComponent({
          canUpdate: false,
          reviewers: [],
        });
        await waitForPromises();
      });

      it('hides the hint', () => {
        expect(findAssignReviewerHint().exists()).toBe(false);
      });
    });
  });

  it('renders list of preview items', () => {
    useBatchComments().drafts = [{ id: 1 }, { id: 2 }];
    useBatchComments().drawerOpened = true;
    createComponent();

    const previewItems = wrapper.findAllComponents(PreviewItem);

    expect(previewItems).toHaveLength(2);
    expect(previewItems.at(0).props()).toMatchObject(expect.objectContaining({ draft: { id: 1 } }));
    expect(previewItems.at(1).props()).toMatchObject(expect.objectContaining({ draft: { id: 2 } }));
  });

  describe('when clicking a draft', () => {
    it('emits draft-click with the draft so navigation can be delegated', async () => {
      const draft = { id: 1 };
      useBatchComments().drafts = [draft];
      useBatchComments().drawerOpened = true;
      createComponent();

      await wrapper.findComponent(PreviewItem).vm.$emit('click', draft);

      expect(wrapper.emitted('draft-click')).toEqual([[draft]]);
    });
  });

  it('calls publishReview with note data', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await submitForm();

    expect(useBatchComments().publishReview).toHaveBeenCalledWith(
      expect.objectContaining({
        note: 'Hello world',
        approve: false,
        reviewer_state: 'reviewed',
        merge_request_diff_head_sha: 'abc123def456',
      }),
    );
  });

  it('emits CLEAR_AUTOSAVE_ENTRY_EVENT with autosave key', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await findPlaceholderField().vm.$emit('focus');

    findCommentTextarea().setValue('Hello world');

    findForm().vm.$emit('submit', { preventDefault: jest.fn() });

    await waitForPromises();

    expect(markdownEditorEventHub.$emit).toHaveBeenCalledWith(
      CLEAR_AUTOSAVE_ENTRY_EVENT,
      'submit_review_dropdown/1',
    );
  });

  it('clears textarea value', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await findPlaceholderField().vm.$emit('focus');

    findCommentTextarea().setValue('Hello world');

    findForm().vm.$emit('submit', { preventDefault: jest.fn() });

    await waitForPromises();

    expect(findCommentTextarea().element.value).toBe('');
  });

  it('tracks submit action', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await findPlaceholderField().vm.$emit('focus');

    findCommentTextarea().setValue('Hello world');

    findForm().vm.$emit('submit', { preventDefault: jest.fn() });

    expect(trackingSpy).toHaveBeenCalledWith(undefined, 'save_markdown', {
      label: 'markdown_editor',
      property: 'MergeRequest_review',
    });
  });

  it('switches to the overview tab after submit', async () => {
    useDiscussions().discussions = [
      { id: 1, notes: [{ id: 1, userData: {}, author: { id: useNotes().userData.id } }] },
    ];
    window.mrTabs = { tabShown: jest.fn() };

    useBatchComments().drawerOpened = true;

    createComponent();

    await submitForm();

    await waitForPromises();

    useDiscussions().discussions[0].notes[0].id = 2;

    await nextTick();

    expect(window.mrTabs.tabShown).toHaveBeenCalledWith('show');
  });

  it('sets submit dropdown to loading', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await submitForm();

    expect(findSubmitButton().props('loading')).toBe(true);
  });

  describe.each`
    value
    ${'approved'}
    ${'reviewed'}
    ${'requested_changes'}
  `('when submitting with $value review state', ({ value }) => {
    beforeEach(async () => {
      useBatchComments().drawerOpened = true;

      createComponent();

      await waitForPromises();

      await findPlaceholderField().vm.$emit('focus');

      await wrapper.find(`.custom-control-input[value="${value}"]`).trigger('change');

      findCommentTextarea().setValue('Hello world');

      findForm().vm.$emit('submit', { preventDefault: jest.fn() });
    });

    it('sends the review state to api', () => {
      expect(useBatchComments().publishReview).toHaveBeenCalledWith(
        expect.objectContaining({
          reviewer_state: value,
        }),
      );
    });
  });

  describe('when submitting with approved state', () => {
    beforeEach(async () => {
      jest.spyOn(diffsEventHub, '$emit');
      useBatchComments().drawerOpened = true;
      useBatchComments().drafts = [{ id: 1 }];
      createComponent();
      await waitForPromises();
      await findPlaceholderField().vm.$emit('focus');
      await wrapper.find('.custom-control-input[value="approved"]').trigger('change');
      findCommentTextarea().setValue('Looks good');
      findForm().vm.$emit('submit', { preventDefault: jest.fn() });
      await waitForPromises();
    });

    it('emits approval event', () => {
      expect(diffsEventHub.$emit).toHaveBeenCalledWith('mr:reviewDrawer:submit:approval', {
        summary: 1,
        comments: 1,
      });
    });
  });

  describe('when submitting without a note', () => {
    beforeEach(async () => {
      jest.spyOn(diffsEventHub, '$emit');
      useBatchComments().drawerOpened = true;
      useBatchComments().drafts = [{ id: 1 }];
      createComponent();
      await waitForPromises();
      await wrapper.find('.custom-control-input[value="approved"]').trigger('change');
      findForm().vm.$emit('submit', { preventDefault: jest.fn() });
      await waitForPromises();
    });

    it('emits approval event with summary 0', () => {
      expect(diffsEventHub.$emit).toHaveBeenCalledWith('mr:reviewDrawer:submit:approval', {
        summary: 0,
        comments: 1,
      });
    });
  });

  it.each`
    canApprove | exists        | existsText
    ${true}    | ${undefined}  | ${'shows'}
    ${false}   | ${'disabled'} | ${'hides'}
  `(
    '$existsText approve checkbox if can_approve is $canApprove',
    async ({ canApprove, exists }) => {
      useBatchComments().drawerOpened = true;

      createComponent({ canApprove });

      await findPlaceholderField().vm.$emit('focus');

      await waitForPromises();

      expect(wrapper.findAll('input').at(1).attributes('disabled')).toBe(exists);
    },
  );

  describe.each`
    canApprove | canUpdate | approvedBy                         | disabled
    ${true}    | ${false}  | ${[]}                              | ${undefined}
    ${false}   | ${true}   | ${[]}                              | ${undefined}
    ${false}   | ${false}  | ${[{ id: 'gid://gitlab/User/1' }]} | ${undefined}
    ${false}   | ${false}  | ${[{ id: 'gid://gitlab/User/2' }]} | ${'disabled'}
    ${false}   | ${false}  | ${[]}                              | ${'disabled'}
  `(
    'when canApprove is $canApprove, canUpdate is $canUpdate, and approvedBy is $approvedBy',
    ({ canApprove, canUpdate, approvedBy, disabled }) => {
      beforeEach(async () => {
        useNotes().userData = { id: 1 };
        useBatchComments().drawerOpened = true;

        createComponent({ canApprove, canUpdate, approvedBy });

        await findPlaceholderField().vm.$emit('focus');

        await waitForPromises();
      });

      it(`sets request changes disabled to ${disabled}`, () => {
        expect(
          wrapper.find('.custom-control-input[value="requested_changes"]').attributes('disabled'),
        ).toBe(disabled);
      });
    },
  );

  describe('when the merge request is merged', () => {
    beforeEach(async () => {
      useNotes().noteableData = { ...useNotes().noteableData, state: 'merged' };
      useBatchComments().drawerOpened = true;

      createComponent({ canApprove: true });

      await findPlaceholderField().vm.$emit('focus');

      await waitForPromises();
    });

    it.each(['approved', 'requested_changes'])('disables the %s option', (value) => {
      expect(wrapper.find(`.custom-control-input[value="${value}"]`).attributes('disabled')).toBe(
        'disabled',
      );
    });
  });

  describe('when the review was published but the approval was refused', () => {
    beforeEach(async () => {
      jest.spyOn(diffsEventHub, '$emit');
      window.mrTabs = { tabShown: jest.fn() };
      useBatchComments().drafts = [];
      useBatchComments().drawerOpened = true;
      useBatchComments().publishReview.mockResolvedValue({
        review_id: 1,
        reviewer_state_error: 'Merge request is already merged',
      });

      createComponent();

      await waitForPromises();
      await wrapper.find('.custom-control-input[value="approved"]').trigger('change');

      submitDrawerForm();

      await waitForPromises();
    });

    it('shows a warning', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message:
          'Your review was submitted, but the merge request was not approved: Merge request is already merged',
        variant: 'warning',
      });
    });

    it('does not emit the approval event', () => {
      expect(diffsEventHub.$emit).not.toHaveBeenCalledWith(
        'mr:reviewDrawer:submit:approval',
        expect.anything(),
      );
    });

    it('does not switch to the overview tab', () => {
      expect(window.mrTabs.tabShown).not.toHaveBeenCalled();
    });
  });

  describe('when the review was published but changes were not requested', () => {
    beforeEach(async () => {
      useBatchComments().drafts = [];
      useBatchComments().drawerOpened = true;
      useBatchComments().publishReview.mockResolvedValue({
        review_id: 1,
        reviewer_state_error: 'You must be able to approve this merge request to request changes.',
      });

      createComponent();

      await waitForPromises();
      await wrapper.find('.custom-control-input[value="requested_changes"]').trigger('change');

      submitDrawerForm();

      await waitForPromises();
    });

    it('shows a warning', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message:
          'Your review was submitted, but changes were not requested: You must be able to approve this merge request to request changes.',
        variant: 'warning',
      });
    });
  });

  describe('when discarding a review', () => {
    beforeEach(() => {
      useBatchComments().drawerOpened = true;
      useBatchComments().drafts = [{ id: 1, file_path: 'foo' }];
    });

    describe('when clicking discard button', () => {
      it('shows modal', async () => {
        createComponent();

        expect(findDiscardReviewModal().props('visible')).toBe(false);

        findDiscardReviewButton().vm.$emit('click');

        await nextTick();

        expect(findDiscardReviewModal().props('visible')).toBe(true);
      });
    });

    describe('when primary action on modal is triggered', () => {
      beforeEach(async () => {
        createComponent();
        findDiscardReviewButton().vm.$emit('click');
        await nextTick();
        findDiscardReviewModal().vm.$emit('primary');
      });

      it('calls discardReviews', () => {
        expect(useBatchComments().discardDrafts).toHaveBeenCalled();
      });
    });

    describe('when finished', () => {
      beforeEach(async () => {
        createComponent();
        findDiscardReviewButton().vm.$emit('click');
        await nextTick();
        findDiscardReviewModal().vm.$emit('primary');
        await nextTick();
      });

      it('creates a toast message', () => {
        expect(toast).toHaveBeenCalledWith('Review discarded');
      });

      it('closes the drawer', () => {
        expect(useBatchComments().setDrawerOpened).toHaveBeenCalledWith(false);
      });
    });
  });

  describe('when drafts count is 0', () => {
    beforeEach(async () => {
      useBatchComments().drafts = [];
      useBatchComments().drawerOpened = true;
      createComponent();
      await waitForPromises();
      findForm().vm.$emit('submit', { preventDefault: jest.fn() });
    });

    it('calls publishReview', () => {
      expect(useBatchComments().publishReview).toHaveBeenCalled();
    });
  });

  describe('when drafts count is more than 0', () => {
    beforeEach(async () => {
      useBatchComments().drafts = new Array(1).fill({});
      useBatchComments().drawerOpened = true;
      createComponent();
      await waitForPromises();
      findForm().vm.$emit('submit', { preventDefault: jest.fn() });
    });

    it('calls publishReviewInBatches', () => {
      expect(useBatchComments().publishReviewInBatches).toHaveBeenCalled();
    });
  });

  describe('when the publish response has a summary note id', () => {
    beforeEach(async () => {
      useBatchComments().drafts = [];
      useBatchComments().drawerOpened = true;
      useBatchComments().publishReview.mockResolvedValue({ summary_note_id: 10 });
      useNotes().userData = { id: 1 };
      createComponent();
      await submitForm();
      await waitForPromises();
      useDiscussions().discussions = [
        { id: 'a', notes: [{ id: 10, author: { id: 1 } }] },
        { id: 'b', notes: [{ id: 20, author: { id: 1 } }] },
      ];
      await waitForPromises();
    });

    it('navigates to the summary note', () => {
      expect(window.location.hash).toBe('#note_10');
    });
  });

  describe('when some drafts fail to publish', () => {
    beforeEach(async () => {
      useBatchComments().drafts = [{ id: 1 }];
      useBatchComments().drawerOpened = true;
      useBatchComments().publishReviewInBatches.mockResolvedValue({
        unpublished_drafts: [
          { id: 1, errors: ['boom'] },
          { id: 2, errors: ['bang'] },
        ],
      });

      createComponent();
      await waitForPromises();

      submitDrawerForm();
      await waitForPromises();
    });

    it('shows a warning with the number of pending comments', () => {
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Your review was submitted, but 2 comments are still pending.',
        variant: 'warning',
      });
    });

    it('keeps the unpublished drafts', () => {
      expect(useBatchComments().clearDrafts).not.toHaveBeenCalled();
    });

    it('keeps the drawer open', () => {
      expect(useBatchComments().setDrawerOpened).not.toHaveBeenCalledWith(false);
    });
  });

  describe('failed batch publish', () => {
    beforeEach(() => {
      useBatchComments().drafts = new Array(1).fill({});
      useBatchComments().drawerOpened = true;
    });

    it('shows the server message if the body has one', async () => {
      createComponent();

      await waitForPromises();

      useBatchComments().publishReviewInBatches.mockRejectedValue({
        response: { data: { message: 'Unable to save Note: Note is too long' } },
      });

      submitDrawerForm();

      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Unable to save Note: Note is too long' }),
      );
    });

    it.each([
      ['a body with no message', { response: { data: { status: 500, error: 'Server Error' } } }],
      ['an HTML body', { response: { data: '<!DOCTYPE html><title>500</title>' } }],
      ['no response', new Error('Network Error')],
    ])('shows a generic alert given %s', async (_, rejection) => {
      createComponent();

      await waitForPromises();

      useBatchComments().publishReviewInBatches.mockRejectedValue(rejection);

      submitDrawerForm();

      await waitForPromises();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ message: 'Something went wrong. Please try again.' }),
      );
    });
  });

  it('disables table of contents support in the markdown editor', async () => {
    useBatchComments().drawerOpened = true;

    createComponent();

    await findPlaceholderField().vm.$emit('focus');

    expect(findMarkdownField().props('supportsTableOfContents')).toBe(false);
  });
});
