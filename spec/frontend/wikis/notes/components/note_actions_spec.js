import { GlDisclosureDropdownGroup } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createAlert } from '~/alert';
import EmojiPicker from '~/emoji/components/picker.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import NoteActions from '~/wikis/wiki_notes/components/note_actions.vue';
import AbuseCategorySelector from '~/abuse_reports/components/abuse_category_selector.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import discussionToggleResolveMutation from '~/wikis/wiki_notes/graphql/discussion_toggle_resolve.mutation.graphql';

Vue.use(VueApollo);

jest.mock('~/alert');

describe('WikiNoteActions', () => {
  let wrapper;
  let mockApollo;

  const findAuthorBadge = () => wrapper.findByTestId('wiki-note-user-author-badge');
  const findAuthorBadgeText = () => findAuthorBadge().text().trim();
  const findUserAccessRoleBadge = () => wrapper.findByTestId('wiki-note-user-access-role-badge');
  const findUserAccessRoleBadgeText = () => findUserAccessRoleBadge().text().trim();
  const findDisclosureDropdownGroup = () => wrapper.findComponent(GlDisclosureDropdownGroup);
  const findReportAbuseButton = () =>
    wrapper.findComponentByTestId('wiki-note-report-abuse-button');
  const findEditButton = () => wrapper.findComponentByTestId('wiki-note-edit-button');
  const findReplyButton = () => wrapper.findComponentByTestId('wiki-note-reply-button');
  const findCopyNoteButton = () => wrapper.findByTestId('wiki-note-copy-note');
  const findDeleteButton = () => wrapper.findComponentByTestId('wiki-note-delete-button');
  const findEmojiPicker = () => wrapper.findComponent(EmojiPicker);
  const findResolveButton = () => wrapper.findComponentByTestId('wiki-note-resolve-button');

  const createWrapper = (propsData, injectData) => {
    mockApollo = createMockApollo();
    mockApollo.defaultClient.mutate = jest
      .fn()
      .mockResolvedValue({ data: { discussionToggleResolve: { errors: [] } } });
    return shallowMountExtended(NoteActions, {
      apolloProvider: mockApollo,
      provide: {
        containerName: 'test-project',
        pageAuthorEmail: 'author@example.com',
        containerType: 'project',
        ...injectData,
      },
      propsData: {
        authorId: '1',
        accessLevel: 'Maintainer',
        ...propsData,
      },
    });
  };

  describe('renders correctly', () => {
    beforeEach(() => {
      wrapper = createWrapper();
    });

    describe('author badges', () => {
      describe('when the container is a project', () => {
        it('should render access level badge', () => {
          expect(findUserAccessRoleBadgeText()).toBe('Maintainer');
          expect(findUserAccessRoleBadge().attributes('title')).toBe(
            'This user has the maintainer role in the test-project project.',
          );
        });

        describe('when author has no access on project', () => {
          beforeEach(() => {
            wrapper = createWrapper({ accessLevel: null });
          });

          it('should not render access level badge', () => {
            expect(findUserAccessRoleBadge().exists()).toBe(false);
          });
        });
      });

      describe('when the container is a group', () => {
        beforeEach(() => {
          wrapper = createWrapper(
            {
              accessLevel: 'Owner',
            },
            {
              containerName: 'test-group',
              containerType: 'group',
            },
          );
        });

        it('should render the access level badge', () => {
          expect(findUserAccessRoleBadgeText()).toBe('Owner');
          expect(findUserAccessRoleBadge().attributes('title')).toBe(
            'This user has the owner role in the test-group group.',
          );
        });
      });

      describe('when the comment author is also the page author', () => {
        beforeEach(() => {
          wrapper = createWrapper({
            authorEmails: ['author@example.com', 'foo@example.com'],
          });
        });

        it('should render author badge', () => {
          expect(findAuthorBadgeText()).toBe('Author');
          expect(findAuthorBadge().attributes('title')).toBe(
            'This user is the author of this page.',
          );
        });
      });

      describe('when the comment author is not also the page author', () => {
        beforeEach(() => {
          wrapper = createWrapper({
            authorEmails: ['different@example.com'],
          });
        });

        it('should not render author badge', () => {
          expect(findAuthorBadge().exists()).toBe(false);
        });
      });
    });

    describe('note actions', () => {
      it('should not render any actions by default', () => {
        expect(findEditButton().exists()).toBe(false);
        expect(findReportAbuseButton().exists()).toBe(false);
        expect(findDisclosureDropdownGroup().exists()).toBe(false);
        expect(findEmojiPicker().exists()).toBe(false);
      });

      describe('when showEdit is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ showEdit: true });
        });

        it('should render edit button', () => {
          expect(findEditButton().exists()).toBe(true);
        });
      });

      describe('when showReply is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ showReply: true });
        });

        it('should render reply button', () => {
          expect(findReplyButton().exists()).toBe(true);
        });
      });

      describe('when canAwardEmoji is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canAwardEmoji: true });
        });

        it('should render emoji picker', () => {
          expect(findEmojiPicker().exists()).toBe(true);
        });
      });

      describe('when canResolve is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canResolve: true });
        });

        it('should render a gray resolve button', () => {
          expect(findResolveButton().exists()).toBe(true);
          expect(findResolveButton().classes('!gl-text-success')).toBe(false);
        });
      });

      describe('when canResolve is false', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canResolve: false });
        });

        it('should not render resolve button', () => {
          expect(findResolveButton().exists()).toBe(false);
        });
      });

      describe('when isResolved is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canResolve: true, isResolved: true });
        });

        it('should render a green resolve button', () => {
          expect(findResolveButton().exists()).toBe(true);
          expect(findResolveButton().classes('!gl-text-success')).toBe(true);
        });
      });

      it('should show the correct tooltip for the resolve button', () => {
        wrapper = createWrapper({
          canResolve: true,
          isResolved: true,
          resolvedBy: { name: 'user1' },
        });
        expect(findResolveButton().attributes('title')).toBe('Resolved by user1');
      });

      it('resolves the discussion on a click of the resolve button', async () => {
        wrapper = createWrapper({ canResolve: true, discussionId: 'foo123' });

        expect(findResolveButton().exists()).toBe(true);

        findResolveButton().vm.$emit('click');
        await waitForPromises();

        expect(mockApollo.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: discussionToggleResolveMutation,
          variables: {
            id: 'foo123',
            resolve: true,
          },
        });
        expect(createAlert).not.toHaveBeenCalled();
      });

      it('unresolves a resolved discussion on a click of the resolve button', async () => {
        wrapper = createWrapper({ canResolve: true, isResolved: true, discussionId: 'foo123' });

        expect(findResolveButton().exists()).toBe(true);

        findResolveButton().vm.$emit('click');
        await waitForPromises();

        expect(mockApollo.defaultClient.mutate).toHaveBeenCalledWith({
          mutation: discussionToggleResolveMutation,
          variables: {
            id: 'foo123',
            resolve: false,
          },
        });
        expect(createAlert).not.toHaveBeenCalled();
      });

      describe.each([
        {
          action: 'resolve',
          isResolved: false,
          message: 'Something went wrong while resolving this discussion. Please try again.',
        },
        {
          action: 'reopen',
          isResolved: true,
          message: 'Something went wrong while reopening this discussion. Please try again.',
        },
      ])('when the mutation to $action is rejected', ({ isResolved, message }) => {
        beforeEach(async () => {
          wrapper = createWrapper({ canResolve: true, isResolved, discussionId: 'foo123' });
          mockApollo.defaultClient.mutate.mockRejectedValue(new Error('Network error'));

          findResolveButton().vm.$emit('click');
          await waitForPromises();
        });

        it('shows an alert and resets loading', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message,
            error: expect.any(Error),
            captureError: true,
          });
          expect(findResolveButton().props('loading')).toBe(false);
        });
      });

      describe('when the mutation payload contains errors', () => {
        beforeEach(async () => {
          wrapper = createWrapper({ canResolve: true, isResolved: true, discussionId: 'foo123' });
          mockApollo.defaultClient.mutate.mockResolvedValue({
            data: { discussionToggleResolve: { errors: ['Could not reopen discussion'] } },
          });
          findResolveButton().vm.$emit('click');
          await waitForPromises();
        });

        it('shows an alert and resets loading', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: 'Something went wrong while reopening this discussion. Please try again.',
            error: expect.any(Error),
            captureError: true,
          });
          expect(findResolveButton().props('loading')).toBe(false);
        });
      });
    });

    describe('actions dropdown group', () => {
      describe('when canReportAsAbuse is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true });
        });

        it('should render the dropdown group', () => {
          expect(findDisclosureDropdownGroup().exists()).toBe(true);
        });
      });

      describe('when showEdit is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ showEdit: true });
        });

        it('should render the dropdown group', () => {
          expect(findDisclosureDropdownGroup().exists()).toBe(true);
        });
      });

      describe('when both canReportAsAbuse and showEdit are true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true, showEdit: true });
        });

        it('should render the dropdown group', () => {
          expect(findDisclosureDropdownGroup().exists()).toBe(true);
        });
      });

      describe('when neither canReportAsAbuse nor showEdit is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: false, showEdit: false });
        });

        it('should not render the dropdown group', () => {
          expect(findDisclosureDropdownGroup().exists()).toBe(false);
        });
      });
    });

    describe('actions dropdown', () => {
      describe('when noteUrl is empty', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true });
        });

        it('should not render copy link button', () => {
          expect(findCopyNoteButton().exists()).toBe(false);
        });
      });

      describe('when noteUrl is provided', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true, noteUrl: 'example.com' });
        });

        it('should render copy link button', () => {
          expect(findCopyNoteButton().exists()).toBe(true);
        });
      });

      describe('when showEdit is false', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true, showEdit: false });
        });

        it('should not render delete button', () => {
          expect(findDeleteButton().exists()).toBe(false);
        });
      });

      describe('when showEdit is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true, showEdit: true });
        });

        it('should render delete button', () => {
          expect(findDeleteButton().exists()).toBe(true);
        });
      });

      describe('when canReportAsAbuse is false', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: false, showEdit: true });
        });

        it('should not render report as abuse button', () => {
          expect(findReportAbuseButton().exists()).toBe(false);
        });
      });

      describe('when canReportAsAbuse is true', () => {
        beforeEach(() => {
          wrapper = createWrapper({ canReportAsAbuse: true });
        });

        it('should render report as abuse button', () => {
          expect(findReportAbuseButton().exists()).toBe(true);
        });
      });
    });
  });

  describe('actions function correctly', () => {
    beforeEach(() => {
      wrapper = createWrapper({
        showReply: true,
        showEdit: true,
        canAwardEmoji: true,
        canReportAsAbuse: true,
      });
    });

    describe('note actions', () => {
      describe('when reply is clicked', () => {
        beforeEach(() => {
          findReplyButton().vm.$emit('click');
        });

        it('emits reply event', () => {
          expect(Boolean(wrapper.emitted('reply'))).toBe(true);
        });
      });

      describe('when edit is clicked', () => {
        beforeEach(() => {
          findEditButton().vm.$emit('click');
        });

        it('emits edit event', () => {
          expect(Boolean(wrapper.emitted('edit'))).toBe(true);
        });
      });

      describe('when emoji picker emits click event', () => {
        beforeEach(() => {
          const emojiPicker = wrapper.findComponent(EmojiPicker);
          emojiPicker.vm.$emit('click', 'test-emoji');
        });

        it('emits award-emoji event with the correct emoji name', () => {
          expect(wrapper.emitted('award-emoji')).toEqual([['test-emoji']]);
        });
      });
    });

    describe('actions dropdown', () => {
      const findAbuseCategorySelector = () => wrapper.findComponent(AbuseCategorySelector);

      describe('when the delete button is clicked', () => {
        beforeEach(() => {
          findDeleteButton().vm.$emit('action');
        });

        it('emits delete event', () => {
          expect(Boolean(wrapper.emitted('delete'))).toBe(true);
        });
      });

      describe('when the report as abuse button is clicked', () => {
        beforeEach(async () => {
          await findReportAbuseButton().vm.$emit('action');
        });

        it('shows report as abuse drawer', () => {
          expect(findAbuseCategorySelector().props('showDrawer')).toEqual(true);
        });
      });

      describe('when the abuse category selector emits the close-drawer event', () => {
        beforeEach(async () => {
          await findReportAbuseButton().vm.$emit('action');
          findAbuseCategorySelector().vm.$emit('close-drawer');
          await nextTick();
        });

        it('closes report as abuse drawer', () => {
          expect(findAbuseCategorySelector().exists()).toEqual(false);
        });
      });
    });
  });
});
