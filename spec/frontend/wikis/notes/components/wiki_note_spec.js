import { GlAvatarLink, GlAvatar } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import WikiNote from '~/wikis/wiki_notes/components/wiki_note.vue';
import NoteHeader from '~/wikis/wiki_notes/components/note_header.vue';
import NoteActions from '~/wikis/wiki_notes/components/note_actions.vue';
import NoteBody from '~/wikis/wiki_notes/components/note_body.vue';
import deleteNoteMutation from '~/wikis/wiki_notes/graphql/delete_wiki_page_note.mutation.graphql';
import wikiNoteToggleAwardEmojiMutation from '~/wikis/wiki_notes/graphql/wiki_note_toggle_award_emoji.mutation.graphql';
import wikiPageQuery from '~/wikis/graphql/wiki_page.query.graphql';
import TimelineEntryItem from '~/vue_shared/components/notes/timeline_entry_item.vue';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import AwardsList from '~/vue_shared/components/awards_list.vue';
import * as autosave from '~/lib/utils/autosave';
import * as confirmViaGLModal from '~/lib/utils/confirm_via_gl_modal/confirm_action';
import * as alert from '~/alert';
import * as urlUtility from '~/lib/utils/url_utility';
import {
  noteableType,
  currentUserData,
  note,
  noteableId,
  queryVariables,
  awardEmoji,
} from '../mock_data';

Vue.use(VueApollo);

// `handleAwardEmoji` updates the wikiPage query in the cache, so the cache has to hold a
// wikiPage whose discussion contains the note under test.
const wikiPageQueryData = (noteNode) => ({
  wikiPage: {
    __typename: 'WikiPage',
    id: 'gid://gitlab/WikiPage/1',
    title: 'home',
    subscribed: false,
    awardEmoji: { __typename: 'AwardEmojiConnection', nodes: [] },
    userPermissions: {
      __typename: 'WikiPagePermissions',
      markNoteAsInternal: true,
      awardEmoji: true,
    },
    discussions: {
      __typename: 'DiscussionConnection',
      nodes: [
        {
          __typename: 'Discussion',
          id: noteNode.discussion.id,
          replyId: noteNode.discussion.id,
          resolvable: true,
          resolved: false,
          resolvedAt: null,
          resolvedBy: null,
          userPermissions: { __typename: 'DiscussionPermissions', resolveNote: true },
          notes: {
            __typename: 'NoteConnection',
            nodes: [
              {
                ...noteNode,
                author: {
                  ...noteNode.author,
                  emails: { __typename: 'EmailConnection', nodes: [] },
                },
                lastEditedBy: null,
              },
            ],
          },
        },
      ],
    },
  },
});

describe('WikiNote', () => {
  let wrapper;
  let deleteNoteHandler;
  let toggleAwardEmojiHandler;

  const noteWithEmojiAward = {
    ...note,
    awardEmoji: {
      nodes: [awardEmoji],
    },
  };

  beforeEach(() => {
    deleteNoteHandler = jest.fn().mockResolvedValue({
      data: {
        destroyNote: {
          __typename: 'DestroyNotePayload',
          errors: [],
          note: { __typename: 'Note', id: note.id },
        },
      },
    });
    toggleAwardEmojiHandler = jest.fn().mockResolvedValue({
      data: {
        awardEmojiToggle: {
          __typename: 'AwardEmojiTogglePayload',
          errors: [],
          toggledOn: true,
        },
      },
    });
  });

  const createWrapper = (props) => {
    const apolloProvider = createMockApollo([
      [deleteNoteMutation, deleteNoteHandler],
      [wikiNoteToggleAwardEmojiMutation, toggleAwardEmojiHandler],
    ]);

    apolloProvider.defaultClient.cache.writeQuery({
      query: wikiPageQuery,
      variables: queryVariables,
      data: wikiPageQueryData(props?.note ?? note),
    });

    return shallowMountExtended(WikiNote, {
      propsData: {
        noteableId,
        resolvable: true,
        isResolved: true,
        discussionId: '1',
        resolvedBy: { name: 'user1', id: '1' },
        ...props,
      },
      apolloProvider,
      provide: {
        noteableType,
        currentUserData,
        queryVariables,
      },
      stubs: {
        GlAvatarLink: {
          template: '<div><slot></slot></div>',
          props: ['href', 'data-user-id', 'data-username'],
        },
        GlAvatar: {
          template: '<img/>',
          props: ['src', 'entity-name', 'alt'],
        },
      },
    });
  };

  beforeEach(() => {
    jest.spyOn(urlUtility, 'getLocationHash').mockReturnValue('');
    wrapper = createWrapper({ note });
  });

  afterEach(() => {
    jest.restoreAllMocks();
  });

  describe('renders correctly by default', () => {
    it('should render time line entry item correctly', () => {
      const timelineEntryItem = wrapper.findComponent(TimelineEntryItem);

      expect(timelineEntryItem.element.classList).not.toContain(
        'gl-opacity-5',
        'gl-ponter-events-none',
        'is-editable',
        'internal-note',
      );
    });

    it('should render author avatar correctly', () => {
      const avatarLink = wrapper.findComponent(GlAvatarLink);

      expect(avatarLink.props()).toMatchObject({
        href: note.author.webPath,
        dataUserId: '1',
        dataUsername: 'root',
      });

      const avatar = avatarLink.findComponent(GlAvatar);

      expect(avatar.props()).toMatchObject({
        alt: note.author.name,
        entityName: note.author.username,
        src: note.author.avatarUrl,
      });
    });

    it('renders note header correctly', () => {
      const noteHeader = wrapper.findComponent(NoteHeader);

      expect(noteHeader.props()).toMatchObject({
        author: note.author,
        createdAt: note.createdAt,
      });
    });

    it('renders note actions correctly', () => {
      const noteActions = wrapper.findComponent(NoteActions);

      expect(noteActions.props()).toMatchObject({
        authorId: '1',
        noteUrl: note.url,
        showReply: true,
        showEdit: false,
        canReportAsAbuse: true,
        accessLevel: 'Maintainer',
        canResolve: true,
        isResolved: false,
        discussionId: '1',
      });
    });

    describe('when the user cannot resolve', () => {
      beforeEach(() => {
        const noteWithoutPermission = {
          ...note,
          userPermissions: {
            ...note.userPermissions,
            resolveNote: false,
          },
        };
        wrapper = createWrapper({ note: noteWithoutPermission });
      });

      it('renders note actions without resolve button', () => {
        const noteActions = wrapper.findComponent(NoteActions);

        expect(noteActions.props('canResolve')).not.toBe(true);
      });
    });

    it('renders note body correctly', () => {
      const noteBody = wrapper.findComponent(NoteBody);

      expect(noteBody.props()).toMatchObject({
        note,
        noteableId,
        isEditing: false,
      });
    });

    it('should not render awards list', () => {
      expect(wrapper.findComponent(AwardsList).exists()).toBe(false);
    });
  });

  describe('when note has emoji awards', () => {
    beforeEach(() => {
      noteWithEmojiAward.userPermissions.awardEmoji = true;

      wrapper = createWrapper({
        note: noteWithEmojiAward,
      });
    });

    it('should render awards list with the correct emojis', () => {
      const awardsList = wrapper.findComponent(AwardsList);
      expect(awardsList.props().awards).toMatchObject([awardEmoji]);
    });

    describe('when user cannot award emoji', () => {
      beforeEach(() => {
        noteWithEmojiAward.userPermissions.awardEmoji = false;
        wrapper = createWrapper({ note: noteWithEmojiAward });
      });

      it('should pass canAwardEmoji prop as false', () => {
        const noteActions = wrapper.findComponent(NoteActions);
        expect(noteActions.props('canAwardEmoji')).toBe(false);
      });
    });

    it('should pass canAwardEmoji prop to NoteActions as true if the user can award emoji', () => {
      const noteActions = wrapper.findComponent(NoteActions);
      expect(noteActions.props('canAwardEmoji')).toBe(true);
    });
  });

  describe('when user is signed in', () => {
    beforeEach(() => {
      wrapper = createWrapper({ note });
    });

    describe('when reply event is fired from note actions', () => {
      beforeEach(() => {
        const noteActions = wrapper.findComponent(NoteActions);
        noteActions.vm.$emit('reply');
      });

      it('should emit reply', () => {
        expect(Boolean(wrapper.emitted('reply'))).toBe(true);
      });
    });

    describe('when user can reply', () => {
      beforeEach(() => {
        wrapper = createWrapper({ note });
      });

      it('should pass prop "showReply" as true to note actions', () => {
        const noteActions = wrapper.findComponent(NoteActions);
        expect(noteActions.props().showReply).toBe(true);
      });
    });

    describe('when user cannot reply', () => {
      beforeEach(() => {
        wrapper = createWrapper({
          note: {
            ...note,
            userPermissions: {
              ...note.userPermissions,
              createNote: false,
            },
          },
        });
      });

      it('should pass prop "showReply" as false to note actions', () => {
        const noteActions = wrapper.findComponent(NoteActions);
        expect(noteActions.props().showReply).toBe(false);
      });
    });

    describe('user cannot edit', () => {
      it('should pass false to showEdit prop of note actions', () => {
        const noteActions = wrapper.findComponent(NoteActions);
        expect(noteActions.props().showEdit).toBe(false);
      });

      it('should pass false to canEdit prop of note body', () => {
        const noteBody = wrapper.findComponent(NoteBody);
        expect(noteBody.props().canEdit).toBe(false);
      });
    });

    describe('user can edit', () => {
      const verifyEditingOrDeletingStyles = (applied = true) => {
        const timelineEntryItem = wrapper.findComponent(TimelineEntryItem);
        expect(timelineEntryItem.element.classList.contains('gl-opacity-5')).toBe(applied);
        expect(timelineEntryItem.element.classList.contains('gl-pointer-events-none')).toBe(
          applied,
        );
      };

      const verifyShowSpinner = () => {
        const noteHeader = wrapper.findComponent(NoteHeader);
        expect(noteHeader.props().showSpinner).toBe(true);
      };

      beforeEach(() => {
        wrapper = createWrapper({
          note: {
            ...note,
            userPermissions: {
              ...note.userPermissions,
              adminNote: true,
            },
          },
        });
      });

      it('should pass true to showEdit prop of note actions', () => {
        const noteActions = wrapper.findComponent(NoteActions);
        expect(noteActions.props().showEdit).toBe(true);
      });

      it('should pass true to canEdit prop of note body', () => {
        const noteBody = wrapper.findComponent(NoteBody);
        expect(noteBody.props().canEdit).toBe(true);
      });

      describe('when editing', () => {
        beforeEach(() => {
          wrapper.vm.toggleEditing(true);
        });

        afterEach(() => {
          jest.restoreAllMocks();
        });

        it('should pass isEditing prop as true to the note body', () => {
          const noteBody = wrapper.findComponent(NoteBody);
          expect(noteBody.props().isEditing).toBe(true);
        });

        describe('when isEditing is set to false', () => {
          let clearDraftSpy;

          beforeEach(() => {
            clearDraftSpy = jest.spyOn(autosave, 'clearDraft');
            wrapper.vm.toggleEditing(false);
          });

          it('should clear draft', () => {
            expect(clearDraftSpy).toHaveBeenCalled();
          });
        });

        describe('when cancel-edit event is fired from note body component', () => {
          beforeEach(async () => {
            wrapper.findComponent(NoteBody).vm.$emit('cancel-edit');
            await nextTick();
          });

          it('should pass down isEditing as false', () => {
            expect(wrapper.findComponent(NoteBody).props('isEditing')).toBe(false);
          });
        });

        describe('when creating-note-success event is fired from note body component', () => {
          beforeEach(async () => {
            wrapper.findComponent(NoteBody).vm.$emit('creating-note-success');
            await nextTick();
          });

          it('should pass down isEditing as false', () => {
            expect(wrapper.findComponent(NoteBody).props('isEditing')).toBe(false);
          });
        });
      });

      describe('when not editing', () => {
        it('should pass down isEditing as false', () => {
          expect(wrapper.findComponent(NoteBody).props('isEditing')).toBe(false);
        });

        describe('when edit event is fired from note actions', () => {
          beforeEach(async () => {
            wrapper.findComponent(NoteActions).vm.$emit('edit');
            await nextTick();
          });

          it('should pass down isEditing true', () => {
            expect(wrapper.findComponent(NoteBody).props('isEditing')).toBe(true);
          });
        });
      });

      describe('when updating', () => {
        beforeEach(() => {
          wrapper.vm.toggleUpdating(true);
        });

        it('should add opacity and disable pointer events on timeline entry item', () => {
          verifyEditingOrDeletingStyles(true);
        });

        it('should show spinner on note header', () => {
          verifyEditingOrDeletingStyles(true);
        });

        describe('when creating-note-done event is fired from note body component', () => {
          beforeEach(async () => {
            wrapper.findComponent(NoteBody).vm.$emit('creating-note-done');
            await nextTick();
          });

          it('should pass isEditing down as false and remove spinner', () => {
            expect(wrapper.findComponent(NoteBody).props('isEditing')).toBe(false);
            expect(wrapper.findComponent(NoteHeader).props('showSpinner')).toBe(false);
          });
        });
      });

      describe('when not updating', () => {
        describe('when creating-note-start event is fired from note body component', () => {
          beforeEach(async () => {
            wrapper.findComponent(NoteBody).vm.$emit('creating-note-start');
            await nextTick();
          });

          it('should add editing styles', () => {
            verifyEditingOrDeletingStyles();
          });

          it('should show spinner on note header', () => {
            verifyShowSpinner();
          });
        });

        it('shoould not show spinner on note header', () => {
          const noteHeader = wrapper.findComponent(NoteHeader);
          expect(noteHeader.props().showSpinner).toBe(false);
        });

        it('should remove opacity and disable pointer events on timeline entry item', () => {
          verifyEditingOrDeletingStyles(false);
        });
      });

      describe('when deleting', () => {
        it('should add opacity and disable pointer events on timeline entry item', async () => {
          wrapper.vm.toggleDeleting(true);
          await nextTick();

          verifyEditingOrDeletingStyles();
        });

        describe('deleteNote', () => {
          afterEach(() => {
            jest.restoreAllMocks();
          });

          it('should confirm with user before deleting', () => {
            const confirmSpy = jest.spyOn(confirmViaGLModal, 'confirmAction');
            wrapper.vm.deleteNote();

            expect(confirmSpy).toHaveBeenCalledWith(
              'Are you sure you want to delete this comment?',
              {
                primaryBtnVariant: 'danger',
                primaryBtnText: 'Delete comment',
              },
            );
          });

          it('should not attempt to delete note if user does not confirm delete note action', () => {
            jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => false);

            wrapper.vm.deleteNote();
            expect(deleteNoteHandler).not.toHaveBeenCalled();
          });

          it('should attempt to delete note if user confirms delete note action', async () => {
            jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => true);

            await wrapper.vm.deleteNote();
            expect(deleteNoteHandler).toHaveBeenCalledWith({
              input: {
                id: note.id,
              },
            });
          });

          it('should handle error appropriately if deleting the note fails', async () => {
            jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => true);

            const createAlertSpy = jest.spyOn(alert, 'createAlert');

            deleteNoteHandler.mockRejectedValue(new Error('failed to delete'));

            await wrapper.vm.deleteNote();

            expect(wrapper.findComponent(TimelineEntryItem).exists()).toBe(true);
            expect(createAlertSpy).toHaveBeenCalledWith({
              message: 'Something went wrong while deleting your note. Please try again.',
            });

            await nextTick();
            verifyEditingOrDeletingStyles(false);
          });

          describe('when delete note is successful', () => {
            beforeEach(async () => {
              jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => true);
              await wrapper.vm.deleteNote();
            });

            it('should emit "note-deleted"', () => {
              expect(Boolean(wrapper.emitted('note-deleted'))).toBe(true);
            });
          });
        });
      });

      describe('when not deleting', () => {
        it('should not apply deleting styles', () => {
          verifyEditingOrDeletingStyles(false);
        });
      });
    });

    describe('user can award emoji', () => {
      beforeEach(() => {
        noteWithEmojiAward.userPermissions.awardEmoji = true;
      });

      describe('isEmojiPresentForCurrentUser', () => {
        afterEach(() => {
          jest.restoreAllMocks();
        });

        describe.each`
          userId  | emojiName     | returnValue | description
          ${'70'} | ${'star'}     | ${true}     | ${'correct user id, correct name'}
          ${'1'}  | ${'star'}     | ${false}    | ${'incorrect user id, correct name'}
          ${'70'} | ${'bar'}      | ${false}    | ${'correct user id, incorrect name'}
          ${'2'}  | ${'thumbsup'} | ${false}    | ${'incorrect user id, incorrect name'}
        `('with $description', ({ userId, emojiName, returnValue }) => {
          let spy;

          beforeEach(() => {
            const localNote = {
              ...noteWithEmojiAward,
              awardEmoji: {
                ...noteWithEmojiAward.awardEmoji,
                nodes: [
                  {
                    ...noteWithEmojiAward.awardEmoji.nodes[0],
                    user: { ...noteWithEmojiAward.awardEmoji.nodes[0].user, id: userId },
                  },
                ],
              },
            };

            wrapper = createWrapper({
              note: localNote,
            });

            spy = jest.spyOn(wrapper.vm, 'isEmojiPresentForCurrentUser');
            const awardsList = wrapper.findComponent(AwardsList);
            awardsList.vm.$emit('award', emojiName);
          });

          it('should return true only if userId and emoji name both match the emojiAward', () => {
            expect(spy).toHaveReturnedWith(returnValue);
          });
        });
      });

      describe('handleAwardEmoji', () => {
        beforeEach(() => {
          noteWithEmojiAward.userPermissions.awardEmoji = true;

          wrapper = createWrapper({
            note: noteWithEmojiAward,
          });
        });

        afterEach(() => {
          jest.restoreAllMocks();
        });

        describe('when handleAwardEmoji is called with an emoji name', () => {
          beforeEach(async () => {
            jest.spyOn(wrapper.vm, 'isEmojiPresentForCurrentUser').mockReturnValue(false);
            const awardsList = wrapper.findComponent(AwardsList);
            awardsList.vm.$emit('award', 'star');
            await waitForPromises();
          });

          it('should call the toggle award emoji mutation with the correct data', () => {
            expect(toggleAwardEmojiHandler).toHaveBeenCalledWith({
              name: 'star',
              awardableId: note.id,
            });
          });
        });

        it('should call the sentry capture exception function with the correct data if mutation fails', async () => {
          jest.spyOn(Sentry, 'captureException');
          toggleAwardEmojiHandler.mockRejectedValue(new Error('error'));

          const awardsList = wrapper.findComponent(AwardsList);
          awardsList.vm.$emit('award', 'star');

          await waitForPromises();
          expect(Sentry.captureException).toHaveBeenCalledWith(
            expect.objectContaining({ message: 'error' }),
          );
        });
      });
    });
  });

  describe('comment highlighting when navigating from todo list', () => {
    const findNoteParent = () => wrapper.findByTestId('wiki-note-parent');

    beforeEach(() => {
      wrapper = createWrapper({ note });
    });

    afterEach(() => {
      window.location.hash = '';
    });

    describe('when note is targeted', () => {
      beforeEach(() => {
        jest.spyOn(urlUtility, 'getLocationHash').mockReturnValue('note_1524');
        wrapper = createWrapper({ note });
      });

      it('applies gl-bg-feedback-info class', () => {
        const noteParent = findNoteParent();
        expect(noteParent.classes()).toContain('gl-bg-feedback-info');
      });
    });

    describe('when note is not targeted', () => {
      beforeEach(() => {
        jest.spyOn(urlUtility, 'getLocationHash').mockReturnValue('note_9999');
        wrapper = createWrapper({ note });
      });

      it('does not apply gl-bg-feedback-info class', () => {
        const noteParent = findNoteParent();
        expect(noteParent.classes()).not.toContain('gl-bg-feedback-info');
      });
    });

    it('updates highlighting if the hash changes', async () => {
      jest
        .spyOn(urlUtility, 'getLocationHash')
        .mockImplementation(() => window.location.hash?.replace(/^#/, '') || '');
      window.location.hash = '';

      let noteParent = findNoteParent();
      expect(noteParent.classes()).not.toContain('gl-bg-feedback-info');

      window.location.hash = 'note_1524';
      window.dispatchEvent(new Event('hashchange'));

      await nextTick();

      noteParent = findNoteParent();
      expect(noteParent.classes()).toContain('gl-bg-feedback-info');
    });
  });
});
