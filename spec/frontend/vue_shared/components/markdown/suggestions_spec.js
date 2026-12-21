import { nextTick, reactive } from 'vue';
import { cloneDeep } from 'lodash-es';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import SuggestionsComponent from '~/vue_shared/components/markdown/suggestions.vue';

const MOCK_DATA = {
  suggestions: [
    {
      id: 1,
      appliable: true,
      applied: false,
      current_user: {
        can_apply: true,
      },
      diff_lines: [
        {
          can_receive_suggestion: false,
          line_code: null,
          meta_data: null,
          new_line: null,
          old_line: 5,
          rich_text: '-test',
          text: '-test',
          type: 'old',
        },
        {
          can_receive_suggestion: true,
          line_code: null,
          meta_data: null,
          new_line: 5,
          old_line: null,
          rich_text: '+new test',
          text: '+new test',
          type: 'new',
        },
      ],
    },
  ],
  noteHtml: `
      <div class="suggestion">
      <div class="line">-oldtest</div>
    </div>
    <div class="suggestion">
      <div class="line">+newtest</div>
    </div>
  `,
  helpPagePath: 'path_to_docs',
  defaultCommitMessage: 'Apply suggestion',
};

describe('Suggestion component', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = mountExtended(SuggestionsComponent, {
      propsData: {
        ...MOCK_DATA,
        ...props,
      },
    });
  };

  const findSuggestionsContainer = () => wrapper.findByTestId('suggestions-container');

  beforeEach(async () => {
    createComponent();

    await nextTick();
  });

  describe('when a rendered suggestion diff emits an event', () => {
    const noteHtmlWithSuggestion = `
      <div class="suggestion">
        <div class="js-render-suggestion">+newtest</div>
      </div>
    `;

    const createWithRenderedSuggestion = async (props = {}) => {
      createComponent({ noteHtml: noteHtmlWithSuggestion, suggestionsCount: 2, ...props });
      await nextTick();
    };

    beforeEach(() => {
      window.gon = { current_user_id: 1 };
    });

    it('replaces the suggestion code block with the rendered suggestion', async () => {
      createComponent({
        noteHtml: `<div class="markdown-code-block"><pre class="code"><code class="js-render-suggestion">+newtest</code></pre></div>`,
      });
      await nextTick();

      const codeBlock = findSuggestionsContainer().element.querySelector('.markdown-code-block');

      expect(codeBlock.querySelector('pre')).toBeNull();
      expect(codeBlock.firstElementChild.classList).toContain('md-suggestion');
    });

    describe('when the add to batch button is clicked', () => {
      beforeEach(async () => {
        await createWithRenderedSuggestion();

        await wrapper.find('.js-add-to-batch-btn').trigger('click');
      });

      it('emits `add-to-batch`', () => {
        expect(wrapper.emitted('add-to-batch')).toEqual([[MOCK_DATA.suggestions[0].id]]);
      });
    });

    describe('when the remove from batch button is clicked', () => {
      beforeEach(async () => {
        await createWithRenderedSuggestion({
          batchSuggestionsInfo: [{ suggestionId: MOCK_DATA.suggestions[0].id }],
        });

        await wrapper.find('.js-remove-from-batch-btn').trigger('click');
      });

      it('emits `remove-from-batch`', () => {
        expect(wrapper.emitted('remove-from-batch')).toEqual([[MOCK_DATA.suggestions[0].id]]);
      });
    });

    it('renders no suggestion actions with hideActions', async () => {
      await createWithRenderedSuggestion({ hideActions: true });

      expect(wrapper.find('.md-suggestion').exists()).toBe(true);
      expect(wrapper.find('[data-testid="commit-with-custom-message-button"]').exists()).toBe(
        false,
      );
    });

    describe('when the apply suggestion button is clicked without a batch', () => {
      beforeEach(async () => {
        await createWithRenderedSuggestion();

        await wrapper.find('[data-testid="commit-with-custom-message-button"]').trigger('click');
      });

      it('emits `apply`', () => {
        expect(wrapper.emitted('apply')).toEqual([
          [
            {
              suggestionId: MOCK_DATA.suggestions[0].id,
              callback: expect.any(Function),
              flashContainer: wrapper.vm.$el,
              message: null,
            },
          ],
        ]);
      });
    });

    describe('when the apply suggestions button is clicked', () => {
      beforeEach(async () => {
        await createWithRenderedSuggestion({
          batchSuggestionsInfo: [
            { suggestionId: MOCK_DATA.suggestions[0].id },
            { suggestionId: 2 },
          ],
        });

        await wrapper.find('[data-testid="commit-with-custom-message-button"]').trigger('click');
      });

      it('emits `apply-batch`', () => {
        expect(wrapper.emitted('apply-batch')).toEqual([
          [{ message: null, flashContainer: wrapper.vm.$el }],
        ]);
      });
    });
  });

  describe('when the suggestions prop changes', () => {
    const findRenderedSuggestion = () =>
      findSuggestionsContainer().element.querySelector('.md-suggestion');

    beforeEach(async () => {
      window.gon = { current_user_id: 1 };
      createComponent({
        noteHtml: `<div class="suggestion"><div class="js-render-suggestion">+newtest</div></div>`,
      });
      await nextTick();
    });

    describe('when the new suggestions are equal', () => {
      let renderedSuggestion;

      beforeEach(async () => {
        renderedSuggestion = findRenderedSuggestion();

        await wrapper.setProps({ suggestions: cloneDeep(MOCK_DATA.suggestions) });
        await nextTick();
      });

      it('keeps the rendered suggestion', () => {
        expect(findRenderedSuggestion()).toBe(renderedSuggestion);
      });
    });

    describe('when the new suggestions differ', () => {
      let renderedSuggestion;

      beforeEach(async () => {
        renderedSuggestion = findRenderedSuggestion();

        await wrapper.setProps({
          suggestions: [{ ...MOCK_DATA.suggestions[0], appliable: false, applied: true }],
        });
        await nextTick();
      });

      it('renders the suggestion again', () => {
        expect(findRenderedSuggestion()).not.toBe(renderedSuggestion);
        expect(findRenderedSuggestion()).not.toBeNull();
      });
    });

    describe('when the suggestions array changes in place', () => {
      let renderedSuggestion;

      beforeEach(async () => {
        const suggestions = reactive(cloneDeep(MOCK_DATA.suggestions));
        createComponent({
          suggestions,
          noteHtml: `<div class="suggestion"><div class="js-render-suggestion">+newtest</div></div>`,
        });
        await nextTick();
        renderedSuggestion = findRenderedSuggestion();

        suggestions.push({ ...MOCK_DATA.suggestions[0], id: 2 });
        await nextTick();
      });

      it('renders the suggestion again', () => {
        expect(findRenderedSuggestion()).not.toBe(renderedSuggestion);
        expect(findRenderedSuggestion()).not.toBeNull();
      });
    });
  });

  describe('mounted', () => {
    it('renders a flash container', () => {
      expect(wrapper.find('.js-suggestions-flash').exists()).toBe(true);
    });

    it('renders a container for suggestions', () => {
      expect(findSuggestionsContainer().exists()).toBe(true);
    });

    it('renders suggestions', () => {
      expect(findSuggestionsContainer().text()).toContain('oldtest');
      expect(findSuggestionsContainer().text()).toContain('newtest');
    });
  });
});
