import { getDashboardsListFields } from 'ee/explore/analytics_dashboards/components/dashboards_list/utils';

describe('dashboards list utils', () => {
  describe('getDashboardsListFields', () => {
    const keys = () => getDashboardsListFields().map(({ key }) => key);

    describe('when customDashboardStorage is enabled', () => {
      beforeEach(() => {
        gon.features = { customDashboardStorage: true };
      });

      it('includes the last edited column', () => {
        expect(keys()).toEqual(['name', 'author', 'updatedAt', 'actions']);
      });
    });

    describe.each([{ customDashboardStorage: false }, {}, undefined])(
      'when gon.features is %o',
      (features) => {
        beforeEach(() => {
          gon.features = features;
        });

        it('omits the last edited column', () => {
          expect(keys()).toEqual(['name', 'author', 'actions']);
        });
      },
    );
  });
});
