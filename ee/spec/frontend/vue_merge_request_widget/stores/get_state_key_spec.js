import getStateKey from 'ee/vue_merge_request_widget/stores/get_state_key';

describe('EE getStateKey', () => {
  describe('when isGeoSecondaryNode is true', () => {
    let bound;

    beforeEach(() => {
      bound = getStateKey.bind({ isGeoSecondaryNode: true });
    });

    it('returns geoSecondaryNode', () => {
      expect(bound()).toBe('geoSecondaryNode');
    });
  });

  describe('when isGeoSecondaryNode is false', () => {
    let bound;

    beforeEach(() => {
      bound = getStateKey.bind({
        isGeoSecondaryNode: false,
        commitsCount: 2,
        mergeabilityChecks: [],
      });
    });

    it('delegates to the CE getStateKey', () => {
      expect(bound()).toBe('readyToMerge');
    });
  });
});
