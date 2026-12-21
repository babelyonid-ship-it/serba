import { GlFormTextarea } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import HistoryCommentEditor from 'ee/vulnerabilities/components/history_comment_editor.vue';

describe('History Comment Editor', () => {
  let wrapper;

  const createWrapper = (props) => {
    wrapper = shallowMount(HistoryCommentEditor, {
      propsData: { isSaving: false, ...props },
    });
  };

  const textarea = () => wrapper.findComponent(GlFormTextarea);
  const saveButton = () => wrapper.findComponent({ ref: 'saveButton' });
  const cancelButton = () => wrapper.findComponent({ ref: 'cancelButton' });

  describe.each`
    placeholder  | expected
    ${undefined} | ${'Add a comment'}
    ${'Reply…'}  | ${'Reply…'}
  `('when given the placeholder $placeholder', ({ placeholder, expected }) => {
    beforeEach(() => {
      createWrapper({ placeholder });
    });

    it('shows the expected placeholder', () => {
      expect(textarea().attributes('placeholder')).toBe(expected);
    });
  });

  describe.each`
    saveButtonText | expected
    ${undefined}   | ${'Save comment'}
    ${'Reply'}     | ${'Reply'}
  `('when given the save button text $saveButtonText', ({ saveButtonText, expected }) => {
    beforeEach(() => {
      createWrapper({ saveButtonText });
    });

    it('shows the expected text on the save button', () => {
      expect(saveButton().text()).toBe(expected);
    });
  });

  describe('when there is no comment', () => {
    beforeEach(() => {
      createWrapper();
    });

    it('shows the placeholder text', () => {
      expect(textarea().props('value')).toBe('');
    });
  });

  describe('when an initial comment is passed in', () => {
    let initialComment;

    beforeEach(() => {
      initialComment = 'some comment';
      createWrapper({ initialComment });
    });

    it('shows the comment', () => {
      expect(textarea().props('value')).toBe(initialComment);
    });
  });

  describe('when there are extra spaces', () => {
    let initialComment;

    beforeEach(() => {
      initialComment = '    some comment    ';
      createWrapper({ initialComment });
    });

    it('trims the comment', () => {
      expect(textarea().props('value')).toBe(initialComment.trim());
    });
  });

  describe('when the save button is clicked', () => {
    let comment;

    beforeEach(() => {
      createWrapper();
      comment = 'new comment';
      textarea().vm.$emit('input', comment);
      saveButton().vm.$emit('click');
    });

    it('emits the save event with the new comment', () => {
      expect(wrapper.emitted().save).toHaveLength(1);
      expect(wrapper.emitted().save[0][0]).toBe(comment);
    });
  });

  it('sanitizes a new comment to protect against an XSS attack', () => {
    createWrapper();
    const comment = '"><img src=x onerror=alert(document.domain)>';
    const sanitizedComment = '"&gt;<img src="x">';
    textarea().vm.$emit('input', comment);
    saveButton().vm.$emit('click');

    expect(wrapper.emitted().save).toHaveLength(1);
    expect(wrapper.emitted().save[0][0]).toBe(sanitizedComment);
  });

  it('sanitizes a new comment to protect against an XSS attack using an iframe', () => {
    createWrapper();
    const comment = `"><iframe src='hxxps://nefarious.com'>'`;
    const sanitizedComment = `"&gt;`;
    textarea().vm.$emit('input', comment);
    saveButton().vm.$emit('click');

    expect(wrapper.emitted().save).toHaveLength(1);
    expect(wrapper.emitted().save[0][0]).toBe(sanitizedComment);
  });

  describe('when the cancel button is clicked', () => {
    beforeEach(() => {
      createWrapper();
      cancelButton().vm.$emit('click');
    });

    it('emits the cancel event', () => {
      expect(wrapper.emitted().cancel).toHaveLength(1);
    });
  });

  describe('when there is no text or only whitespace in the textarea', () => {
    beforeEach(async () => {
      createWrapper({ initialComment: 'some comment' });
      textarea().vm.$emit('input', '    ');
      await nextTick();
    });

    it('disables the save button', () => {
      expect(saveButton().props('disabled')).toBe(true);
    });
  });

  describe('when the comment is being saved', () => {
    beforeEach(() => {
      createWrapper({ isSaving: true });
    });

    it('disables all elements', () => {
      expect(textarea().attributes('disabled')).toBeDefined();
      expect(saveButton().props('loading')).toBe(true);
      expect(cancelButton().props('disabled')).toBe(true);
    });
  });
});
