import { GlDrawer } from '@gitlab/ui';
import { mount, shallowMount } from '@vue/test-utils';
import Vue, { nextTick } from 'vue';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import { mockTracking, unmockTracking } from 'helpers/tracking_helper';
import App from '~/whats_new/components/app.vue';
import { useWhatsNew } from '~/whats_new/store';

Vue.use(PiniaVuePlugin);

describe('App', () => {
  let wrapper;
  let pinia;
  let store;
  let trackingSpy;

  const updateHelpMenuUnreadBadge = jest.fn();

  const createWrapper = (options = {}) => {
    const { shallow = false, stateOverrides = {}, props = {} } = options;

    Object.assign(store, stateOverrides);

    const mountOptions = {
      global: { plugins: [pinia] },
      propsData: {
        versionDigest: 'version-digest',
        initialReadArticles: [1, 2],
        mostRecentReleaseItemsCount: 3,
        updateHelpMenuUnreadBadge,
        placement: 'profile_menu',
        ...props,
      },
      ...(!shallow && {
        attachTo: document.body,
      }),
    };

    wrapper = shallow ? shallowMount(App, mountOptions) : mount(App, mountOptions);
  };

  const setup = async (features, fetching) => {
    document.body.dataset.page = 'test-page';
    document.body.dataset.namespaceId = 'namespace-840';

    trackingSpy = mockTracking('_category_', null, jest.spyOn);

    createWrapper({
      stateOverrides: {
        open: true,
        features,
        fetching,
      },
    });

    await nextTick();
  };

  const getDrawer = () => wrapper.findComponent(GlDrawer);

  beforeEach(() => {
    pinia = createTestingPinia();
    store = useWhatsNew();
  });

  afterEach(() => {
    if (trackingSpy) {
      unmockTracking();
      trackingSpy = null;
    }
  });

  describe('drawer behavior', () => {
    describe('with features', () => {
      beforeEach(() => {
        setup(
          [{ name: 'Whats New Drawer', documentation_link: 'www.url.com', release: 3.11 }],
          false,
        );
      });

      const getBackdrop = () => wrapper.find('.whats-new-modal-backdrop');

      it('contains a drawer', () => {
        expect(getDrawer().exists()).toBe(true);
      });

      it('keeps the drawer header sticky', () => {
        expect(getDrawer().props('headerSticky')).toBe(true);
      });

      it('dispatches openDrawer and fires open_whats_new_drawer', () => {
        expect(store.openDrawer).toHaveBeenCalledWith('version-digest');
        expect(trackingSpy).toHaveBeenCalledWith(undefined, 'open_whats_new_drawer', {
          label: 'namespace_id',
          value: 'namespace-840',
          property: 'profile_menu',
        });
      });

      describe('when placement is help_menu', () => {
        beforeEach(() => {
          createWrapper({
            props: { placement: 'help_menu' },
            stateOverrides: { open: true, features: [], fetching: false },
          });
        });

        it('fires open_whats_new_drawer with property: help_menu', () => {
          expect(trackingSpy).toHaveBeenCalledWith(undefined, 'open_whats_new_drawer', {
            label: 'namespace_id',
            value: 'namespace-840',
            property: 'help_menu',
          });
        });
      });

      it('sets readArticles from initialReadArticles', () => {
        expect(store.setReadArticles).toHaveBeenCalledWith([1, 2]);
      });

      describe('when readArticles is updated', () => {
        beforeEach(async () => {
          store.readArticles = [1, 2, 3];

          await nextTick();
        });

        it('calls updateHelpMenuUnreadBadge', () => {
          expect(updateHelpMenuUnreadBadge).toHaveBeenCalledWith(0);
        });
      });

      it.each([
        ['drawer close event', () => getDrawer().vm.$emit('close')],
        ['backdrop click', () => getBackdrop().trigger('click')],
      ])('calls closeDrawer on %s', (_, trigger) => {
        trigger();
        expect(store.closeDrawer).toHaveBeenCalled();
      });

      it.each([true, false])('passes open property', async (openState) => {
        store.open = openState;

        await nextTick();

        expect(getDrawer().props('open')).toBe(openState);
      });

      describe('when provided via ajax', () => {
        it('renders features', () => {
          expect(store.fetchItems).toHaveBeenCalled();
          expect(wrapper.find('[data-testid="toggle-feature-name"]').text()).toBe(
            'Whats New Drawer',
          );
        });
      });
    });

    describe('focus', () => {
      it('takes focus after being opened', () => {
        setup([], false);
        expect(document.activeElement).not.toBe(getDrawer().element);
        getDrawer().vm.$emit('opened');
        expect(document.activeElement).toBe(getDrawer().element);
      });
    });

    describe('fetchInitialItems', () => {
      it('fetches up to 3 pages sequentially', async () => {
        document.body.dataset.page = 'test-page';
        document.body.dataset.namespaceId = 'namespace-840';

        let fetchCount = 0;
        store.fetchItems.mockImplementation(() => {
          fetchCount += 1;
          if (fetchCount < 3) {
            store.pageInfo = { nextPage: fetchCount + 1 };
          } else {
            store.pageInfo = { nextPage: null };
          }
          return Promise.resolve();
        });

        createWrapper({
          stateOverrides: {
            open: true,
            features: [],
            pageInfo: { nextPage: null },
          },
        });

        await nextTick();
        await nextTick();
        await nextTick();
        await nextTick();

        expect(store.fetchItems).toHaveBeenCalledTimes(3);
        expect(store.fetchItems).toHaveBeenNthCalledWith(1, {
          page: undefined,
          versionDigest: 'version-digest',
        });
        expect(store.fetchItems).toHaveBeenNthCalledWith(2, {
          page: 2,
          versionDigest: 'version-digest',
        });
        expect(store.fetchItems).toHaveBeenNthCalledWith(3, {
          page: 3,
          versionDigest: 'version-digest',
        });
      });

      describe('when there is no next page', () => {
        beforeEach(async () => {
          document.body.dataset.page = 'test-page';
          document.body.dataset.namespaceId = 'namespace-840';

          store.fetchItems.mockImplementation(() => {
            store.pageInfo = { nextPage: null };
            return Promise.resolve();
          });

          createWrapper({
            stateOverrides: {
              open: true,
              features: [],
              pageInfo: { nextPage: null },
            },
          });

          await nextTick();
          await nextTick();
        });

        it('stops fetching', () => {
          expect(store.fetchItems).toHaveBeenCalledTimes(1);
        });
      });
    });

    describe('handleLoadMore', () => {
      describe('when nextPage exists', () => {
        beforeEach(async () => {
          document.body.dataset.page = 'test-page';
          document.body.dataset.namespaceId = 'namespace-840';

          createWrapper({
            stateOverrides: {
              open: true,
              features: [{ name: 'Feature', documentation_link: 'www.url.com', release: 3.11 }],
              pageInfo: { nextPage: 2 },
            },
          });

          await nextTick();

          store.fetchItems.mockClear();

          wrapper.findComponent({ name: 'OtherUpdates' }).vm.$emit('load-more');
        });

        it('fetches next page', () => {
          expect(store.fetchItems).toHaveBeenCalledWith({
            page: 2,
            versionDigest: 'version-digest',
          });
        });
      });

      describe('when nextPage is null', () => {
        beforeEach(async () => {
          document.body.dataset.page = 'test-page';
          document.body.dataset.namespaceId = 'namespace-840';

          createWrapper({
            stateOverrides: {
              open: true,
              features: [{ name: 'Feature', documentation_link: 'www.url.com', release: 3.11 }],
              pageInfo: { nextPage: null },
            },
          });

          await nextTick();

          store.fetchItems.mockClear();

          wrapper.findComponent({ name: 'OtherUpdates' }).vm.$emit('load-more');
        });

        it('does not fetch', () => {
          expect(store.fetchItems).not.toHaveBeenCalled();
        });
      });
    });
  });
});
