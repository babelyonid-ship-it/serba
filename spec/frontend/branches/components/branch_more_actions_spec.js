import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import BranchMoreDropdown from '~/branches/components/branch_more_actions.vue';
import eventHub from '~/branches/event_hub';

describe('Delete branch button', () => {
  let wrapper;
  let eventHubSpy;

  const findMoreDropdown = () => wrapper.findByTestId('branch-more-actions');
  const findMoreDropdownTooltip = () => getBinding(findMoreDropdown().element, 'gl-tooltip');
  const findCompareButton = () => wrapper.findByTestId('compare-branch-button');
  const findDeleteButton = () => wrapper.findByTestId('delete-branch-button');

  const createComponent = (props = {}) => {
    wrapper = mountExtended(BranchMoreDropdown, {
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      propsData: {
        branchName: 'test',
        defaultBranchName: 'main',
        canDeleteBranch: true,
        isProtectedBranch: false,
        merged: false,
        comparePath: '/path/to/branch',
        deletePath: '/path/to/branch',
        ...props,
      },
    });
  };

  beforeEach(() => {
    eventHubSpy = jest.spyOn(eventHub, '$emit');
  });

  it('renders the compare action', () => {
    createComponent();

    expect(findCompareButton().exists()).toBe(true);
    expect(findCompareButton().text()).toBe('Compare');
  });

  it('renders the delete action', () => {
    createComponent();

    expect(findDeleteButton().exists()).toBe(true);
    expect(findDeleteButton().text()).toBe('Delete branch');
  });

  it('renders a different text for a protected branch', () => {
    createComponent({ isProtectedBranch: true });

    expect(findDeleteButton().text()).toBe('Delete protected branch');
  });

  describe('when button is clicked', () => {
    beforeEach(async () => {
      createComponent({ merged: true });
      await findDeleteButton().trigger('click');
    });

    it('emits the data to eventHub', () => {
      expect(eventHubSpy).toHaveBeenCalledWith('open-modal', {
        branchName: 'test',
        defaultBranchName: 'main',
        deletePath: '/path/to/branch',
        isProtectedBranch: false,
        merged: true,
      });
    });
  });

  describe('when user cannot delete branch', () => {
    beforeEach(() => {
      createComponent({ canDeleteBranch: false });
    });

    it('doesn`t render the delete action', () => {
      expect(findDeleteButton().exists()).toBe(false);
    });
  });

  describe('More actions menu', () => {
    createComponent();

    it('renders the dropdown button', () => {
      createComponent();

      expect(findMoreDropdown().exists()).toBe(true);
    });

    it('renders tooltip', () => {
      createComponent();

      expect(findMoreDropdownTooltip().value).toBe('More actions');
    });
  });
});
