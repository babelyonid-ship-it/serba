import { GlFilteredSearch, GlLink, GlPagination, GlSorting, GlSprintf } from '@gitlab/ui';
import { createTestingPinia } from '@pinia/testing';
import MockAdapter from 'axios-mock-adapter';
import Vue, { nextTick } from 'vue';
import { PiniaVuePlugin } from 'pinia';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import AccessTokens from '~/vue_shared/access_tokens/components/access_tokens.vue';
import AccessTokenForm from '~/vue_shared/access_tokens/components/access_token_form.vue';
import UserAvatar from '~/vue_shared/access_tokens/components/user_avatar.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import { useAccessTokens } from '~/vue_shared/access_tokens/stores/access_tokens';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { DEFAULT_FILTER, DEFAULT_SORT } from '~/access_tokens/constants';
import TokenAccessTable from '~/vue_shared/access_tokens/components/access_token_table.vue';
import axios from '~/lib/utils/axios_utils';

jest.mock('~/lib/utils/scroll_utils');

Vue.use(PiniaVuePlugin);

describe('AccessTokens', () => {
  let wrapper;

  const pinia = createTestingPinia();
  const store = useAccessTokens();
  const tokens = [{ name: 'A' }, { name: 'B' }];
  let $router;

  const accessTokenCreate =
    'http://localhost/api/v4/groups/1/service_accounts/:id/personal_access_tokens/';
  const accessTokenRevoke =
    'http://localhost/api/v4/groups/2/service_accounts/:id/personal_access_tokens/';
  const accessTokenRotate =
    'http://localhost/api/v4/groups/3/service_accounts/:id/personal_access_tokens/';
  const accessTokenShow =
    'http://localhost/api/v4/groups/4/service_accounts/:id/personal_access_token';
  const id = 235;

  const createComponent = ({
    tokenName,
    tokenDescription,
    tokenScopes,
    showAvatar = false,
    query = {},
    piniaInstance = pinia,
    tokenType,
  } = {}) => {
    $router = {
      currentRoute: { query },
      push: jest.fn(),
      replace: jest.fn(),
    };
    wrapper = shallowMountExtended(AccessTokens, {
      global: { plugins: [piniaInstance] },
      provide: {
        accessTokenCreate,
        accessTokenRevoke,
        accessTokenRotate,
        accessTokenShow,
      },
      propsData: { id, tokenName, tokenDescription, tokenScopes, showAvatar, tokenType },
      mocks: {
        $router,
      },
      stubs: { CrudComponent, GlSprintf },
    });
  };

  beforeEach(() => {
    store.showCreateForm = false;
    store.filters = [];
    store.page = 1;
    store.perPage = 20;
    store.total = 0;
  });

  const findCreateTokenButton = () => wrapper.findComponentByTestId('add-new-token-button');
  const findCreateTokenForm = () => wrapper.findComponent(AccessTokenForm);
  const findFilteredSearch = () => wrapper.findComponent(GlFilteredSearch);
  const findPagination = () => wrapper.findComponent(GlPagination);
  const findSorting = () => wrapper.findComponent(GlSorting);
  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findPageHeading = () => wrapper.findComponent(PageHeading);
  const findUserAvatar = () => wrapper.findComponent(UserAvatar);
  const findTokenAccessTable = () => wrapper.findComponent(TokenAccessTable);

  describe('when it is rendered', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('fetches tokens', () => {
      expect($router.replace).toHaveBeenCalledWith({ query: { page: 1, sort: 'expires_asc' } });
      expect(store.setup).toHaveBeenCalledWith({
        filters: DEFAULT_FILTER,
        id: 235,
        page: 1,
        showCreateForm: false,
        showCreateFormInline: true,
        sorting: DEFAULT_SORT,
        urlCreate: 'http://localhost/api/v4/groups/1/service_accounts/:id/personal_access_tokens/',
        urlRevoke: 'http://localhost/api/v4/groups/2/service_accounts/:id/personal_access_tokens/',
        urlRotate: 'http://localhost/api/v4/groups/3/service_accounts/:id/personal_access_tokens/',
        urlShow: 'http://localhost/api/v4/groups/4/service_accounts/:id/personal_access_token',
      });
      expect(store.fetchTokens).toHaveBeenCalledTimes(1);
    });
  });

  describe('when token name, description or scopes are provided', () => {
    it('shows the token creation form', async () => {
      createComponent({
        tokenName: 'My token',
        tokenDescription: 'My description',
        tokenScopes: ['api', 'sudo'],
      });
      waitForPromises();

      expect(store.setup).toHaveBeenCalledWith(expect.objectContaining({ showCreateForm: true }));
      store.showCreateForm = true;
      await nextTick();

      expect(findCreateTokenForm().props()).toMatchObject({
        name: 'My token',
        description: 'My description',
        scopes: ['api', 'sudo'],
      });
    });
  });

  describe('user avatar', () => {
    it('hides the user avatar', () => {
      createComponent();

      expect(findUserAvatar().exists()).toBe(false);
    });

    it('shows the user avatar', () => {
      createComponent({ showAvatar: true });

      expect(findUserAvatar().exists()).toBe(true);
    });
  });

  describe('when clicking on the generate token button', () => {
    it('clears the current token', () => {
      createComponent();
      expect(store.setToken).toHaveBeenCalledTimes(0);
      findCreateTokenButton().vm.$emit('click');

      expect(store.setToken).toHaveBeenCalledWith(null);
    });

    it('shows the token creation form', async () => {
      createComponent();
      expect(findCreateTokenForm().exists()).toBe(false);
      findCreateTokenButton().vm.$emit('click');

      expect(store.setShowCreateForm).toHaveBeenCalledWith(true);
      store.showCreateForm = true;
      await nextTick();

      expect(findCreateTokenForm().exists()).toBe(true);
    });

    it('hides the generate token button while the form is shown', async () => {
      createComponent();
      expect(findCreateTokenButton().exists()).toBe(true);
      store.showCreateForm = true;
      await nextTick();

      expect(findCreateTokenButton().exists()).toBe(false);
    });
  });

  describe('when filters are changed', () => {
    beforeEach(() => {
      createComponent();
    });

    it('fetches tokens', () => {
      expect(store.fetchTokens).toHaveBeenCalledTimes(1);
      findFilteredSearch().vm.$emit('submit', ['my token']);

      expect($router.push).toHaveBeenCalledWith({ query: { page: 1, sort: 'expires_asc' } });
      expect(store.fetchTokens).toHaveBeenCalledTimes(2);
    });
  });

  describe('when the URL already has the same query', () => {
    beforeEach(() => {
      createComponent({ query: { page: '1', sort: 'expires_asc' } });
      findFilteredSearch().vm.$emit('submit', ['my token']);
    });

    it('does not navigate', () => {
      expect($router.replace).not.toHaveBeenCalled();
      expect($router.push).not.toHaveBeenCalled();
      expect(store.fetchTokens).toHaveBeenCalledTimes(2);
    });
  });

  describe('when window `popstate` event is triggered', () => {
    beforeEach(() => {
      createComponent();
    });

    it('sets the url params correctly and fetches tokens', () => {
      expect(store.fetchTokens).toHaveBeenCalledTimes(1);
      window.dispatchEvent(new Event('popstate'));

      expect(store.setFilters).toHaveBeenCalledTimes(1);
      expect(store.setPage).toHaveBeenCalledWith(1);
      expect(store.setSorting).toHaveBeenCalledTimes(1);
      expect(store.fetchTokens).toHaveBeenCalledTimes(2);
    });
  });

  describe('when a store action changes the filters or page', () => {
    let onAction;
    let unsubscribe;

    beforeEach(() => {
      unsubscribe = jest.fn();
      jest.spyOn(store, '$onAction').mockReturnValue(unsubscribe);
      createComponent();
      [[onAction]] = store.$onAction.mock.calls;
    });

    const triggerAfter = (name) => {
      const after = jest.fn();
      onAction({ name, after });
      return after;
    };

    it.each(['createToken', 'revokeToken', 'rotateToken'])(
      'pushes the store params to the URL after `%s`',
      (name) => {
        store.filters = DEFAULT_FILTER;

        const after = triggerAfter(name);
        after.mock.calls[0][0]();

        expect($router.push).toHaveBeenCalledWith({
          query: { page: 1, sort: 'expires_asc', state: 'active' },
        });
      },
    );

    it('ignores other actions', () => {
      const after = triggerAfter('setFilters');

      expect(after).not.toHaveBeenCalled();
    });

    describe('when destroyed', () => {
      beforeEach(() => {
        wrapper.destroy();
      });

      it('unsubscribes', () => {
        expect(unsubscribe).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('when a token is created from a filtered list', () => {
    let mockAxios;
    let realStore;

    beforeEach(async () => {
      mockAxios = new MockAdapter(axios);
      mockAxios.onPost().replyOnce(HTTP_STATUS_OK, { token: 'new-token' });
      mockAxios.onGet().reply(HTTP_STATUS_OK, [], { 'X-Page': 1, 'X-Per-Page': 20, 'X-Total': 0 });

      const realPinia = createTestingPinia({ stubActions: false });
      realStore = useAccessTokens();
      createComponent({ piniaInstance: realPinia });
      await waitForPromises();
      realStore.filters = [{ type: 'state', value: { data: 'inactive', operator: '=' } }];
      realStore.page = 2;
    });

    afterEach(() => {
      mockAxios.restore();
    });

    it('pushes the default filters and first page to the URL', async () => {
      await realStore.createToken({ name: 'Token', expiresAt: '2026-11-01', scopes: ['api'] });

      expect($router.push).toHaveBeenCalledWith({
        query: { page: 1, sort: 'expires_asc', state: 'active' },
      });
    });
  });

  it('shows the token count in the card header', () => {
    store.total = 3;
    createComponent();

    expect(wrapper.findByTestId('crud-count').text()).toBe('3');
  });

  describe('pagination', () => {
    it('passes the page, page size, and total to the pagination', () => {
      store.total = 21;
      createComponent();

      expect(findPagination().props()).toMatchObject({ value: 1, perPage: 20, totalItems: 21 });
    });

    describe('when the page is changed', () => {
      beforeEach(() => {
        store.total = 21;
        createComponent();
      });

      it('fetches tokens', () => {
        expect(store.fetchTokens).toHaveBeenCalledTimes(1);
        findPagination().vm.$emit('input', 2);

        expect($router.push).toHaveBeenCalledWith({ query: { page: 1, sort: 'expires_asc' } });
        expect(store.fetchTokens).toHaveBeenCalledTimes(2);
      });
    });
  });

  describe('when sorting option is changed', () => {
    beforeEach(() => {
      createComponent();
    });

    it('sets the sorting and fetches tokens', () => {
      expect(store.fetchTokens).toHaveBeenCalledTimes(1);
      findSorting().vm.$emit('sort-by-change', 'name');

      expect($router.push).toHaveBeenCalledWith({ query: { page: 1, sort: 'expires_asc' } });
      expect(store.setSorting).toHaveBeenCalledWith(expect.objectContaining({ value: 'name' }));
      expect(store.fetchTokens).toHaveBeenCalledTimes(2);
    });
  });

  describe('when sorting direction is changed', () => {
    beforeEach(() => {
      createComponent();
    });

    it('sets the sorting and fetches tokens', () => {
      expect(store.fetchTokens).toHaveBeenCalledTimes(1);
      store.sorting = { value: 'name', isAsc: true };
      findSorting().vm.$emit('sort-direction-change', false);

      expect($router.push).toHaveBeenCalledWith({ query: { page: 1, sort: 'name_asc' } });
      expect(store.setSorting).toHaveBeenCalledWith(expect.objectContaining({ isAsc: false }));
      expect(store.fetchTokens).toHaveBeenCalledTimes(2);
    });
  });

  describe('heading', () => {
    it('renders the page heading and card title for personal access tokens', () => {
      createComponent();

      expect(findPageHeading().props('heading')).toBe('Personal access tokens');
      expect(findCrudComponent().props('title')).toBe('Personal access tokens');
      expect(wrapper.findByTestId('crud-description').exists()).toBe(false);
    });

    describe('when tokenType is impersonation', () => {
      beforeEach(() => {
        createComponent({ tokenType: 'impersonation' });
      });

      it('does not render the page heading', () => {
        expect(findPageHeading().exists()).toBe(false);
      });

      it('renders the card title and description', () => {
        expect(findCrudComponent().props('title')).toBe('Impersonation tokens');
        expect(wrapper.findByTestId('crud-description').text()).toContain(
          "To see all the user's personal access tokens, you must impersonate them first.",
        );
      });

      it('links to the impersonation tokens documentation', () => {
        expect(
          wrapper.findByTestId('crud-description').findComponent(GlLink).attributes('href'),
        ).toBe('/help/api/rest/authentication.md#impersonation-tokens');
      });
    });
  });

  describe('on page load', () => {
    beforeEach(() => {
      store.tokens = tokens;
      createComponent();
    });

    it('shows access token table', () => {
      expect(findTokenAccessTable().exists()).toBe(true);
    });
  });

  describe('busy state', () => {
    beforeEach(() => {
      store.busy = true;
    });

    it('shows access token table as busy', () => {
      createComponent();

      expect(findTokenAccessTable().props('busy')).toBe(true);
    });
  });
});
