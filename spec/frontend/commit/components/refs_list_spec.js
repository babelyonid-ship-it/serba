import { GlCollapse, GlButton, GlBadge, GlLoadingIcon, GlSkeletonLoader } from '@gitlab/ui';
import RefsList from '~/projects/commit_box/info/components/refs_list.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { useConfigurePathHelpers } from 'helpers/configure_path_helpers';
import {
  CONTAINING_COMMIT,
  FETCH_CONTAINING_REFS_EVENT,
} from '~/projects/commit_box/info/constants';
import { refsListPropsMock, containingBranchesMock } from '../mock_data';

describe('Commit references component', () => {
  let wrapper;
  const createComponent = (props = {}) => {
    wrapper = shallowMountExtended(RefsList, {
      propsData: {
        ...refsListPropsMock,
        ...props,
      },
    });
  };

  const findTitle = () => wrapper.findByTestId('title');
  const findCollapseButton = () => wrapper.findComponent(GlButton);
  const findSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findTippingRefs = () => wrapper.findAllComponents(GlBadge);
  const findContainingRefs = () => wrapper.findComponent(GlCollapse);
  const findEmptyMessage = () => wrapper.findByText('No related branches found');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);

  beforeEach(() => {
    createComponent();
  });

  describe('when loading', () => {
    beforeEach(() => {
      createComponent({ isLoading: true });
    });

    it('renders a loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(true);
    });
  });

  it('renders the namespace passed', () => {
    expect(findTitle().text()).toEqual(refsListPropsMock.namespace);
  });

  it('renders list of tipping branches or tags', () => {
    expect(findTippingRefs()).toHaveLength(refsListPropsMock.tippingRefs.length);
  });

  describe('when there is no data', () => {
    beforeEach(() => {
      createComponent({ hasContainingRefs: false });
    });

    it('does not render collapse with containing branches or tags', () => {
      expect(findCollapseButton().exists()).toBe(false);
    });
  });

  it('renders collapse component if commit has containing branches', () => {
    expect(findCollapseButton().text()).toContain(CONTAINING_COMMIT);
  });

  describe('when collapse button is clicked', () => {
    beforeEach(() => {
      findCollapseButton().vm.$emit('click');
    });

    it('emits event', () => {
      expect(wrapper.emitted(FETCH_CONTAINING_REFS_EVENT)).toHaveLength(1);
    });
  });

  describe('when collapse is expanded', () => {
    let containingRefsList;

    beforeEach(() => {
      createComponent({ containingRefs: containingBranchesMock });
      containingRefsList = findContainingRefs();
    });

    it('renders the list of containing branches or tags', () => {
      expect(containingRefsList.findAllComponents(GlBadge)).toHaveLength(
        containingBranchesMock.length,
      );
    });
  });

  it.each`
    ref            | expectedPath
    ${'main'}      | ${'/some/project/-/commits/main'}
    ${'C#tag'}     | ${'/some/project/-/commits/C%23tag'}
    ${'C++tag'}    | ${'/some/project/-/commits/C++tag'}
    ${'tag/1-2'}   | ${'/some/project/-/commits/tag/1-2'}
    ${'tag@1.2.3'} | ${'/some/project/-/commits/tag@1.2.3'}
    ${'100%tag'}   | ${'/some/project/-/commits/100%25tag'}
    ${'feat(x)'}   | ${'/some/project/-/commits/feat(x)'}
    ${'a&b'}       | ${'/some/project/-/commits/a&b'}
  `('builds the correct ref link for ref "$ref"', ({ ref, expectedPath }) => {
    createComponent({ tippingRefs: [ref] });

    expect(findTippingRefs().at(0).attributes('href')).toBe(
      `${expectedPath}?ref_type=${refsListPropsMock.refType}`,
    );
  });

  describe('with relative url', () => {
    useConfigurePathHelpers('/gitlab');

    it('prefixes the ref link with the relative url root', () => {
      createComponent({ tippingRefs: ['main'] });

      expect(findTippingRefs().at(0).attributes('href')).toBe(
        `/gitlab/some/project/-/commits/main?ref_type=${refsListPropsMock.refType}`,
      );
    });
  });

  it('does not render list of tipping branches or tags if there is no data', () => {
    createComponent({ tippingRefs: [] });
    expect(findTippingRefs().exists()).toBe(false);
  });

  describe('when isLoading prop has true value', () => {
    beforeEach(() => {
      createComponent({ isLoading: true, containingRefs: [] });
    });

    it('renders skeleton loader', () => {
      expect(findSkeletonLoader().exists()).toBe(true);
    });
  });

  describe.each`
    tippingRefs               | hasContainingRefs | shouldShowEmptyMessage
    ${[]}                     | ${false}          | ${true}
    ${[]}                     | ${true}           | ${false}
    ${containingBranchesMock} | ${false}          | ${false}
    ${containingBranchesMock} | ${true}           | ${false}
  `(
    'when tippingRefs=$tippingRefs and hasContainingRefs=$hasContainingRefs',
    ({ tippingRefs, hasContainingRefs, shouldShowEmptyMessage }) => {
      beforeEach(() => {
        createComponent({ tippingRefs, hasContainingRefs });
      });

      it('renders empty message correctly', () => {
        expect(findEmptyMessage().exists()).toBe(shouldShowEmptyMessage);
      });
    },
  );
});
