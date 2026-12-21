import htmlMergeRequestList from 'test_fixtures_static/merge_request_list.html';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import FilteredSearchSpecHelper from 'helpers/filtered_search_spec_helper';
import DropdownUtils from '~/filtered_search/dropdown_utils';
import FilteredSearchDropdownManager from '~/filtered_search/filtered_search_dropdown_manager';
import IssuableFilteredSearchTokenKeys from '~/filtered_search/issuable_filtered_search_token_keys';

describe('Dropdown Utils', () => {
  describe('getEscapedText', () => {
    describe('when the text has no space', () => {
      let escaped;

      beforeEach(() => {
        escaped = DropdownUtils.getEscapedText('textWithoutSpace');
      });

      it('should return same word', () => {
        expect(escaped).toBe('textWithoutSpace');
      });
    });

    it('should escape with double quotes', () => {
      let escaped = DropdownUtils.getEscapedText('text with space');

      expect(escaped).toBe('"text with space"');

      escaped = DropdownUtils.getEscapedText("won't fix");

      expect(escaped).toBe('"won\'t fix"');
    });

    it('should escape with single quotes', () => {
      const escaped = DropdownUtils.getEscapedText('won"t fix');

      expect(escaped).toBe("'won\"t fix'");
    });

    it('should escape with single quotes by default', () => {
      const escaped = DropdownUtils.getEscapedText('won"t\' fix');

      expect(escaped).toBe("'won\"t' fix'");
    });
  });

  describe('filterWithSymbol', () => {
    let input;
    const item = {
      title: '@root',
    };

    beforeEach(() => {
      setHTMLFixture(`
        <input type="text" id="test" />
      `);

      input = document.getElementById('test');
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('should filter without symbol', () => {
      input.value = 'roo';

      const updatedItem = DropdownUtils.filterWithSymbol('@', input, item);

      expect(updatedItem.droplab_hidden).toBe(false);
    });

    it('should filter with symbol', () => {
      input.value = '@roo';

      const updatedItem = DropdownUtils.filterWithSymbol('@', input, item);

      expect(updatedItem.droplab_hidden).toBe(false);
    });

    describe('filters multiple word title', () => {
      const multipleWordItem = {
        title: 'Community Contributions',
      };

      it('should filter with double quote', () => {
        input.value = '"';

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with double quote and symbol', () => {
        input.value = '~"';

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with double quote and multiple words', () => {
        input.value = '"community con';

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with double quote, symbol and multiple words', () => {
        input.value = '~"community con';

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with single quote', () => {
        input.value = "'";

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with single quote and symbol', () => {
        input.value = "~'";

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with single quote and multiple words', () => {
        input.value = "'community con";

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });

      it('should filter with single quote, symbol and multiple words', () => {
        input.value = "~'community con";

        const updatedItem = DropdownUtils.filterWithSymbol('~', input, multipleWordItem);

        expect(updatedItem.droplab_hidden).toBe(false);
      });
    });
  });

  describe('filterHint', () => {
    let input;
    let allowedKeys;

    beforeEach(() => {
      setHTMLFixture(`
        <ul class="tokens-container">
          <li class="input-token">
            <input class="filtered-search" type="text" id="test" />
          </li>
        </ul>
      `);

      input = document.getElementById('test');
      allowedKeys = IssuableFilteredSearchTokenKeys.getKeys();
    });

    function config() {
      return {
        input,
        allowedKeys,
      };
    }

    it('should filter', () => {
      input.value = 'l';
      let updatedItem = DropdownUtils.filterHint(config(), {
        hint: 'label',
      });

      expect(updatedItem.droplab_hidden).toBe(false);

      input.value = 'o';
      updatedItem = DropdownUtils.filterHint(config(), {
        hint: 'label',
      });

      expect(updatedItem.droplab_hidden).toBe(true);
    });

    describe('when item has no hint', () => {
      let updatedItem;

      beforeEach(() => {
        updatedItem = DropdownUtils.filterHint(config(), {}, '');
      });

      it('should return droplab_hidden false', () => {
        expect(updatedItem.droplab_hidden).toBe(false);
      });
    });

    it('should allow multiple if item.type is array', () => {
      input.value = 'label:~first la';
      const updatedItem = DropdownUtils.filterHint(config(), {
        hint: 'label',
        type: 'array',
      });

      expect(updatedItem.droplab_hidden).toBe(false);
    });

    it('should prevent multiple if item.type is not array', () => {
      input.value = 'milestone:~first mile';
      let updatedItem = DropdownUtils.filterHint(config(), {
        hint: 'milestone',
      });

      expect(updatedItem.droplab_hidden).toBe(true);

      updatedItem = DropdownUtils.filterHint(config(), {
        hint: 'milestone',
        type: 'string',
      });

      expect(updatedItem.droplab_hidden).toBe(true);
    });
  });

  describe('setDataValueIfSelected', () => {
    beforeEach(() => {
      jest.spyOn(FilteredSearchDropdownManager, 'addWordToInput').mockImplementation(() => {});
    });

    describe('when dataValue exists', () => {
      let selected;

      beforeEach(() => {
        selected = {
          getAttribute: () => 'value',
          hasAttribute: () => false,
        };
      });

      it('calls addWordToInput', () => {
        DropdownUtils.setDataValueIfSelected(null, '=', selected);

        expect(FilteredSearchDropdownManager.addWordToInput.mock.calls).toHaveLength(1);
      });

      it('returns true', () => {
        const result = DropdownUtils.setDataValueIfSelected(null, '=', selected);
        const result2 = DropdownUtils.setDataValueIfSelected(null, '!=', selected);

        expect(result).toBe(true);
        expect(result2).toBe(true);
      });
    });

    describe('when dataValue does not exist', () => {
      let selected;

      beforeEach(() => {
        selected = {
          getAttribute: () => null,
        };
      });

      it('returns false', () => {
        const result = DropdownUtils.setDataValueIfSelected(null, '=', selected);
        const result2 = DropdownUtils.setDataValueIfSelected(null, '!=', selected);

        expect(result).toBe(false);
        expect(result2).toBe(false);
      });
    });
  });

  describe('getInputSelectionPosition', () => {
    describe('word with trailing spaces', () => {
      const value = 'label:none ';

      describe('when cursor is at the trailing space', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 11,
            value,
          });
        });

        it('should return selectionStart', () => {
          const { left, right } = position;

          expect(left).toBe(11);
          expect(right).toBe(11);
        });
      });

      describe('when cursor is at the start of input', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 0,
            value,
          });
        });

        it('should return input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(10);
        });
      });

      describe('when cursor is at the middle of input', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 7,
            value,
          });
        });

        it('should return input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(10);
        });
      });

      describe('when cursor is at the end of input', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 10,
            value,
          });
        });

        it('should return input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(10);
        });
      });
    });

    describe('multiple words', () => {
      const value = 'label:~"Community Contribution"';

      describe('when cursor is after the first word', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 17,
            value,
          });
        });

        it('should return input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(31);
        });
      });

      describe('when cursor is before the second word', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 18,
            value,
          });
        });

        it('should return input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(31);
        });
      });
    });

    describe('incomplete multiple words', () => {
      const value = 'label:~"Community Contribution';

      describe('when cursor is at the start of input', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 0,
            value,
          });
        });

        it('should return entire input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(30);
        });
      });

      describe('when cursor is at the end of input', () => {
        let position;

        beforeEach(() => {
          position = DropdownUtils.getInputSelectionPosition({
            selectionStart: 30,
            value,
          });
        });

        it('should return entire input', () => {
          const { left, right } = position;

          expect(left).toBe(0);
          expect(right).toBe(30);
        });
      });
    });
  });

  describe('getSearchQuery', () => {
    let authorToken;

    beforeEach(() => {
      setHTMLFixture(htmlMergeRequestList);

      authorToken = FilteredSearchSpecHelper.createFilterVisualToken('author', '=', '@user');
      const searchTermToken = FilteredSearchSpecHelper.createSearchVisualToken('search term');

      const tokensContainer = document.querySelector('.tokens-container');
      tokensContainer.appendChild(searchTermToken);
      tokensContainer.appendChild(authorToken);
    });

    it('uses original value if present', () => {
      const originalValue = 'original dance';
      const valueContainer = authorToken.querySelector('.value-container');
      valueContainer.dataset.originalValue = originalValue;

      const searchQuery = DropdownUtils.getSearchQuery();

      expect(searchQuery).toBe(' search term author:=original dance');
    });
  });
});
