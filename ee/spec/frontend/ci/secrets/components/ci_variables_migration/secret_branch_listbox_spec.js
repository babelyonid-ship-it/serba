import { GlCollapsibleListbox } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import SecretBranchListbox from 'ee/ci/secrets/components/ci_variables_migration/secret_branch_listbox.vue';

describe('SecretBranchListbox', () => {
  let wrapper;
  const closeAndFocusMock = jest.fn();

  const createComponent = ({ selected = 'main', secretName = 'API_KEY' } = {}) => {
    wrapper = shallowMountExtended(SecretBranchListbox, {
      propsData: {
        branchOptions: ['main', 'release-1', 'Release-2'],
        selected,
        secretName,
      },
      stubs: {
        GlCollapsibleListbox: stubComponent(GlCollapsibleListbox, {
          template: '<div><slot name="footer"></slot></div>',
          methods: { closeAndFocus: closeAndFocusMock },
        }),
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);

  describe('with a branch selected', () => {
    beforeEach(() => {
      createComponent();
    });

    it('offers the protected branches', () => {
      expect(findListbox().props()).toMatchObject({
        items: [
          { value: 'main', text: 'main' },
          { value: 'release-1', text: 'release-1' },
          { value: 'Release-2', text: 'Release-2' },
        ],
        selected: 'main',
        toggleText: 'main',
        headerText: 'Protected branches',
      });
    });

    it('names the toggle after the secret', () => {
      const [labelId, toggleId] = findListbox().props('toggleAriaLabelledBy').split(' ');

      expect(wrapper.find(`#${labelId}`).text()).toBe('Branches for API_KEY');
      expect(findListbox().props('toggleId')).toBe(toggleId);
    });

    it('filters the branches by the search term, ignoring case', async () => {
      await findListbox().vm.$emit('search', ' release ');

      expect(
        findListbox()
          .props('items')
          .map(({ value }) => value),
      ).toEqual(['release-1', 'Release-2']);
    });

    it('emits the selected branch', async () => {
      await findListbox().vm.$emit('select', 'release-1');

      expect(wrapper.emitted('select')).toEqual([['release-1']]);
    });

    it('selects all branches from the footer and closes the listbox', async () => {
      await wrapper.findComponentByTestId('all-branches-button').vm.$emit('click');

      expect(wrapper.emitted('select')).toEqual([['*']]);
      expect(closeAndFocusMock).toHaveBeenCalled();
    });
  });

  describe('with a typed name that has special characters', () => {
    beforeEach(() => {
      createComponent({ secretName: 'A&B' });
    });

    it('names the toggle after the name without escaping it', () => {
      const [labelId] = findListbox().props('toggleAriaLabelledBy').split(' ');

      expect(wrapper.find(`#${labelId}`).text()).toBe('Branches for A&B');
    });
  });

  describe('with the wildcard selected', () => {
    beforeEach(() => {
      createComponent({ selected: '*' });
    });

    it('shows all branches as the toggle text', () => {
      expect(findListbox().props('toggleText')).toBe('All branches');
    });
  });
});
