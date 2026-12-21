import { GlButton, GlCollapsibleListbox, GlListboxItem } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { extendedWrapper } from 'helpers/vue_test_utils_helper';
import CommentTypeDropdown from '~/notes/components/comment_type_dropdown.vue';
import * as constants from '~/notes/constants';
import { COMMENT_FORM } from '~/notes/i18n';

describe('CommentTypeDropdown component', () => {
  let wrapper;

  const findCommentButton = () => wrapper.findComponent(GlButton);
  const findCommentListboxOption = () => wrapper.findAllComponents(GlListboxItem).at(0);
  const findDiscussionListboxOption = () => wrapper.findAllComponents(GlListboxItem).at(1);

  const mountComponent = ({ props = {} } = {}) => {
    wrapper = extendedWrapper(
      mount(CommentTypeDropdown, {
        propsData: {
          noteableDisplayName: 'issue',
          noteType: constants.COMMENT,
          ...props,
        },
        stubs: {
          GlCollapsibleListbox,
          GlListboxItem,
        },
      }),
    );
  };

  it('has correct button type for quick submit', () => {
    mountComponent();

    expect(findCommentButton().attributes('type')).toBe('submit');
  });

  describe.each`
    isInternalNote | isReviewDropdown | buttonText
    ${false}       | ${false}         | ${COMMENT_FORM.comment}
    ${true}        | ${false}         | ${COMMENT_FORM.internalComment}
    ${false}       | ${true}          | ${COMMENT_FORM.addToReviewButton.saveComment}
    ${true}        | ${true}          | ${COMMENT_FORM.internalComment}
  `(
    'when the note type is comment, `isInternalNote` is $isInternalNote and `isReviewDropdown` is $isReviewDropdown',
    ({ isInternalNote, isReviewDropdown, buttonText }) => {
      beforeEach(() => {
        mountComponent({
          props: { noteType: constants.COMMENT, isInternalNote, isReviewDropdown },
        });
      });

      it(`labels the action button as "${buttonText}"`, () => {
        expect(findCommentButton().text()).toBe(buttonText);
      });
    },
  );

  describe('when comment is selected', () => {
    beforeEach(() => {
      mountComponent({ props: { noteType: constants.COMMENT } });
    });

    it('Should set correct dropdown item checked', () => {
      expect(findCommentListboxOption().props('isSelected')).toBe(true);
      expect(findDiscussionListboxOption().props('isSelected')).toBe(false);
    });
  });

  describe.each`
    isInternalNote | isReviewDropdown | buttonText
    ${false}       | ${false}         | ${COMMENT_FORM.startThread}
    ${true}        | ${false}         | ${COMMENT_FORM.startInternalThread}
    ${false}       | ${true}          | ${COMMENT_FORM.addToReviewButton.saveThread}
    ${true}        | ${true}          | ${COMMENT_FORM.startInternalThread}
  `(
    'when the note type is discussion, `isInternalNote` is $isInternalNote and `isReviewDropdown` is $isReviewDropdown',
    ({ isInternalNote, isReviewDropdown, buttonText }) => {
      beforeEach(() => {
        mountComponent({
          props: { noteType: constants.DISCUSSION, isInternalNote, isReviewDropdown },
        });
      });

      it(`labels the action button as "${buttonText}"`, () => {
        expect(findCommentButton().text()).toBe(buttonText);
      });
    },
  );

  describe('when discussion is selected', () => {
    beforeEach(() => {
      mountComponent({ props: { noteType: constants.DISCUSSION } });
    });

    it('Should set correct dropdown item option checked', () => {
      expect(findCommentListboxOption().props('isSelected')).toBe(false);
      expect(findDiscussionListboxOption().props('isSelected')).toBe(true);
    });
  });

  describe('when clicking on an alternate dropdown option', () => {
    beforeEach(() => {
      mountComponent({ props: { noteType: constants.DISCUSSION } });
    });

    it('Should emit `change` event', () => {
      findCommentListboxOption().trigger('click');
      findDiscussionListboxOption().trigger('click');

      expect(wrapper.emitted('change')[0]).toEqual([constants.COMMENT]);
      expect(wrapper.emitted('change')).toHaveLength(1);
    });
  });

  describe('when clicking on the action button', () => {
    beforeEach(() => {
      mountComponent({ props: { noteType: constants.DISCUSSION } });
    });

    it('Should emit `click` event', () => {
      findCommentButton().vm.$emit('click');

      expect(wrapper.emitted('click').length > 0).toBe(true);
    });
  });
});
