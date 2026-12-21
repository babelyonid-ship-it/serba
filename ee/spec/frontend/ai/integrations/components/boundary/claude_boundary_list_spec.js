import { GlIcon } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import ClaudeBoundaryList from 'ee/ai/integrations/components/boundary/claude_boundary_list.vue';

const group = {
  __typename: 'Group',
  id: 'gid://gitlab/Group/2',
  fullPath: 'acme/widgets',
  projectsCount: 10,
  descendantGroupsCount: 1,
};
const project = { __typename: 'Project', id: 'gid://gitlab/Project/3', fullPath: 'acme/site' };

describe('ClaudeBoundaryList', () => {
  let wrapper;

  const createComponent = (items) => {
    wrapper = shallowMountExtended(ClaudeBoundaryList, { propsData: { items } });
  };

  const findItems = () => wrapper.findAllByTestId('claude-boundary-item');
  const findCounts = () => wrapper.findAllByTestId('claude-boundary-item-counts');
  const icons = () => wrapper.findAllComponents(GlIcon).wrappers.map((icon) => icon.props('name'));

  describe('with nothing to list', () => {
    beforeEach(() => {
      createComponent([]);
    });

    it('renders no list', () => {
      expect(wrapper.find('ul').exists()).toBe(false);
    });
  });

  describe('with a project and a group', () => {
    beforeEach(() => {
      createComponent([project, group]);
    });

    it('lists them in the given order, each named by kind and full path', () => {
      expect(findItems().wrappers.map((item) => item.text())).toEqual([
        'Project acme/site',
        'Group acme/widgets 1 subgroup, 10 projects',
      ]);
    });

    it('shows an icon for each kind', () => {
      expect(icons()).toEqual(['project', 'group']);
    });

    it('shows counts only for the group', () => {
      expect(findCounts()).toHaveLength(1);
    });
  });

  describe.each([
    [
      'several subgroups and one project',
      { descendantGroupsCount: 2, projectsCount: 1 },
      '2 subgroups, 1 project',
    ],
    [
      'no subgroups and no projects',
      { descendantGroupsCount: 0, projectsCount: 0 },
      '0 subgroups, 0 projects',
    ],
  ])('with a group of %s', (_, counts, text) => {
    beforeEach(() => {
      createComponent([{ ...group, ...counts }]);
    });

    it('shows the counts in the plural they need', () => {
      expect(findCounts().at(0).text()).toBe(text);
    });
  });

  describe.each([
    ['no subgroup count', { descendantGroupsCount: null }],
    ['no project count', { projectsCount: null }],
    ['no counts', { descendantGroupsCount: undefined, projectsCount: undefined }],
  ])('with a group that has %s', (_, counts) => {
    beforeEach(() => {
      createComponent([{ ...group, ...counts }]);
    });

    it('shows the group without a counts line', () => {
      expect(findItems()).toHaveLength(1);
      expect(findCounts()).toHaveLength(0);
    });
  });
});
