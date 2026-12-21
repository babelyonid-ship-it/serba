import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SuggestionDiffRow from '~/vue_shared/components/markdown/suggestion_diff_row.vue';

const oldLine = {
  can_receive_suggestion: false,
  line_code: null,
  meta_data: null,
  new_line: null,
  old_line: 5,
  rich_text: 'oldrichtext',
  text: 'oldplaintext',
  type: 'old',
};

const newLine = {
  can_receive_suggestion: false,
  line_code: null,
  meta_data: null,
  new_line: 6,
  old_line: null,
  rich_text: 'newrichtext',
  text: 'newplaintext',
  type: 'new',
};

describe('SuggestionDiffRow', () => {
  let wrapper;

  const factory = (options = {}) => {
    wrapper = shallowMountExtended(SuggestionDiffRow, {
      ...options,
    });
  };

  const findOldLineWrapper = () => wrapper.find('.old_line');
  const findNewLineWrapper = () => wrapper.find('.new_line');
  const findSuggestionContent = () => wrapper.findByTestId('suggestion-diff-content');

  describe('renders correctly', () => {
    it('renders the correct base suggestion markup', () => {
      factory({
        propsData: {
          line: oldLine,
        },
      });

      expect(findSuggestionContent().attributes('data-testid')).toBe('suggestion-diff-content');
      expect(findSuggestionContent().classes().sort()).toStrictEqual(['line_content', 'old']);

      expect(findSuggestionContent().html()).toMatchInlineSnapshot(`
<span
  class="line"
>
  oldrichtext
</span>
`);
    });

    it('has the right classes on the wrapper', () => {
      factory({
        propsData: {
          line: oldLine,
        },
      });

      expect(wrapper.classes()).toContain('line_holder');
      expect(findSuggestionContent().find('span').classes()).toContain('line');
    });

    describe('when rich text is available', () => {
      beforeEach(() => {
        factory({
          propsData: {
            line: newLine,
          },
        });
      });

      it('renders the rich text', () => {
        expect(wrapper.find('td.line_content').text()).toEqual('newrichtext');
      });
    });

    describe('when plain text is available but rich text is not', () => {
      beforeEach(() => {
        factory({
          propsData: {
            line: {
              ...newLine,
              rich_text: undefined,
            },
          },
        });
      });

      it('renders the plain text', () => {
        expect(wrapper.find('td.line_content').text()).toEqual('newplaintext');
      });
    });

    describe('when the line has no plain or rich texts', () => {
      beforeEach(() => {
        factory({
          propsData: {
            line: {
              ...newLine,
              text: undefined,
              rich_text: undefined,
            },
          },
        });
      });

      it('switches to table-cell display', () => {
        const lineContent = wrapper.find('td.line_content');

        expect(lineContent.classes()).toContain('!gl-table-cell');
        expect(lineContent.text()).toEqual('');
      });
    });

    it('does not switch to table-cell display if it has either plain or rich texts', () => {
      let lineContent;

      factory({
        propsData: {
          line: {
            ...newLine,
            text: undefined,
          },
        },
      });

      lineContent = wrapper.find('td.line_content');
      expect(lineContent.classes()).not.toContain('!gl-table-cell');

      factory({
        propsData: {
          line: {
            ...newLine,
            rich_text: undefined,
          },
        },
      });

      lineContent = wrapper.find('td.line_content');
      expect(lineContent.classes()).not.toContain('!gl-table-cell');
    });
  });

  describe('when passed line has type old', () => {
    beforeEach(() => {
      factory({
        propsData: {
          line: oldLine,
        },
      });
    });

    it('has old class', () => {
      expect(wrapper.find('td').classes()).toContain('old');
    });

    it('has old line number rendered', () => {
      expect(findOldLineWrapper().text()).toBe('5');
    });

    it('has no new line number rendered', () => {
      expect(findNewLineWrapper().text()).toBe('');
    });
  });

  describe('when passed line has type new', () => {
    beforeEach(() => {
      factory({
        propsData: {
          line: newLine,
        },
      });
    });

    it('has new class', () => {
      expect(wrapper.find('td').classes()).toContain('new');
    });

    it('has no old line number rendered', () => {
      expect(findOldLineWrapper().text()).toBe('');
    });

    it('has no new line number rendered', () => {
      expect(findNewLineWrapper().text()).toBe('6');
    });
  });
});
