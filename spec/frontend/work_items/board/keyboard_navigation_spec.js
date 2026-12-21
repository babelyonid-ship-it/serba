import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import {
  BOARD_CARD_LINK_CLASS,
  BOARD_CARD_LIST_CLASS,
  BOARD_COLUMN_BODY_CLASS,
} from '~/work_items/board/constants';
import {
  FOCUS_NEXT,
  FOCUS_PREVIOUS,
  focusCardInColumn,
  focusCardInRow,
  focusColumnOfCard,
  focusFirstCardInColumn,
  focusLastCardInColumn,
} from '~/work_items/board/keyboard_navigation';

const cards = (column, count) =>
  Array.from(
    { length: count },
    (_, index) =>
      `<li><a class="${BOARD_CARD_LINK_CLASS}" href="#" data-testid="card-${column}-${index}">${column} ${index}</a></li>`,
  ).join('');

// A has 3 cards, B is empty, C has 5, a collapsed column renders no list, D has 1.
const fixture = `
  <div class="${BOARD_COLUMN_BODY_CLASS}" tabindex="-1" data-testid="column-A">
    <ul class="${BOARD_CARD_LIST_CLASS}">${cards('A', 3)}</ul>
  </div>
  <ul class="${BOARD_CARD_LIST_CLASS}"><li data-testid="empty-state">No items</li></ul>
  <ul class="${BOARD_CARD_LIST_CLASS}">${cards('C', 5)}</ul>
  <div data-testid="collapsed-column"></div>
  <ul class="${BOARD_CARD_LIST_CLASS}">${cards('D', 1)}</ul>
`;

describe('board keyboard navigation', () => {
  const findCard = (column, index) =>
    document.querySelector(`[data-testid="card-${column}-${index}"]`);

  const focusCard = (column, index) => {
    const card = findCard(column, index);
    card.focus();
    return card;
  };

  beforeEach(() => {
    setHTMLFixture(fixture);
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  describe('focusCardInColumn', () => {
    describe('when moving down', () => {
      beforeEach(() => {
        focusCardInColumn(focusCard('A', 0), FOCUS_NEXT);
      });

      it('focuses the next card', () => {
        expect(document.activeElement).toBe(findCard('A', 1));
      });
    });

    describe('when moving up', () => {
      beforeEach(() => {
        focusCardInColumn(focusCard('A', 2), FOCUS_PREVIOUS);
      });

      it('focuses the previous card', () => {
        expect(document.activeElement).toBe(findCard('A', 1));
      });
    });

    describe('when moving up from the first card', () => {
      beforeEach(() => {
        focusCardInColumn(focusCard('A', 0), FOCUS_PREVIOUS);
      });

      it('keeps focus on the first card', () => {
        expect(document.activeElement).toBe(findCard('A', 0));
      });
    });

    describe('when moving down from the last card', () => {
      beforeEach(() => {
        focusCardInColumn(focusCard('C', 4), FOCUS_NEXT);
      });

      it('keeps focus on the last card', () => {
        expect(document.activeElement).toBe(findCard('C', 4));
      });
    });

    it('does not move into another column', () => {
      focusCardInColumn(focusCard('A', 2), FOCUS_NEXT);

      expect(document.activeElement).toBe(findCard('A', 2));
    });
  });

  describe('focusFirstCardInColumn', () => {
    it('focuses the first card in the column', () => {
      focusFirstCardInColumn(focusCard('C', 3));

      expect(document.activeElement).toBe(findCard('C', 0));
    });
  });

  describe('focusLastCardInColumn', () => {
    it('focuses the last card in the column', () => {
      focusLastCardInColumn(focusCard('C', 1));

      expect(document.activeElement).toBe(findCard('C', 4));
    });
  });

  describe('focusColumnOfCard', () => {
    it('focuses the column body the card is in', () => {
      focusColumnOfCard(focusCard('A', 2));

      expect(document.activeElement).toBe(document.querySelector('[data-testid="column-A"]'));
    });
  });

  describe('focusCardInRow', () => {
    it('focuses the card at the same index in the next column with cards', () => {
      focusCardInRow(focusCard('A', 1), FOCUS_NEXT);

      expect(document.activeElement).toBe(findCard('C', 1));
    });

    it('skips a column with no cards', () => {
      focusCardInRow(focusCard('C', 0), FOCUS_PREVIOUS);

      expect(document.activeElement).toBe(findCard('A', 0));
    });

    it('skips a collapsed column that renders no list', () => {
      focusCardInRow(focusCard('C', 0), FOCUS_NEXT);

      expect(document.activeElement).toBe(findCard('D', 0));
    });

    describe.each`
      direction  | delta             | expected
      ${'right'} | ${FOCUS_NEXT}     | ${['D', 0]}
      ${'left'}  | ${FOCUS_PREVIOUS} | ${['A', 2]}
    `('when the column to the $direction is shorter', ({ delta, expected }) => {
      beforeEach(() => {
        focusCardInRow(focusCard('C', 4), delta);
      });

      it('focuses the last card', () => {
        expect(document.activeElement).toBe(findCard(...expected));
      });
    });

    describe.each`
      direction  | column | delta
      ${'left'}  | ${'A'} | ${FOCUS_PREVIOUS}
      ${'right'} | ${'D'} | ${FOCUS_NEXT}
    `('when there is no column to the $direction', ({ column, delta }) => {
      beforeEach(() => {
        focusCardInRow(focusCard(column, 0), delta);
      });

      it('keeps focus', () => {
        expect(document.activeElement).toBe(findCard(column, 0));
      });
    });
  });
});
