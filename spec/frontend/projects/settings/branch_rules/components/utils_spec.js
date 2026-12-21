import { findSelectedOptionValueByLabel } from '~/projects/settings/branch_rules/components/utils';

describe('utils', () => {
  describe('findSelectedOptionValueByLabel', () => {
    const options = [
      { label: 'Option 1', value: 'value1' },
      { label: 'Option 2', value: 'value2' },
      { label: 'Option 3', value: 'value3' },
    ];

    describe('when option with matching value is found', () => {
      it('returns the value', () => {
        expect(findSelectedOptionValueByLabel(options, 'Option 2')).toBe('value2');
      });
    });

    describe('when no option with matching value is found', () => {
      it('returns first option value', () => {
        expect(findSelectedOptionValueByLabel(options, 'non-existent-label')).toBe('value1');
      });
    });

    describe('when options array is empty', () => {
      let emptyOptions;

      beforeEach(() => {
        emptyOptions = [];
      });

      it('returns undefined', () => {
        expect(findSelectedOptionValueByLabel(emptyOptions, 'value1')).toBeUndefined();
      });
    });
  });
});
