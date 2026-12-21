import { GlFilteredSearch } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { visitUrl, getBaseURL } from '~/lib/utils/url_utility';
import AdminUsersFilterApp from '~/admin/users/components/admin_users_filter_app.vue';
import {
  FILTER_TOKEN_CONFIGS,
  STANDARD_TOKEN_CONFIGS,
} from 'ee_else_ce_jest/admin/users/mock_data';
import { OPERATOR_IS } from '~/vue_shared/components/filtered_search_bar/constants';

jest.mock('~/lib/utils/url_utility', () => ({
  ...jest.requireActual('~/lib/utils/url_utility'),
  visitUrl: jest.fn(),
}));

const getExpectedTokenConfigs = (config) => {
  return FILTER_TOKEN_CONFIGS.includes(config)
    ? [config, ...STANDARD_TOKEN_CONFIGS]
    : [...FILTER_TOKEN_CONFIGS, ...STANDARD_TOKEN_CONFIGS];
};

describe('AdminUsersFilterApp', () => {
  let wrapper;

  const createComponent = (props = {}) => {
    wrapper = shallowMount(AdminUsersFilterApp, { propsData: props });
  };

  const findFilteredSearch = () => wrapper.findComponent(GlFilteredSearch);
  const findAvailableTokens = () => findFilteredSearch().props('availableTokens');

  const emitInputEventForConfig = (config, data = 'value') => {
    findFilteredSearch().vm.$emit('input', [
      {
        type: config.type,
        value: { data, operator: OPERATOR_IS },
      },
    ]);
  };

  it('includes all token configs', () => {
    createComponent();

    expect(findAvailableTokens()).toEqual(getExpectedTokenConfigs());
  });

  describe.each(FILTER_TOKEN_CONFIGS)('when $type filter is selected', (config) => {
    beforeEach(() => {
      createComponent();
      return emitInputEventForConfig(config);
    });

    /**
     * Currently BE only supports one filter token config at a time
     * https://gitlab.com/gitlab-org/gitlab/-/issues/254377
     */
    it(`includes only the ${config.type} filter token config`, () => {
      expect(findAvailableTokens()).toEqual(getExpectedTokenConfigs(config));
    });
  });

  // 'filtered-search-item' is for a text search.
  describe.each([...STANDARD_TOKEN_CONFIGS, { type: 'filtered-search-item' }])(
    'when $type filter is selected',
    (config) => {
      beforeEach(() => {
        createComponent();
        emitInputEventForConfig(config);
      });

      it('includes all token configs', () => {
        expect(findAvailableTokens()).toEqual(getExpectedTokenConfigs());
      });
    },
  );

  describe('when the querystring has a filter parameter', () => {
    describe.each(FILTER_TOKEN_CONFIGS)('for the $type config', (config) => {
      /**
       * Currently BE only supports one filter token config at a time
       * https://gitlab.com/gitlab-org/gitlab/-/issues/254377
       */
      describe.each(config.options)('when filter parameter is $value', (option) => {
        beforeEach(() => {
          window.history.replaceState({}, '', `?filter=${option.value}`);
          createComponent();
        });

        it(`includes only ${config.type} filter token config`, () => {
          expect(findAvailableTokens()).toEqual(getExpectedTokenConfigs(config));
        });
      });
    });
  });

  describe.each([...STANDARD_TOKEN_CONFIGS, { type: 'search_query' }, { type: 'invalid' }])(
    'when the querystring is ?$type=someValue',
    (config) => {
      beforeEach(() => {
        window.history.replaceState({}, '', `?${config.type}=someValue`);
        createComponent();
      });

      it('includes all token configs', () => {
        expect(findAvailableTokens()).toEqual(getExpectedTokenConfigs());
      });
    },
  );

  describe('when showFilterTokens is false', () => {
    beforeEach(() => {
      createComponent({ showFilterTokens: false });
    });

    it('does not include any token configs', () => {
      expect(findAvailableTokens()).toEqual([]);
    });

    describe('when submitted', () => {
      beforeEach(() => {
        findFilteredSearch().vm.$emit('submit', ['mytext']);
      });

      it('visits expected URL with free-text search', () => {
        expect(visitUrl).toHaveBeenCalledWith(`${getBaseURL()}/?search_query=mytext`);
      });
    });
  });

  describe('when filtered search is submitted with an existing filter and sort', () => {
    beforeEach(() => {
      window.history.replaceState({}, '', '/?filter=banned&sort=oldest_sign_in');
      createComponent();
      emitInputEventForConfig(FILTER_TOKEN_CONFIGS[0], 'admins');
      findFilteredSearch().vm.$emit('submit', [
        { type: 'access_level', value: { data: 'admins', operator: '=' } },
        'mytext',
      ]);
    });

    it('replaces the filter and keeps the sort', () => {
      expect(visitUrl).toHaveBeenCalledWith(
        `${getBaseURL()}/?filter=admins&search_query=mytext&sort=oldest_sign_in`,
      );
    });
  });
});
