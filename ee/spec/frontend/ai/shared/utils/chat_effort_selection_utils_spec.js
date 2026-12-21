import { getStorageValue, saveStorageValue } from '~/lib/utils/local_storage';
import { DUO_AGENTIC_CHAT_EFFORT_BY_MODEL_KEY, EFFORT_DEFAULT } from 'ee/ai/constants';
import {
  getSavedEffort,
  saveEffort,
  resolveEffort,
  effortLabel,
} from 'ee/ai/shared/utils/chat_effort_selection_utils';

jest.mock('~/lib/utils/local_storage', () => ({
  getStorageValue: jest.fn(),
  saveStorageValue: jest.fn(),
}));

describe('chat_effort_selection_utils', () => {
  const MODEL_REF = 'claude_sonnet_5_5';
  const MODEL = { ref: MODEL_REF, effortLevels: ['low', 'medium', 'high', 'max'] };

  afterEach(() => {
    jest.resetAllMocks();
  });

  describe('getSavedEffort', () => {
    it('returns the level stored for the model ref', () => {
      getStorageValue.mockReturnValueOnce({ exists: true, value: { [MODEL_REF]: 'high' } });

      expect(getSavedEffort(MODEL_REF)).toBe('high');
      expect(getStorageValue).toHaveBeenCalledWith(DUO_AGENTIC_CHAT_EFFORT_BY_MODEL_KEY);
    });

    describe('when nothing is stored for the model', () => {
      beforeEach(() => {
        getStorageValue.mockReturnValueOnce({ exists: true, value: { other_model: 'low' } });
      });

      it('returns null', () => {
        expect(getSavedEffort(MODEL_REF)).toBeNull();
      });
    });

    describe('when nothing is stored at all', () => {
      beforeEach(() => {
        getStorageValue.mockReturnValueOnce({ exists: false });
      });

      it('returns null', () => {
        expect(getSavedEffort(MODEL_REF)).toBeNull();
      });
    });

    describe('when storage throws', () => {
      beforeEach(() => {
        getStorageValue.mockImplementationOnce(() => {
          throw new Error('blocked');
        });
      });

      it('returns null', () => {
        expect(getSavedEffort(MODEL_REF)).toBeNull();
      });
    });
  });

  describe('saveEffort', () => {
    it('merges the level into the stored map and returns true', () => {
      getStorageValue.mockReturnValueOnce({ exists: true, value: { other_model: 'low' } });

      expect(saveEffort(MODEL_REF, 'medium')).toBe(true);
      expect(saveStorageValue).toHaveBeenCalledWith(DUO_AGENTIC_CHAT_EFFORT_BY_MODEL_KEY, {
        other_model: 'low',
        [MODEL_REF]: 'medium',
      });
    });

    describe('when the level is default', () => {
      beforeEach(() => {
        getStorageValue.mockReturnValueOnce({
          exists: true,
          value: { other_model: 'low', [MODEL_REF]: 'high' },
        });
      });

      it('drops the entry', () => {
        saveEffort(MODEL_REF, EFFORT_DEFAULT);

        expect(saveStorageValue).toHaveBeenCalledWith(DUO_AGENTIC_CHAT_EFFORT_BY_MODEL_KEY, {
          other_model: 'low',
        });
      });
    });

    describe('when storage throws', () => {
      beforeEach(() => {
        getStorageValue.mockReturnValueOnce({ exists: false });
        saveStorageValue.mockImplementationOnce(() => {
          throw new Error('full');
        });
      });

      it('returns false', () => {
        expect(saveEffort(MODEL_REF, 'low')).toBe(false);
      });
    });
  });

  describe('resolveEffort', () => {
    let model;
    let savedLevel;

    describe('when the model lists the saved level', () => {
      beforeEach(() => {
        model = MODEL;
        savedLevel = 'high';
      });

      it('returns the saved level', () => {
        expect(resolveEffort({ model, savedLevel })).toBe('high');
      });
    });

    describe('when the saved level is not in the model list', () => {
      beforeEach(() => {
        model = MODEL;
        savedLevel = 'xhigh';
      });

      it('returns default', () => {
        expect(resolveEffort({ model, savedLevel })).toBe(EFFORT_DEFAULT);
      });
    });

    describe('when the model has no levels', () => {
      beforeEach(() => {
        model = { ref: MODEL_REF, effortLevels: [] };
        savedLevel = 'low';
      });

      it('returns default', () => {
        expect(resolveEffort({ model, savedLevel })).toBe(EFFORT_DEFAULT);
      });
    });

    it('returns default without a saved level', () => {
      expect(resolveEffort({ model: MODEL, savedLevel: null })).toBe(EFFORT_DEFAULT);
    });

    it('returns default without a model', () => {
      expect(resolveEffort({ model: null, savedLevel: 'low' })).toBe(EFFORT_DEFAULT);
    });
  });

  describe('effortLabel', () => {
    it.each([
      [EFFORT_DEFAULT, 'Default'],
      ['minimal', 'Minimal'],
      ['low', 'Low'],
      ['medium', 'Medium'],
      ['high', 'High'],
      ['xhigh', 'XHigh'],
      ['max', 'Max'],
    ])('labels %s as %s', (level, label) => {
      expect(effortLabel(level)).toBe(label);
    });

    it('falls back to the raw value for an unknown level', () => {
      expect(effortLabel('turbo')).toBe('turbo');
    });
  });
});
