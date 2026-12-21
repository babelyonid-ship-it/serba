import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WikiDiscussion from '~/wikis/wiki_notes/components/wiki_discussion.vue';
import WikiNote from '~/wikis/wiki_notes/components/wiki_note.vue';
import PlaceholderNote from '~/wikis/wiki_notes/components/placeholder_note.vue';
import DiscussionActions from '~/wikis/wiki_notes/components/discussion_actions.vue';
import WikiDiscussionsSignedOut from '~/wikis/wiki_notes/components/wiki_discussions_signed_out.vue';
import WikiCommentForm from '~/wikis/wiki_notes/components/wiki_comment_form.vue';
import * as autosave from '~/lib/utils/autosave';
import ToggleRepliesWidget from '~/notes/components/toggle_replies_widget.vue';
import { currentUserData, discussion, noteableId, noteableType, note } from '../mock_data';

describe('WikiDiscussion', () => {
  let wrapper;

  const createWrapper = ({ props, provideData = { userData: currentUserData } } = {}) =>
    shallowMountExtended(WikiDiscussion, {
      propsData: {
        discussion,
        noteableId,
        ...props,
      },
      provide: {
        noteableType,
        currentUserData,
        ...provideData,
      },
    });

  const noteFooter = () => wrapper.findByTestId('wiki-note-footer');

  beforeEach(() => {
    wrapper = createWrapper();
  });

  describe('renders correctly', () => {
    it('should render wiki note correctly', () => {
      expect(wrapper.findComponent(WikiNote).props('note')).toMatchObject(note);
    });

    it('should not render note footer if there is no reply and replying is false', () => {
      // there is only one note in discussion array so there is no reply
      expect(wrapper.findByTestId('wiki-note-footer').exists()).toBe(false);
    });

    describe('when isReplying is true', () => {
      beforeEach(async () => {
        wrapper.vm.toggleReplying(true);
        await nextTick();
      });

      it('should render note footer', () => {
        expect(wrapper.findByTestId('wiki-note-footer').exists()).toBe(true);
      });
    });

    describe('when there are replies', () => {
      beforeEach(() => {
        wrapper = createWrapper({
          props: {
            discussion: {
              ...discussion,
              notes: {
                nodes: [
                  note,
                  {
                    ...note,
                    body: 'another example note',
                    bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">another example note</p>',
                  },
                ],
              },
            },
          },
        });
      });

      it('should toggle reply visibility each time the toggle replies widget is toggled', async () => {
        const toggleRepliesWidget = wrapper.findComponent(ToggleRepliesWidget);

        toggleRepliesWidget.vm.$emit('toggle');
        await nextTick();
        expect(noteFooter().findComponent(WikiNote).exists()).toBe(false);

        toggleRepliesWidget.vm.$emit('toggle');
        await nextTick();
        expect(noteFooter().findComponent(WikiNote).exists()).toBe(true);
      });

      it("should set 'replyNote' prop to true on rendered replies", () => {
        expect(noteFooter().findComponent(WikiNote).props('replyNote')).toBe(true);
      });

      it('should render reply in note footer by default', () => {
        expect(noteFooter().findComponent(WikiNote).props('note')).toMatchObject({
          ...note,
          body: 'another example note',
          bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">another example note</p>',
        });
      });

      describe('when "placeholderNote" is set', () => {
        beforeEach(async () => {
          wrapper.vm.setPlaceHolderNote({
            body: 'another example note',
          });
          await nextTick();
        });

        it('should render placeholder correctly note', () => {
          const placeholderNote = noteFooter().findComponent(PlaceholderNote);
          expect(placeholderNote.props('note')).toStrictEqual({
            body: 'another example note',
          });
        });
      });

      describe('when note-deleted is emmitted from a note', () => {
        beforeEach(() => {
          wrapper = createWrapper({
            props: {
              discussion: {
                ...discussion,
                notes: {
                  nodes: [
                    note,
                    {
                      ...note,
                      id: 2,
                      body: 'first note',
                      bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">first note</p>',
                    },
                    {
                      ...note,
                      id: 3,
                      body: 'second note',
                      bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">second note</p>',
                    },
                    {
                      ...note,
                      id: 4,
                      body: 'third note',
                      bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">third note</p>',
                    },
                  ],
                },
              },
            },
          });
        });

        describe('when emitted from the first note', () => {
          beforeEach(async () => {
            await wrapper.findComponent(WikiNote).vm.$emit('note-deleted');
          });

          it('should emit "note-deleted" with the first note id', () => {
            expect(wrapper.emitted('note-deleted')).toEqual([[note.id]]);
          });
        });

        describe.each`
          replyIndex | noteId
          ${0}       | ${2}
          ${1}       | ${3}
          ${2}       | ${4}
        `('when emitted from the reply at index $replyIndex', ({ replyIndex, noteId }) => {
          beforeEach(async () => {
            await noteFooter().findAllComponents(WikiNote).at(replyIndex).vm.$emit('note-deleted');
          });

          it('should emit "note-deleted" with the correct id', () => {
            expect(wrapper.emitted('note-deleted')).toEqual([[noteId]]);
          });
        });
      });
    });
  });

  describe('when user is not signed in', () => {
    beforeEach(() => {
      wrapper = createWrapper({
        props: { discussion: { ...discussion, notes: { nodes: [note, note] } } },
        provideData: { currentUserData: null },
      });
    });

    it('should render wiki discussion signed out component', () => {
      expect(noteFooter().findComponent(WikiDiscussionsSignedOut).exists()).toBe(true);
    });

    it('should not render reply form placeholder', () => {
      expect(noteFooter().findComponent(DiscussionActions).exists()).toBe(false);
    });

    it('should not render reply form', () => {
      expect(noteFooter().findComponent(WikiCommentForm).exists()).toBe(false);
    });
  });

  describe('component functions properly when user is signed in', () => {
    beforeEach(() => {
      wrapper = createWrapper({
        props: { discussion: { ...discussion, notes: { nodes: [note, note] } } },
      });
    });

    it('should call clearDraft whenever toggle reply is called with a value of false', () => {
      const clearDraftSpy = jest.spyOn(autosave, 'clearDraft');

      wrapper.vm.toggleReplying(false);

      expect(clearDraftSpy).toHaveBeenCalledTimes(1);
    });

    it('should not render wiki discussion signed out component', () => {
      expect(noteFooter().findComponent(WikiDiscussionsSignedOut).exists()).toBe(false);
    });

    it('should render reply form placeholder if isReplying is false', () => {
      // isReplying is set to false by default
      expect(noteFooter().findComponent(DiscussionActions).exists()).toBe(true);
    });

    describe('when isReplying is true', () => {
      beforeEach(async () => {
        wrapper.vm.toggleReplying(true);
        await nextTick();
      });

      it('should render reply form', () => {
        expect(Boolean(wrapper.vm.$refs.commentForm)).toBe(true);
      });
    });

    describe("when 'reply' event is fired from wiki note", () => {
      beforeEach(async () => {
        const wikiNote = wrapper.findComponent(WikiNote);
        wikiNote.vm.$emit('reply');
        await nextTick();
      });

      it('should render replyForm', () => {
        expect(Boolean(wrapper.vm.$refs.commentForm)).toBe(true);
      });
    });

    describe('when show-reply-form event is fired from discussion actions', () => {
      beforeEach(async () => {
        const replyPlaceholder = wrapper.findComponent(DiscussionActions);
        replyPlaceholder.vm.$emit('show-reply-form');
        await nextTick();
      });

      it('should render reply form', () => {
        expect(Boolean(wrapper.vm.$refs.commentForm)).toBe(true);
      });
    });
  });

  describe('reply form', () => {
    let replyForm;
    beforeEach(async () => {
      wrapper.vm.toggleReplying(true);
      await nextTick();
      replyForm = wrapper.vm.$refs.commentForm;
    });

    describe('when cancel event is fired', () => {
      beforeEach(async () => {
        replyForm.$emit('cancel');
        await nextTick();
      });

      it('should unrender relpyForm', () => {
        expect(Boolean(wrapper.vm.$refs.commentForm)).toBe(false);
      });
    });

    describe('when creating-note-start event is fired', () => {
      beforeEach(async () => {
        replyForm.$emit('creating-note-start', {
          body: 'another example note',
          bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">another example note</p>',
        });
        await nextTick();
      });

      it('should set placeholder correctly', () => {
        const placeholderNote = wrapper.findComponent(PlaceholderNote).props('note');
        expect(placeholderNote).toMatchObject({
          body: 'another example note',
          bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">another example note</p>',
        });
      });
    });

    describe('when creating-note-done event is fired', () => {
      beforeEach(async () => {
        replyForm.$emit('creating-note-done');
        await nextTick();
      });

      it('should remove placeholder note', () => {
        const placeholderNote = wrapper.findComponent(PlaceholderNote);
        expect(placeholderNote.exists()).toBe(false);
      });
    });

    describe('when creating-note-success event is fired', () => {
      beforeEach(async () => {
        const newReply = {
          ...note,
          id: 'gid://gitlab/DiscussionNote/1525',
        };
        replyForm.$emit('creating-note-success', { notes: { nodes: [newReply] } });
        await nextTick();
      });

      it('should remove placeholer', () => {
        const placeholderNote = wrapper.findComponent(PlaceholderNote);
        expect(placeholderNote.exists()).toBe(false);
      });
    });
  });
});
