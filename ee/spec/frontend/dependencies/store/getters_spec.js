import * as getters from 'ee/dependencies/store/getters';

describe('Dependencies getters', () => {
  describe('totals', () => {
    it('should return the total from pageInfo', () => {
      const state = {
        pageInfo: {
          total: 42,
        },
      };

      expect(getters.totals(state)).toBe(42);
    });

    describe('when total is not defined', () => {
      let state;

      beforeEach(() => {
        state = {
          pageInfo: {},
        };
      });

      it('should return 0', () => {
        expect(getters.totals(state)).toBe(0);
      });
    });
  });

  describe('componentNames', () => {
    it('should return the component names in searchFilterParameters', () => {
      const state = {
        searchFilterParameters: {
          component_names: ['git', 'lodash'],
        },
      };

      expect(getters.componentNames(state)).toEqual(['git', 'lodash']);
    });

    describe('when there are no component names', () => {
      let state;

      beforeEach(() => {
        state = {
          searchFilterParameters: {},
        };
      });

      it('should return an empty array', () => {
        expect(getters.componentNames(state)).toEqual([]);
      });
    });
  });
});
