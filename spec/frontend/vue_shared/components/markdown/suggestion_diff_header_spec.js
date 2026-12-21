import { GlLoadingIcon } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import ApplySuggestion from '~/vue_shared/components/markdown/apply_suggestion.vue';
import SuggestionDiffHeader from '~/vue_shared/components/markdown/suggestion_diff_header.vue';

const DEFAULT_PROPS = {
  batchSuggestionsCount: 2,
  canApply: true,
  isApplied: false,
  isBatched: false,
  isApplyingBatch: false,
  helpPagePath: 'path_to_docs',
  defaultCommitMessage: 'Apply suggestion',
};

describe('Suggestion Diff component', () => {
  let wrapper;

  const createComponent = (props) => {
    wrapper = shallowMount(SuggestionDiffHeader, {
      propsData: {
        ...DEFAULT_PROPS,
        ...props,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
  };

  beforeEach(() => {
    window.gon.current_user_id = 1;
  });

  const findApplyButton = () => wrapper.findComponent(ApplySuggestion);
  const findApplyBatchButton = () => wrapper.find('.js-apply-batch-btn');
  const findAddToBatchButton = () => wrapper.findComponent('.js-add-to-batch-btn');
  const findRemoveFromBatchButton = () => wrapper.findComponent('.js-remove-from-batch-btn');
  const findHeader = () => wrapper.find('.js-suggestion-diff-header');
  const findHelpButton = () => wrapper.find('.js-help-btn');
  const findLoading = () => wrapper.findComponent(GlLoadingIcon);

  it('renders a suggestion header', () => {
    createComponent();

    const header = findHeader();

    expect(header.exists()).toBe(true);
    expect(header.html().includes('Suggested change')).toBe(true);
  });

  it('renders a help button', () => {
    createComponent();

    expect(findHelpButton().exists()).toBe(true);
  });

  describe('when there is more than 1 suggestion', () => {
    beforeEach(() => {
      createComponent({
        suggestionsCount: 2,
      });
    });

    it('renders add to batch button', () => {
      const applyBtn = findApplyButton();
      const addToBatchBtn = findAddToBatchButton();

      expect(applyBtn.exists()).toBe(false);

      expect(addToBatchBtn.exists()).toBe(true);
      expect(addToBatchBtn.html().includes('Add suggestion to batch')).toBe(true);
    });
  });

  it('does not render apply suggestion button with anonymous user', () => {
    window.gon.current_user_id = null;

    createComponent();

    expect(findApplyButton().exists()).toBe(false);
  });

  describe('when apply suggestion is clicked', () => {
    beforeEach(() => {
      createComponent({ batchSuggestionsCount: 0 });

      findApplyButton().vm.$emit('apply');
    });

    it('emits apply', () => {
      expect(wrapper.emitted().apply).toEqual([[expect.any(Function), undefined]]);
    });

    it('does not render apply suggestion and add to batch buttons', () => {
      expect(findApplyButton().exists()).toBe(false);
      expect(findAddToBatchButton().exists()).toBe(false);
    });

    it('shows loading', () => {
      expect(findLoading().exists()).toBe(true);
      expect(wrapper.text()).toContain('Applying suggestion…');
    });

    describe('when callback of apply is called', () => {
      beforeEach(async () => {
        const [callback] = wrapper.emitted().apply[0];

        callback();

        await nextTick();
      });

      it('hides loading', () => {
        expect(findApplyButton().exists()).toBe(true);
        expect(findLoading().exists()).toBe(false);
      });
    });
  });

  describe('when add to batch is clicked', () => {
    beforeEach(() => {
      createComponent({
        suggestionsCount: 2,
      });

      findAddToBatchButton().vm.$emit('click');
    });

    it('emits add-to-batch', () => {
      expect(wrapper.emitted('add-to-batch')).toEqual([[]]);
    });
  });

  describe('when remove from batch is clicked', () => {
    beforeEach(() => {
      createComponent({ isBatched: true });

      findRemoveFromBatchButton().vm.$emit('click');
    });

    it('emits remove-from-batch', () => {
      expect(wrapper.emitted('remove-from-batch')).toEqual([[]]);
    });
  });

  describe('apply suggestions is clicked', () => {
    it('emits apply-batch', () => {
      createComponent({ isBatched: true, batchSuggestionsCount: 2 });

      findApplyButton().vm.$emit('apply');

      expect(wrapper.emitted('apply-batch')).toEqual([[undefined]]);
    });
  });

  describe('when isBatched is true', () => {
    beforeEach(() => {
      createComponent({
        batchSuggestionsCount: 9,
        isBatched: true,
      });
    });

    it('shows remove from batch and apply batch buttons and displays the batch count', () => {
      const applyBatchBtn = findApplyButton();
      const removeFromBatchBtn = findRemoveFromBatchButton();

      expect(removeFromBatchBtn.exists()).toBe(true);
      expect(removeFromBatchBtn.html().includes('Remove from batch')).toBe(true);

      expect(applyBatchBtn.exists()).toBe(true);
      expect(applyBatchBtn.html().includes('Apply suggestion')).toBe(true);
      expect(applyBatchBtn.html().includes(String('9'))).toBe(true);
    });

    it('hides add to batch and apply buttons', () => {
      expect(findApplyButton().exists()).toBe(true);
      expect(findAddToBatchButton().exists()).toBe(false);
    });
  });

  describe('when isBatched and isApplyingBatch are true', () => {
    beforeEach(() => {
      createComponent({
        isBatched: true,
        isApplyingBatch: true,
      });
    });

    it('shows loading', () => {
      expect(findLoading().exists()).toBe(true);
      expect(wrapper.text()).toContain('Applying suggestions…');
    });

    describe('with a single suggestion in the batch', () => {
      beforeEach(() => {
        createComponent({
          batchSuggestionsCount: 1,
          isBatched: true,
          isApplyingBatch: true,
        });
      });

      it('adjusts the loading message', () => {
        expect(findLoading().exists()).toBe(true);
        expect(wrapper.text()).toContain('Applying suggestion…');
      });
    });

    it('hides remove from batch and apply suggestions buttons', () => {
      expect(findRemoveFromBatchButton().exists()).toBe(false);
      expect(findApplyBatchButton().exists()).toBe(false);
    });
  });

  describe('canApply is set to false', () => {
    beforeEach(() => {
      createComponent({ canApply: false });
    });

    it('disables apply suggestion and hides add to batch button', () => {
      expect(findApplyButton().exists()).toBe(false);
      expect(findAddToBatchButton().exists()).toBe(false);
    });
  });

  describe('tooltip message for apply button', () => {
    const findTooltip = () => getBinding(findApplyButton().element, 'gl-tooltip');

    describe('when button is applicable', () => {
      beforeEach(() => {
        createComponent({ batchSuggestionsCount: 1, isBatched: true });
      });

      it('renders no tooltip message', () => {
        const tooltip = findTooltip();

        expect(tooltip.value).toBe(false);
      });
    });

    describe('when button is not applicable', () => {
      const inapplicableReason = 'lorem';

      beforeEach(() => {
        createComponent({ canApply: false, inapplicableReason, batchSuggestionsCount: 0 });
      });

      it('renders the inapplicable reason in the tooltip', () => {
        const tooltip = findTooltip();

        expect(tooltip.value).toBe(inapplicableReason);
      });
    });
  });
});
