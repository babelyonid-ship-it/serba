import { GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import EmptyState from 'ee/security_orchestration/components/policies/empty_state.vue';

describe('EmptyState component', () => {
  let wrapper;

  const findEmptyFilterState = () => wrapper.findByTestId('empty-filter-state');
  const findEmptyListState = () => wrapper.findByTestId('empty-list-state');

  const createComponent = ({
    hasExistingPolicies = false,
    hasPolicyProject = false,
    namespaceType = NAMESPACE_TYPES.PROJECT,
    ...props
  } = {}) => {
    wrapper = shallowMountExtended(EmptyState, {
      propsData: {
        disableScanPolicyUpdate: false,
        hasExistingPolicies,
        hasPolicyProject,
        ...props,
      },
      provide: {
        emptyFilterSvgPath: 'path/to/filter/svg',
        emptyListSvgPath: 'path/to/list/svg',
        namespaceType,
        newPolicyPath: 'path/to/new/policy',
      },
      stubs: { GlSprintf },
    });
  };

  it.each`
    title                                        | findComponent           | state    | hasExistingPolicies
    ${'does not display the empty filter state'} | ${findEmptyFilterState} | ${false} | ${false}
    ${'does display the empty list state'}       | ${findEmptyListState}   | ${true}  | ${false}
    ${'does display the empty filter state'}     | ${findEmptyFilterState} | ${true}  | ${true}
    ${'does not display the empty list state'}   | ${findEmptyListState}   | ${false} | ${true}
  `('$title', ({ hasExistingPolicies, findComponent, state }) => {
    createComponent({ hasExistingPolicies });
    expect(findComponent().exists()).toBe(state);
  });

  describe('when there is not a policy project', () => {
    beforeEach(() => {
      createComponent();
    });

    it('displays the correct empty list state', () => {
      expect(findEmptyListState().text()).toContain(
        'This project is not linked to a security policy project. Create a policy, which also creates and links a security policy project. Alternatively, link this project to an existing security policy project.',
      );
    });
  });

  describe('when there is a policy project', () => {
    beforeEach(() => {
      createComponent({ hasPolicyProject: true });
    });

    it('displays the correct empty list state', () => {
      expect(findEmptyListState().text()).toContain(
        'This project does not contain any security policies.',
      );
    });
  });

  it.each`
    title                                                   | namespaceType
    ${'does display the correct description for a project'} | ${NAMESPACE_TYPES.PROJECT}
    ${'does display the correct description for a group'}   | ${NAMESPACE_TYPES.GROUP}
  `('$title', ({ namespaceType }) => {
    createComponent({ namespaceType });
    expect(findEmptyListState().text()).toContain(namespaceType);
  });

  it('does display the "New policy" button for non-owners', () => {
    createComponent();
    expect(findEmptyListState().attributes('primarybuttontext')).toBe('New policy');
  });

  it('does not display the "New policy" button for non-owners', () => {
    createComponent({ disableScanPolicyUpdate: true });
    expect(findEmptyListState().attributes('primarybuttontext')).toBe('');
  });

  it('does not display the "New policy" button without the disableScanPolicyUpdate prop', () => {
    createComponent({ disableScanPolicyUpdate: undefined });
    expect(findEmptyListState().attributes('primarybuttontext')).toBe('');
  });
});
