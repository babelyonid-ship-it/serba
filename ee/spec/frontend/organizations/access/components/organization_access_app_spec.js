import { GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import OrganizationAccessApp from 'ee/organizations/access/components/organization_access_app.vue';
import ResourcesTable from 'ee/organizations/access/components/resources_table.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';

describe('OrganizationAccessApp', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(OrganizationAccessApp, {
      propsData: { organizationPath: 'my-org' },
      stubs: { PageHeading, GlSprintf },
    });
  };

  beforeEach(() => {
    createComponent();
  });

  it('renders the heading', () => {
    expect(wrapper.findByTestId('page-heading').text()).toBe('Organization access');
  });

  it('renders the description with a docs link', () => {
    expect(wrapper.findByTestId('page-heading-description').text()).toContain(
      'Organization administrators and Artifact Admins can make changes.',
    );
    expect(wrapper.findComponent(GlLink).attributes('href')).toBe(
      '/help/user/organization/organization_access',
    );
  });

  it('renders the resources table with the organization path', () => {
    expect(wrapper.findComponent(ResourcesTable).props('organizationPath')).toBe('my-org');
  });
});
