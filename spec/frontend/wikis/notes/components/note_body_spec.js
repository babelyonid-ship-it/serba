import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import NoteEditedText from '~/notes/components/note_edited_text.vue';
import WikiCommentForm from '~/wikis/wiki_notes/components/wiki_comment_form.vue';
import NoteBody from '~/wikis/wiki_notes/components/note_body.vue';
import { renderGFM } from '~/behaviors/markdown/render_gfm';
import { wikiCommentFormProvideData, note, noteableId } from '../mock_data';

jest.mock('~/behaviors/markdown/render_gfm');

describe('NoteBody', () => {
  let wrapper;

  const createWrapper = (propsData) =>
    shallowMountExtended(NoteBody, {
      propsData: {
        note,
        noteableId,
        ...propsData,
      },
      provide: wikiCommentFormProvideData,
      stubs: {
        WikiCommentForm,
      },
    });

  describe('renders correctly', () => {
    describe('when is editing is false', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it('should render note content correctly', async () => {
        const content = await wrapper.findByTestId('wiki-note-content').text();

        expect(content).toBe('an example note');
      });

      it('calls renderGFM after nextTick', async () => {
        await nextTick();

        expect(renderGFM).toHaveBeenCalled();
      });

      it('should not render "Edited" text if lastEditedBy is not present', () => {
        const editedComponent = wrapper.findComponent(NoteEditedText);

        expect(editedComponent.exists()).toBe(false);
      });

      describe('when lastEditedBy is present', () => {
        beforeEach(() => {
          // remounting to trigger mounted function
          wrapper = createWrapper({
            note: { ...note, lastEditedBy: { name: 'user', webPath: '/user' } },
            noteableId,
          });
        });

        it('should render "Edited" text', () => {
          const editedComponent = wrapper.findComponent(NoteEditedText);
          expect(editedComponent.exists()).toBe(true);
        });
      });
    });

    describe('when is editing is true', () => {
      beforeEach(() => {
        wrapper = createWrapper();
      });

      it('should render note content in wiki comment form if hasDrafts is false', async () => {
        await wrapper.setProps({ isEditing: true });
        await nextTick();

        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        await nextTick();

        expect(wikiCommentForm.vm.$refs.markdownEditor.value).toBe('an example note');
      });

      it('should not render note content in wiki comment form if hasDrafts is true', async () => {
        // making sure this component is not setting the content of the wiki comment form if there is a draft
        Object.defineProperty(wrapper.vm, 'hasDraft', {
          get() {
            return true;
          },
        });

        wrapper.setProps({ isEditing: true });
        await nextTick();

        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        await nextTick();

        expect(wikiCommentForm.vm.$refs.markdownEditor.value).toBe('');
      });
    });
  });

  describe('comment form', () => {
    beforeEach(() => {
      wrapper = createWrapper({ isEditing: true });
    });

    describe('when cancel event is emitted from the comment form', () => {
      beforeEach(async () => {
        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        wikiCommentForm.vm.$emit('cancel');
        await nextTick();
      });

      it('should emit "cancel-edit" event', () => {
        expect(wrapper.emitted('cancel-edit')).toHaveLength(1);
      });
    });

    describe('when creating-note-start event is emitted from the comment form', () => {
      beforeEach(async () => {
        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        wikiCommentForm.vm.$emit('creating-note-start');
        await nextTick();
      });

      it('should emit "creating-note-start" event', () => {
        expect(wrapper.emitted('creating-note-start')).toHaveLength(1);
      });
    });

    describe('when creating-note-done event is emitted from the comment form', () => {
      beforeEach(async () => {
        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        wikiCommentForm.vm.$emit('creating-note-done');
        await nextTick();
      });

      it('should emit "creating-note-done" event', () => {
        expect(wrapper.emitted('creating-note-done')).toHaveLength(1);
      });
    });

    describe('when creating-note-success event is emitted from the comment form', () => {
      beforeEach(async () => {
        const wikiCommentForm = wrapper.findComponent(WikiCommentForm);
        wikiCommentForm.vm.$emit('creating-note-success', {
          ...note,
          body: 'updated note',
          bodyHtml: '<p data-sourcepos="1:1-1:29" dir="auto">updated note</p>',
        });
        wrapper.setProps({ isEditing: false });
        await nextTick();
      });

      it('should update note text correctly', async () => {
        expect(await wrapper.findByTestId('wiki-note-content').text()).toBe('updated note');
      });
    });
  });
});
