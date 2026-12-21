import { GlAlert, GlButton } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import { clearDraft } from '~/lib/utils/autosave';
import WikiCommentForm from '~/wikis/wiki_notes/components/wiki_comment_form.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WikiDiscussionsSignedOut from '~/wikis/wiki_notes/components/wiki_discussions_signed_out.vue';
import createWikiPageNoteMutation from '~/wikis/wiki_notes/graphql/create_wiki_page_note.mutation.graphql';
import updateWikiPageNoteMutation from '~/wikis/wiki_notes/graphql/update_wiki_page_note.mutation.graphql';
import * as secretsDetection from '~/lib/utils/secret_detection';
import * as confirmViaGLModal from '~/lib/utils/confirm_via_gl_modal/confirm_action';
import { wikiCommentFormProvideData, noteableId, note } from '../mock_data';

jest.mock('~/lib/utils/autosave');

Vue.use(VueApollo);

// The WikiPageNote fragment selects a few fields the shared `note` mock does not carry.
const wikiPageNote = {
  ...note,
  author: {
    ...note.author,
    emails: { __typename: 'EmailConnection', nodes: [] },
  },
  lastEditedBy: null,
  awardEmoji: { __typename: 'AwardEmojiConnection', nodes: [] },
};

const createNoteResponse = {
  data: {
    createNote: {
      __typename: 'CreateNotePayload',
      errors: [],
      note: {
        __typename: 'Note',
        id: 'gid://gitlab/DiscussionNote/1524',
        discussion: {
          __typename: 'Discussion',
          id: '2',
          resolvable: true,
          userPermissions: { __typename: 'DiscussionPermissions', resolveNote: true },
          notes: { __typename: 'NoteConnection', nodes: [wikiPageNote] },
        },
      },
    },
    discussionToggleResolve: {
      __typename: 'DiscussionToggleResolvePayload',
      errors: [],
      discussion: { __typename: 'Discussion', id: '2', resolved: true },
    },
  },
};

const updateNoteResponse = {
  data: {
    updateNote: {
      __typename: 'UpdateNotePayload',
      errors: [],
      note: { ...wikiPageNote, id: '1' },
    },
  },
};

describe('WikiCommentForm', () => {
  let wrapper;
  let createNoteHandler;
  let updateNoteHandler;

  beforeEach(() => {
    createNoteHandler = jest.fn().mockResolvedValue(createNoteResponse);
    updateNoteHandler = jest.fn().mockResolvedValue(updateNoteResponse);
  });

  const createComponent = ({ props, provideData } = {}) => {
    const apolloProvider = createMockApollo([
      [createWikiPageNoteMutation, createNoteHandler],
      [updateWikiPageNoteMutation, updateNoteHandler],
    ]);

    wrapper = shallowMountExtended(WikiCommentForm, {
      propsData: { noteableId, noteId: '12', discussionId: '1', ...props },
      provide: { ...wikiCommentFormProvideData, ...provideData },
      apolloProvider,
      stubs: {
        GlButton,
        MarkdownEditor: {
          template: '<div></div>',
          props: {
            value: '',
            autofocus: false,
          },
          methods: {
            focus: jest.fn(),
          },
        },
      },
    });
  };

  const findWikiDiscussionsSignedOut = () => wrapper.findComponent(WikiDiscussionsSignedOut);
  const findWikiNoteCommentForm = () => wrapper.findByTestId('wiki-note-comment-form');
  const findResolveCheckbox = () => wrapper.findComponentByTestId('wiki-note-resolve-checkbox');
  const findUnresolveCheckbox = () => wrapper.findByTestId('wiki-note-unresolve-checkbox');

  describe('user is not logged in', () => {
    beforeEach(() => {
      createComponent({
        provideData: {
          currentUserData: null,
        },
      });
    });

    it('should only render wiki discussion signed out component', () => {
      expect(findWikiDiscussionsSignedOut().exists()).toBe(true);
      expect(findWikiNoteCommentForm().exists()).toBe(false);
    });
  });

  describe('user is logged in', () => {
    describe('user cannot create note', () => {
      beforeEach(() => {
        createComponent({
          provideData: {
            isContainerArchived: true,
          },
        });
      });

      it('does not render contents', () => {
        expect(findWikiDiscussionsSignedOut().exists()).toBe(false);
        expect(findWikiNoteCommentForm().exists()).toBe(false);
      });
    });

    describe('user can create note', () => {
      beforeEach(() => {
        createComponent();
      });

      it('should only render the wiki comment form', () => {
        expect(findWikiDiscussionsSignedOut().exists()).toBe(false);
        expect(findWikiNoteCommentForm().exists()).toBe(true);
      });

      it('should not autofocus on the markdown editor if isReply and isEdit are false', () => {
        expect(wrapper.vm.$refs.markdownEditor.autofocus).toBe(false);
      });

      describe('when isReply is true', () => {
        beforeEach(() => {
          createComponent({ props: { isReply: true } });
        });

        it('should autofocus on the markdown editor', () => {
          expect(wrapper.vm.$refs.markdownEditor.autofocus).toBe(true);
        });
      });

      describe('when isEdit is true', () => {
        beforeEach(() => {
          createComponent({ props: { isEdit: true } });
        });

        it('should autofocus on the markdown editor', () => {
          expect(wrapper.vm.$refs.markdownEditor.autofocus).toBe(true);
        });
      });

      describe('when isReply is true and canResolve is true', () => {
        beforeEach(() => {
          createComponent({ props: { isReply: true, canResolve: true } });
        });

        it('should display resolve checkbox', () => {
          expect(findResolveCheckbox().exists()).toBe(true);
          expect(findUnresolveCheckbox().exists()).toBe(false);
        });
      });

      describe('when isReply is true and canResolve is false', () => {
        beforeEach(() => {
          createComponent({ props: { isReply: true, canResolve: false } });
        });

        it('should not display resolve checkbox', () => {
          expect(findResolveCheckbox().exists()).toBe(false);
          expect(findUnresolveCheckbox().exists()).toBe(false);
        });
      });

      describe('when isReply is true and discussionResolved is true', () => {
        beforeEach(() => {
          createComponent({
            props: { isReply: true, discussionResolved: true, canResolve: true },
          });
        });

        it('should display unresolve checkbox', () => {
          expect(findResolveCheckbox().exists()).toBe(false);
          expect(findUnresolveCheckbox().exists()).toBe(true);
        });
      });

      describe('when isReply is false', () => {
        beforeEach(() => {
          createComponent({ props: { isReply: false } });
        });

        it('should not display any resolve checkbox', () => {
          expect(findResolveCheckbox().exists()).toBe(false);
          expect(findUnresolveCheckbox().exists()).toBe(false);
        });
      });

      describe('handle errors', () => {
        beforeEach(async () => {
          wrapper.vm.setError(['could not submit data']);
          await nextTick();
        });

        describe('when there are no errors', () => {
          beforeEach(async () => {
            wrapper.vm.setError([]);
            await nextTick();
          });

          it('should not display error box', () => {
            expect(wrapper.findComponent(GlAlert).exists()).toBe(false);
          });
        });

        it('should display error correctly', async () => {
          expect(await wrapper.findComponent(GlAlert).text()).toBe('could not submit data');
        });
      });

      describe('handle save', () => {
        const createWrapperWithNote = (props) => {
          createComponent({
            props: {
              discussionId: '1',
              noteableId: '1',
              ...props,
            },
          });
          wrapper.vm.onInput('Test comment');
        };

        beforeEach(() => {
          createWrapperWithNote();
        });

        afterEach(() => {
          jest.restoreAllMocks();
        });

        it('should check for sensitive tokens in the note', async () => {
          const detectAndConfirmSensitiveTokens = jest.spyOn(
            secretsDetection,
            'detectAndConfirmSensitiveTokens',
          );

          await wrapper.vm.handleSave();

          expect(detectAndConfirmSensitiveTokens).toHaveBeenCalledWith({ content: 'Test comment' });
        });

        describe('when note is empty', () => {
          beforeEach(async () => {
            createComponent();
            await wrapper.vm.handleSave();
          });

          it('should not emit the creating-note-start event', () => {
            expect(Boolean(wrapper.emitted('creating-note-start'))).toBe(false);
          });
        });

        it('should clear the editor content', () => {
          createWrapperWithNote();
          wrapper.vm.handleSave();
          const content = wrapper.vm.$refs.markdownEditor.value;
          expect(content).toBe('');
        });

        describe('when isEdit is true', () => {
          beforeEach(async () => {
            createWrapperWithNote({ isEdit: true });
            wrapper.vm.handleSave();
            await nextTick();
          });

          it('should emit the creating-note-start event with the correct data', () => {
            expect(wrapper.emitted('creating-note-start')).toMatchObject([
              [
                {
                  body: 'Test comment',
                  id: 'gid://gitlab/Note/12',
                },
              ],
            ]);
          });
        });

        describe('when isReply is true', () => {
          beforeEach(async () => {
            createWrapperWithNote({ isReply: true });
            wrapper.vm.handleSave();
            await nextTick();
          });

          it('should emit the creating-note-start event with the correct data', () => {
            expect(wrapper.emitted('creating-note-start')).toMatchObject([
              [
                {
                  body: 'Test comment',
                  discussionId: '1',
                  individualNote: false,
                  internal: false,
                  noteableId: '1',
                },
              ],
            ]);
          });
        });

        describe('when isReply and isEdit are false', () => {
          beforeEach(async () => {
            wrapper.vm.handleSave();
            await nextTick();
          });

          it('should emit the creating-note-start event with the correct data', () => {
            expect(wrapper.emitted('creating-note-start')).toMatchObject([
              [
                {
                  body: 'Test comment',
                  discussionId: null,
                  individualNote: false,
                  internal: false,
                  noteableId: '1',
                },
              ],
            ]);
          });
        });

        describe('submitting a note', () => {
          describe('when isEdit is true', () => {
            beforeEach(async () => {
              createWrapperWithNote({ isEdit: true });
              await wrapper.vm.handleSave();
            });

            it('should call the update note mutation with the correct data', () => {
              expect(updateNoteHandler).toHaveBeenCalledWith({
                input: {
                  body: 'Test comment',
                  id: 'gid://gitlab/Note/12',
                },
              });
            });
          });

          describe('when isReply is true', () => {
            beforeEach(async () => {
              createWrapperWithNote({ isReply: true });
              await wrapper.vm.handleSave();
            });

            it('should call the create note mutation with the correct data', () => {
              expect(createNoteHandler).toHaveBeenCalledWith(
                expect.objectContaining({
                  createNoteInput: {
                    body: 'Test comment',
                    noteableId: '1',
                    discussionId: '1',
                    internal: false,
                  },
                }),
              );
            });
          });

          describe('when isReply and isEdit are false', () => {
            beforeEach(async () => {
              await wrapper.vm.handleSave();
            });

            it('should call the create note mutation with the correct data', () => {
              expect(createNoteHandler).toHaveBeenCalledWith(
                expect.objectContaining({
                  createNoteInput: {
                    body: 'Test comment',
                    noteableId: '1',
                    discussionId: null,
                    internal: false,
                  },
                }),
              );
            });
          });

          describe('when resolve is selected', () => {
            beforeEach(async () => {
              createWrapperWithNote({ canResolve: true, isReply: true, discussionId: '1' });
              await findResolveCheckbox().vm.$emit('input', true);
              await wrapper.vm.handleSave();
            });

            it('should call the create note mutation with the correct data', () => {
              expect(createNoteHandler).toHaveBeenCalledWith({
                shouldChangeResolvedState: true,
                shouldCreateNote: true,
                createNoteInput: {
                  body: 'Test comment',
                  noteableId: '1',
                  discussionId: '1',
                  internal: false,
                },
                discussionToggleResolveInput: {
                  id: '1',
                  resolve: true,
                },
              });
            });
          });

          it('should not start submitting if the user does not confirm to continue with sensitive tokens', async () => {
            jest
              .spyOn(secretsDetection, 'detectAndConfirmSensitiveTokens')
              .mockImplementation(() => false);

            await wrapper.vm.handleSave();
            expect(Boolean(wrapper.emitted('creating-note-start'))).toBe(false);
          });

          it('should start submitting if the user confirms to continue with sensitive tokens', async () => {
            // also applies to when there are no sensitive tokens in the note
            jest
              .spyOn(secretsDetection, 'detectAndConfirmSensitiveTokens')
              .mockImplementation(() => true);

            await wrapper.vm.handleSave();
            expect(Boolean(wrapper.emitted('creating-note-start'))).toBe(true);
          });
        });

        describe('when there is no error while submitting', () => {
          beforeEach(() => {
            wrapper.vm.onInput('comment');
          });

          describe('when isEdit is true', () => {
            beforeEach(async () => {
              createWrapperWithNote({ isEdit: true });
              await wrapper.vm.handleSave();
            });

            it('should emit the creating-note-success event with the correct data', () => {
              expect(wrapper.emitted('creating-note-success')).toMatchObject([[{ id: '1' }]]);
            });
          });

          describe('when isEdit is false', () => {
            beforeEach(async () => {
              createWrapperWithNote({ isEdit: false });
              await wrapper.vm.handleSave();
            });

            it('should emit the creating-note-success event with the correct data', () => {
              expect(wrapper.emitted('creating-note-success')).toMatchObject([[{ id: '2' }]]);
            });
          });

          it('should set note to empty string', async () => {
            await wrapper.vm.handleSave();
            expect(wrapper.vm.$refs.markdownEditor.value).toBe('');
          });

          it('should clear the autosave drafts for the note and the internal note flag', async () => {
            await wrapper.vm.handleSave();

            expect(clearDraft).toHaveBeenCalledWith(wrapper.vm.autosaveKey);
            expect(clearDraft).toHaveBeenCalledWith(wrapper.vm.autosaveKeyInternalNote);
          });
        });

        describe('when there is an error while submitting', () => {
          beforeEach(() => {
            createNoteHandler.mockRejectedValue(new Error('random error'));
          });

          it('should emit the creating-note-failed event with the correct value', async () => {
            await wrapper.vm.handleSave();

            expect(wrapper.emitted('creating-note-failed')).toHaveLength(1);
            expect(wrapper.emitted('creating-note-failed')[0][0].message).toBe('random error');
          });

          it('should set the note to the previous value', async () => {
            await wrapper.vm.handleSave();
            expect(wrapper.vm.$refs.markdownEditor.value).toBe('Test comment');
          });

          it('should set the errors with the correct value', async () => {
            await wrapper.vm.handleSave();
            const glAlert = wrapper.findComponent(GlAlert);

            expect(await glAlert.text()).toBe(
              'An unexpected error occurred trying to submit your comment. Please try again.',
            );
          });
        });
      });

      describe('handle comment button and internal note check box', () => {
        const submitButton = () => wrapper.findComponentByTestId('wiki-note-comment-button');
        const internalNoteCheckbox = () => wrapper.findByTestId('wiki-internal-note-checkbox');

        beforeEach(() => {
          createComponent({ props: { canSetInternalNote: true } });
        });

        it('should render both correctly', async () => {
          expect(await submitButton().text()).toBe('Comment');
          expect(internalNoteCheckbox().exists()).toBe(true);
        });

        describe('when isReply is true', () => {
          beforeEach(() => {
            createComponent({ props: { isReply: true } });
          });

          it('should render neither', () => {
            expect(submitButton().exists()).toBe(false);
            expect(internalNoteCheckbox().exists()).toBe(false);
          });
        });

        describe('when isEdit is true', () => {
          beforeEach(() => {
            createComponent({ props: { isEdit: true } });
          });

          it('should render neither', () => {
            expect(submitButton().exists()).toBe(false);
            expect(internalNoteCheckbox().exists()).toBe(false);
          });
        });

        it('should disable submit button if the editor is empty', () => {
          expect(submitButton().props('disabled')).toBe(true);
        });

        describe('when the editor has content', () => {
          beforeEach(async () => {
            wrapper.vm.onInput('comment');
            await nextTick();
          });

          it('should enable the submit button', () => {
            expect(submitButton().props('disabled')).toBe(false);
          });
        });

        describe('when submitting', () => {
          beforeEach(() => {
            // not waiting for it to finish
            wrapper.vm.handleSave();
          });

          it('should disable editor', () => {
            expect(submitButton().props('disabled')).toBe(true);
          });
        });
      });

      describe('reply and edit buttons', () => {
        const saveButton = () => wrapper.findComponentByTestId('wiki-note-save-button');
        const cancelButton = () => wrapper.findByTestId('wiki-note-cancel-button');

        beforeEach(() => {
          createComponent({ props: { isEdit: true } });
        });

        it('should render both save and cancel with correct text buttons if isEdit is true', async () => {
          expect(await saveButton().text()).toBe('Save comment');
          expect(await cancelButton().text()).toBe('Cancel');
        });

        describe('when isReply is true', () => {
          beforeEach(() => {
            createComponent({ props: { isReply: true, isEdit: false } });
          });

          it('should render both save and cancel with correct text buttons', async () => {
            expect(await saveButton().text()).toBe('Reply');
            expect(await cancelButton().text()).toBe('Cancel');
          });
        });

        describe('when isEdit and isReply are false', () => {
          beforeEach(() => {
            createComponent({ props: { isReply: false, isEdit: false } });
          });

          it('should not render either button', () => {
            expect(saveButton().exists()).toBe(false);
            expect(cancelButton().exists()).toBe(false);
          });
        });

        it('should be disabled if the editor is empty', () => {
          expect(saveButton().props('disabled')).toBe(true);
        });

        describe('when the editor has content', () => {
          beforeEach(async () => {
            wrapper.vm.onInput('comment');
            await nextTick();
          });

          it('should enable the save button', () => {
            expect(saveButton().props('disabled')).toBe(false);
          });
        });

        describe('when submitting', () => {
          beforeEach(() => {
            wrapper.vm.handleSave();
          });

          it('should disable editor', () => {
            expect(saveButton().props('disabled')).toBe(true);
          });
        });
      });

      describe('handleCancel', () => {
        afterEach(() => {
          jest.clearAllMocks();
        });

        describe('when note is empty', () => {
          beforeEach(async () => {
            await wrapper.vm.handleCancel();
          });

          it('should emit cancel event', () => {
            expect(Boolean(wrapper.emitted('cancel'))).toBe(true);
          });
        });

        describe('when note is not empty', () => {
          const createWrapperWithNote = (props) => {
            createComponent({
              props,
            });

            wrapper.vm.onInput('Test comment');
          };

          beforeEach(() => {
            createWrapperWithNote();
          });

          describe('when isEdit is true', () => {
            let confirmActionSpy;

            beforeEach(async () => {
              createWrapperWithNote({ isEdit: true });
              confirmActionSpy = jest
                .spyOn(confirmViaGLModal, 'confirmAction')
                .mockImplementation(() => false);
              await wrapper.vm.handleCancel();
            });

            it('should confirm if the user wants to cancel with the correct text', () => {
              expect(confirmActionSpy).toHaveBeenCalledWith(
                'Are you sure you want to cancel editing this comment?',
                {
                  primaryBtnText: 'Discard changes',
                  cancelBtnText: 'Continue editing',
                },
              );
            });
          });

          describe('when isReply is true', () => {
            let confirmActionSpy;

            beforeEach(async () => {
              createWrapperWithNote({ isReply: true });
              confirmActionSpy = jest
                .spyOn(confirmViaGLModal, 'confirmAction')
                .mockImplementation(() => false);
              await wrapper.vm.handleCancel();
            });

            it('should confirm if the user wants to cancel with the correct text', () => {
              expect(confirmActionSpy).toHaveBeenCalledWith(
                'Are you sure you want to cancel creating this comment?',
                {
                  primaryBtnText: 'Discard changes',
                  cancelBtnText: 'Continue creating',
                },
              );
            });
          });

          it('should emit cancel if user confirms to cancel', async () => {
            jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => true);
            await wrapper.vm.handleCancel();

            expect(Boolean(wrapper.emitted('cancel'))).toBe(true);
          });

          it('should not emit cancel if user does not confirm to cancel', async () => {
            jest.spyOn(confirmViaGLModal, 'confirmAction').mockImplementation(() => false);
            await wrapper.vm.handleCancel();

            expect(Boolean(wrapper.emitted('cancel'))).toBe(false);
          });
        });
      });
    });
  });
});
