import { GlLoadingIcon, GlTable } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import OrganizationsRoot from '~/crm/organizations/components/organizations_root.vue';
import getGroupOrganizationsQuery from '~/crm/organizations/components/graphql/get_group_organizations.query.graphql';
import getGroupOrganizationsCountByStateQuery from '~/crm/organizations/components/graphql/get_group_organizations_count_by_state.query.graphql';
import PaginatedTableWithSearchAndTabs from '~/vue_shared/components/paginated_table_with_search_and_tabs/paginated_table_with_search_and_tabs.vue';
import {
  getGroupOrganizationsQueryResponse,
  getGroupOrganizationsCountQueryResponse,
} from './mock_data';

Vue.use(VueApollo);

describe('Customer relations organizations root app', () => {
  let wrapper;
  let fakeApollo;

  const findContactsLink = () => wrapper.findByTestId('contacts-link');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findNewOrganizationButton = () => wrapper.findByTestId('new-organization-button');
  const findTable = () => wrapper.findComponent(PaginatedTableWithSearchAndTabs);
  const findGlTable = () => wrapper.findComponent(GlTable);
  const findEditOrganizationButtons = () => wrapper.findAllByTestId('edit-organization-button');
  const successQueryHandler = jest.fn().mockResolvedValue(getGroupOrganizationsQueryResponse);
  const successCountQueryHandler = jest
    .fn()
    .mockResolvedValue(getGroupOrganizationsCountQueryResponse);

  const mountComponent = ({
    queryHandler = successQueryHandler,
    countQueryHandler = successCountQueryHandler,
    canCreateCrmOrganization = true,
    canUpdateCrmOrganization = true,
    canReadCrmContact = true,
    textQuery = null,
    stubs = {},
  } = {}) => {
    fakeApollo = createMockApollo([
      [getGroupOrganizationsQuery, queryHandler],
      [getGroupOrganizationsCountByStateQuery, countQueryHandler],
    ]);
    wrapper = shallowMountExtended(OrganizationsRoot, {
      provide: {
        canCreateCrmOrganization,
        canUpdateCrmOrganization,
        canReadCrmContact,
        groupContactsPath: '/contacts',
        groupFullPath: 'flightjs',
        groupWorkItemsPath: '/work_items',
        textQuery,
      },
      apolloProvider: fakeApollo,
      stubs: { RouterLink: true, RouterView: true, ...stubs },
    });
  };

  it('should render table with default props and loading spinner', () => {
    mountComponent();

    expect(findTable().props()).toMatchObject({
      itemsCount: {},
      pageInfo: {},
      statusTabs: [
        { title: 'Active', status: 'ACTIVE', filters: 'active' },
        { title: 'Inactive', status: 'INACTIVE', filters: 'inactive' },
        { title: 'All', status: 'ALL', filters: 'all' },
      ],
      showItems: true,
      showErrorMsg: false,
      trackViewsOptions: { category: 'Customer Relations', action: 'view_organizations_list' },
      i18n: {
        emptyText: 'No organizations found',
        issuesButtonLabel: 'View work items',
        editButtonLabel: 'Edit',
        title: 'Customer relations organizations',
        newOrganization: 'New organization',
        errorMsg: 'Something went wrong. Please try again.',
      },
      serverErrorMessage: '',
      filterSearchKey: 'organizations',
      filterSearchTokens: [],
    });
    expect(findLoadingIcon().exists()).toBe(true);
  });

  describe('table fields', () => {
    it('wraps the name and description columns so long values do not overflow into neighboring columns', () => {
      mountComponent();

      const fields = findGlTable().props('fields');

      expect(fields.find((field) => field.key === 'name').tdClass).toBe('gl-break-anywhere');
      expect(fields.find((field) => field.key === 'description').tdClass).toBe('gl-break-anywhere');
    });
  });

  describe('contacts link', () => {
    describe('when canReadContact is true', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('renders', () => {
        expect(findContactsLink().attributes('href')).toBe('/contacts');
      });
    });

    describe('when canReadContact is false', () => {
      beforeEach(() => {
        mountComponent({ canReadCrmContact: false });
      });

      it('does not render', () => {
        expect(findContactsLink().exists()).toBe(false);
      });
    });
  });

  describe('new organization button', () => {
    describe('when user has permission', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('should exist', () => {
        expect(findNewOrganizationButton().exists()).toBe(true);
      });
    });

    describe('when user has no permission', () => {
      beforeEach(() => {
        mountComponent({ canCreateCrmOrganization: false });
      });

      it('should not exist', () => {
        expect(findNewOrganizationButton().exists()).toBe(false);
      });
    });
  });

  describe('edit organization button', () => {
    it('renders for a user who can update organizations', async () => {
      mountComponent({ stubs: { GlTable } });
      await waitForPromises();

      expect(findEditOrganizationButtons().length).toBeGreaterThan(0);
    });

    it('does not render for a user who cannot update organizations', async () => {
      mountComponent({ canUpdateCrmOrganization: false, stubs: { GlTable } });
      await waitForPromises();

      expect(findEditOrganizationButtons()).toHaveLength(0);
    });
  });

  describe('error', () => {
    it('should render on reject', async () => {
      mountComponent({ queryHandler: jest.fn().mockRejectedValue('ERROR') });
      await waitForPromises();

      expect(findTable().props('showErrorMsg')).toBe(true);
    });

    it('should be removed on error-alert-dismissed event', async () => {
      mountComponent({ queryHandler: jest.fn().mockRejectedValue('ERROR') });
      await waitForPromises();

      expect(findTable().props('showErrorMsg')).toBe(true);

      findTable().vm.$emit('error-alert-dismissed');
      await waitForPromises();

      expect(findTable().props('showErrorMsg')).toBe(false);
    });
  });

  describe('sorting', () => {
    it('passes the new sort direction back to the table', async () => {
      mountComponent();
      findGlTable().vm.$emit('sort-changed', { sortBy: 'createdAt', sortDesc: true });
      await nextTick();

      expect(findGlTable().props('sortDesc')).toBe(true);
    });
  });

  describe('on successful load', () => {
    it('should not render error', async () => {
      mountComponent();
      await waitForPromises();

      expect(wrapper.text()).not.toContain('Something went wrong. Please try again.');
    });
  });
});
