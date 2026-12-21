import {
  buffer,
  capture,
  tableCellAsTaskTableItem,
} from '~/content_editor/services/serialization_helpers';
import { builders } from '../serialization_utils';

const { paragraph, tableCell, taskList, taskItem } = builders;

describe('tableCellAsTaskTableItem', () => {
  describe('when cell has multiple children', () => {
    let cell;

    beforeEach(() => {
      cell = tableCell(taskList(taskItem(paragraph())), paragraph());
    });

    it('returns null', () => {
      expect(tableCellAsTaskTableItem(cell)).toBeNull();
    });
  });

  describe('when the only child is not a taskList', () => {
    let cell;

    beforeEach(() => {
      cell = tableCell(paragraph());
    });

    it('returns null', () => {
      expect(tableCellAsTaskTableItem(cell)).toBeNull();
    });
  });

  describe('when the task item contains only an empty paragraph', () => {
    let cell;

    beforeEach(() => {
      cell = tableCell(taskList(taskItem(paragraph())));
    });

    it('returns the task item', () => {
      expect(tableCellAsTaskTableItem(cell)).toBe(cell.child(0).child(0));
    });
  });

  describe('when the task item has non-empty content', () => {
    let cell;

    beforeEach(() => {
      cell = tableCell(taskList(taskItem(paragraph('some text'))));
    });

    it('returns null', () => {
      expect(tableCellAsTaskTableItem(cell)).toBeNull();
    });
  });

  describe('when the task item has multiple children', () => {
    let cell;

    beforeEach(() => {
      cell = tableCell(taskList(taskItem(paragraph(), paragraph())));
    });

    it('returns null', () => {
      expect(tableCellAsTaskTableItem(cell)).toBeNull();
    });
  });
});

const write = (state, text) => {
  state.out += text;
  state.last = text;
};

describe('capture', () => {
  it('gives the action only the tail of the output', () => {
    const state = { out: 'earlier output\n> ', last: '> ' };
    let seen;

    capture(state, () => {
      seen = state.out;
    });

    expect(seen).toBe('> ');
  });

  it('appends what the action wrote and returns it', () => {
    const state = { out: 'earlier output\n> ', last: '> ' };

    expect(capture(state, () => write(state, 'more'))).toBe('more');
    expect(state).toEqual({ out: 'earlier output\n> more', last: 'more' });
  });
});

describe('buffer', () => {
  it('returns what the action wrote and restores the output', () => {
    const state = { out: 'earlier output\n> ', last: '> ' };

    expect(buffer(state, () => write(state, 'more\n'))).toBe('more\n');
    expect(state).toEqual({ out: 'earlier output\n> ', last: '> ' });
  });
});
