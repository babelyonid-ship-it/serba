import createRouter from 'ee/insights/insights_router';
import { useInsightsStore } from 'ee/insights/stores';
import { pinia } from '~/pinia/instance';

describe('insights router', () => {
  let router;
  let store;

  beforeEach(async () => {
    store = useInsightsStore(pinia);
    jest.spyOn(store, 'setActiveTab').mockImplementation(() => {});

    router = createRouter();
    await router.push('/initial');
  });

  describe('when route changed', () => {
    const route = 'route';

    beforeEach(async () => {
      await router.push(`/${route}`);
    });

    it('sets the activeTab', () => {
      expect(store.setActiveTab).toHaveBeenCalledWith(route);
    });
  });
});
