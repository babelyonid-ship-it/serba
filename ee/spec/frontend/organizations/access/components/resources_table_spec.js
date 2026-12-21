import { GlIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ResourcesTable from 'ee/organizations/access/components/resources_table.vue';

jest.mock('ee/organizations/access/constants', () => {
  const actual = jest.requireActual('ee/organizations/access/constants');
  const registry = actual.RESOURCES[actual.RESOURCE_ARTIFACT_REGISTRY];

  return {
    ...actual,
    RESOURCES: {
      [actual.RESOURCE_ARTIFACT_REGISTRY]: registry,
      unlinked: {
        ...registry,
        key: 'unlinked',
        label: 'Unlinked resource',
        icon: 'deployments',
        membersPath: undefined,
      },
    },
  };
});

describe('OrganizationAccessResourcesTable', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = mountExtended(ResourcesTable, {
      propsData: { organizationPath: 'my-org' },
    });
  };

  const findRows = () => wrapper.findAll('tbody tr');
  const findInRow = (index, testId) => findRows().at(index).find(`[data-testid="${testId}"]`);

  beforeEach(() => {
    createComponent();
  });

  it('renders one row per resource', () => {
    expect(findRows()).toHaveLength(2);
  });

  it('renders only the resource column', () => {
    expect(wrapper.findAll('thead th').wrappers.map((th) => th.text())).toEqual(['Resource']);
  });

  it('gives the table a screen reader caption', () => {
    expect(wrapper.find('caption').text()).toBe('Organization resources');
  });

  it('renders the resource icon and label', () => {
    const cell = findInRow(0, 'resource-cell');

    expect(cell.findComponent(GlIcon).props('name')).toBe('infrastructure-registry');
    expect(cell.text()).toBe('Artifact Central');
  });

  it('links the resource name to the members page', () => {
    const link = findInRow(0, 'resource-link');

    expect(link.text()).toBe('Artifact Central');
    expect(link.attributes('href')).toBe('/o/my-org/-/access/artifact-central');
  });

  describe('when it has no members page', () => {
    it('renders the resource name as plain text', () => {
      expect(findInRow(1, 'resource-link').exists()).toBe(false);
      expect(findInRow(1, 'resource-text').text()).toBe('Unlinked resource');
    });
  });
});
