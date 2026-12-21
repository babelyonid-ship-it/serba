import * as getters from '~/sidebar/components/labels/labels_select_vue/store/getters';

describe('LabelsSelect Getters', () => {
  describe('dropdownButtonText', () => {
    describe.each`
      labelType    | dropdownButtonText | expected
      ${'default'} | ${''}              | ${'Label'}
      ${'custom'}  | ${'Custom label'}  | ${'Custom label'}
    `(
      'when state.labels has no selected labels and uses the $labelType dropdown button text',
      ({ labelType, dropdownButtonText, expected }) => {
        let state;

        beforeEach(() => {
          const labels = [{ id: 1 }, { id: 2 }, { id: 3 }, { id: 4 }];
          const selectedLabels = [];
          state = { labels, selectedLabels, dropdownButtonText };
        });

        it(`returns ${labelType} text`, () => {
          expect(getters.dropdownButtonText(state, {})).toBe(expected);
        });
      },
    );

    describe.each`
      dropdownVariant | isDropdownVariantSidebar | isDropdownVariantEmbedded
      ${'sidebar'}    | ${true}                  | ${false}
      ${'embedded'}   | ${false}                 | ${true}
    `(
      'when dropdown variant is $dropdownVariant',
      ({ isDropdownVariantSidebar, isDropdownVariantEmbedded }) => {
        describe('when state.labels has only 1 label', () => {
          let labels;

          beforeEach(() => {
            labels = [{ id: 1, title: 'Foobar', set: true }];
          });

          it('returns label title', () => {
            expect(
              getters.dropdownButtonText(
                { labels },
                { isDropdownVariantSidebar, isDropdownVariantEmbedded },
              ),
            ).toBe('Foobar');
          });
        });

        describe('when state.labels has more than 1 label', () => {
          let labels;

          beforeEach(() => {
            labels = [
              { id: 1, title: 'Foo', set: true },
              { id: 2, title: 'Bar', set: true },
            ];
          });

          it('returns first label title and remaining labels count', () => {
            expect(
              getters.dropdownButtonText(
                { labels },
                { isDropdownVariantSidebar, isDropdownVariantEmbedded },
              ),
            ).toBe('Foo +1 more');
          });
        });
      },
    );
  });

  describe('selectedLabelsList', () => {
    it('returns array of IDs of all labels within `state.selectedLabels`', () => {
      const selectedLabels = [{ id: 1 }, { id: 2 }, { id: 3 }, { id: 4 }];

      expect(getters.selectedLabelsList({ selectedLabels })).toEqual([1, 2, 3, 4]);
    });
  });

  describe('isDropdownVariantSidebar', () => {
    describe('when `state.variant` is "sidebar"', () => {
      it('returns `true`', () => {
        expect(getters.isDropdownVariantSidebar({ variant: 'sidebar' })).toBe(true);
      });
    });
  });

  describe('isDropdownVariantStandalone', () => {
    describe('when `state.variant` is "standalone"', () => {
      it('returns `true`', () => {
        expect(getters.isDropdownVariantStandalone({ variant: 'standalone' })).toBe(true);
      });
    });
  });
});
