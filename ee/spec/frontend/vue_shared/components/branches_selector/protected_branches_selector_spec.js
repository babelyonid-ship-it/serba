import { GlCollapsibleListbox } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import Api from 'ee/api';
import ProtectedBranchesSelector from 'ee/vue_shared/components/branches_selector/protected_branches_selector.vue';
import {
  ALL_BRANCHES,
  ALL_PROTECTED_BRANCHES,
  PLACEHOLDER,
} from 'ee/vue_shared/components/branches_selector/constants';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import { TEST_PROTECTED_BRANCHES } from './mock_data';

const branchNames = (branches = TEST_PROTECTED_BRANCHES) => branches.map((branch) => branch.name);
const addValueToBranches = (branches) => branches.map((b) => ({ ...b, value: b.name }));
const error = new Error('Something went wrong');

describe('Protected Branches Selector', () => {
  let wrapper;

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findSelectableBranches = () =>
    findListbox()
      .props('items')
      .map((item) => item.name);
  const findAllBranchesOption = () => wrapper.findComponentByTestId('all-branches-option');
  const findFooterDivider = () => wrapper.findByTestId('footer-divider');
  const findAllProtectedBranchesOption = () =>
    wrapper.findComponentByTestId('all-protected-branches-option');

  const createComponent = (props = {}, { stubs = {} } = {}) => {
    wrapper = mountExtended(ProtectedBranchesSelector, {
      propsData: {
        projectId: '1',
        ...props,
      },
      stubs,
    });
  };

  beforeEach(() => {
    jest
      .spyOn(Api, 'projectProtectedBranches')
      .mockReturnValue(Promise.resolve(TEST_PROTECTED_BRANCHES));
  });

  describe('default rendering', () => {
    it('renders dropdown', async () => {
      createComponent();
      await waitForPromises();

      expect(findListbox().exists()).toBe(true);
    });

    it('renders dropdown with invalid class if is invalid', async () => {
      createComponent({ isInvalid: true });
      await waitForPromises();

      expect(findListbox().classes('is-invalid')).toBe(true);
    });

    it('displays the protected branches and all branches option', async () => {
      createComponent();
      await nextTick();

      expect(findListbox().props('loading')).toBe(true);
      await waitForPromises();

      expect(wrapper.emitted('api-error')).toStrictEqual([[{ hasErrored: false }]]);
      expect(findSelectableBranches()).toStrictEqual(branchNames());
      expect(findListbox().props('loading')).toBe(false);
    });

    it('displays the tooltip for a single selection', () => {
      createComponent({ selectedBranchesNames: ['main'] });
      expect(findListbox().attributes('title')).toBe('main');
    });

    it('displays the tooltip for multiple selection', () => {
      createComponent({
        multiple: true,
        selectedBranches: [
          { id: 1, name: 'main' },
          { id: 2, name: 'spooky-stuff' },
        ],
      });
      expect(findListbox().attributes('title')).toBe('main, spooky-stuff');
    });
  });

  describe('selected branch', () => {
    it.each`
      allowAllBranchesOption | allowAllProtectedBranchesOption | multiple | selectedBranches                          | selectedBranchesNames  | branchName
      ${true}                | ${false}                        | ${false} | ${[ALL_BRANCHES]}                         | ${[]}                  | ${ALL_BRANCHES.name}
      ${true}                | ${false}                        | ${false} | ${[]}                                     | ${['development']}     | ${'development'}
      ${true}                | ${false}                        | ${false} | ${[{ id: 1, name: 'main' }]}              | ${[]}                  | ${'main'}
      ${true}                | ${false}                        | ${false} | ${[{ id: 1, name: 'main' }]}              | ${['development']}     | ${'main'}
      ${true}                | ${true}                         | ${false} | ${[ALL_BRANCHES, ALL_PROTECTED_BRANCHES]} | ${[]}                  | ${ALL_BRANCHES.name}
      ${false}               | ${true}                         | ${false} | ${[ALL_PROTECTED_BRANCHES]}               | ${[]}                  | ${ALL_PROTECTED_BRANCHES.name}
      ${false}               | ${false}                        | ${false} | ${[]}                                     | ${[]}                  | ${PLACEHOLDER.name}
      ${true}                | ${true}                         | ${false} | ${null}                                   | ${null}                | ${PLACEHOLDER.name}
      ${true}                | ${false}                        | ${true}  | ${[ALL_BRANCHES]}                         | ${[ALL_BRANCHES.name]} | ${ALL_BRANCHES.name}
    `(
      'with allowAllBranchesOption = $allowAllBranchesOption, allowAllProtectedBranchesOption = $allowAllProtectedBranchesOption, selectedBranches = $selectedBranches, and selectedBranchesNames = $selectedBranchesNames, the selected branch is $branchName',
      async ({
        allowAllBranchesOption,
        allowAllProtectedBranchesOption,
        multiple,
        selectedBranches,
        selectedBranchesNames,
        branchName,
      }) => {
        createComponent({
          allowAllBranchesOption,
          allowAllProtectedBranchesOption,
          multiple,
          selectedBranches,
          selectedBranchesNames,
        });
        await waitForPromises();

        expect(findListbox().props('toggleText')).toBe(branchName);
        if (multiple) {
          expect(findListbox().props('selected')).toStrictEqual([branchName]);
        } else {
          expect(findListbox().props('selected')).toBe(branchName);
        }
      },
    );
  });

  describe.each`
    ALL_OPTION                | findFn                            | prop
    ${ALL_BRANCHES}           | ${findAllBranchesOption}          | ${'allowAllBranchesOption'}
    ${ALL_PROTECTED_BRANCHES} | ${findAllProtectedBranchesOption} | ${'allowAllProtectedBranchesOption'}
  `('$prop', ({ ALL_OPTION, findFn, prop }) => {
    describe(`when ${prop} is true`, () => {
      beforeEach(() => {
        createComponent({
          [prop]: true,
        });
      });

      it('does show the option', () => {
        expect(findFn().exists()).toBe(true);
        expect(findFn().text()).toEqual(ALL_OPTION.name);
      });
    });

    describe(`when ${prop} is false`, () => {
      beforeEach(() => {
        createComponent({
          [prop]: false,
        });
      });

      it('does not show the option', () => {
        expect(findFn().exists()).toBe(false);
      });
    });

    it('selects the all branches option if passed in', async () => {
      createComponent({
        [prop]: true,
        selectedBranches: [ALL_OPTION],
      });
      await waitForPromises();

      expect(findListbox().props('toggleText')).toBe(ALL_OPTION.name);
    });

    describe('when the option is clicked', () => {
      let closeMock;

      beforeEach(async () => {
        closeMock = jest.fn();
        createComponent(
          {
            [prop]: true,
          },
          {
            stubs: {
              GlCollapsibleListbox: stubComponent(GlCollapsibleListbox, {
                template: `<div><slot name="footer"></slot></div>`,
                methods: {
                  close: closeMock,
                },
              }),
            },
          },
        );
        await findFn().vm.$emit('select');
      });

      it('closes the dropdown', () => {
        expect(closeMock).toHaveBeenCalled();
      });
    });
  });

  describe('single branch', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    describe('when a branch is selected', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('select', TEST_PROTECTED_BRANCHES[0].name);
        await nextTick();
      });

      it('emits the correct branch', () => {
        expect(wrapper.emitted('input')[1]).toStrictEqual(
          addValueToBranches([TEST_PROTECTED_BRANCHES[0]]),
        );
      });

      it('emits the new branch after another branch is selected', async () => {
        findListbox().vm.$emit('select', TEST_PROTECTED_BRANCHES[1].name);
        await nextTick();

        expect(wrapper.emitted('input')[2]).toStrictEqual(
          addValueToBranches([TEST_PROTECTED_BRANCHES[1]]),
        );
      });
    });
  });

  describe('multiple branches', () => {
    beforeEach(async () => {
      createComponent({ multiple: true });
      await waitForPromises();
    });

    describe('when one branch is selected', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('select', [TEST_PROTECTED_BRANCHES[0].name]);
        await nextTick();
      });

      it('emits the correct branch', () => {
        expect(wrapper.emitted('input')).toStrictEqual([
          [addValueToBranches([TEST_PROTECTED_BRANCHES[0]])],
        ]);
      });
    });

    describe('when two branches are selected', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('select', [
          TEST_PROTECTED_BRANCHES[0].name,
          TEST_PROTECTED_BRANCHES[1].name,
        ]);
        await nextTick();
      });

      it('emits multiple branches', () => {
        expect(wrapper.emitted('input')[0]).toStrictEqual([
          addValueToBranches([TEST_PROTECTED_BRANCHES[0], TEST_PROTECTED_BRANCHES[1]]),
        ]);
      });
    });

    describe('when a branch is deselected', () => {
      beforeEach(async () => {
        findListbox().vm.$emit('select', []);
        await nextTick();
      });

      it('emits an empty selection', () => {
        expect(wrapper.emitted('input')[0]).toStrictEqual([addValueToBranches([])]);
      });
    });
  });

  describe('footer', () => {
    it.each`
      allowAllBranchesOption | allowAllProtectedBranchesOption | exists
      ${true}                | ${false}                        | ${true}
      ${false}               | ${true}                         | ${true}
      ${true}                | ${true}                         | ${true}
      ${false}               | ${false}                        | ${false}
    `(
      'footer divider exists is $exists with allowAllBranchesOption=$allowAllBranchesOption and allowAllProtectedBranchesOption=$allowAllProtectedBranchesOption',
      ({ allowAllBranchesOption, allowAllProtectedBranchesOption, exists }) => {
        createComponent({ allowAllBranchesOption, allowAllProtectedBranchesOption });

        expect(findFooterDivider().exists()).toBe(exists);
      },
    );

    it('emits "null" if it is already selected', async () => {
      createComponent();
      await waitForPromises();
      await findAllBranchesOption().vm.$emit('select');

      expect(wrapper.emitted('input')[1]).toStrictEqual([null]);
    });

    describe('when the footer is clicked for single branches', () => {
      beforeEach(async () => {
        createComponent({ allowAllProtectedBranchesOption: true });
        await waitForPromises();
        await findAllProtectedBranchesOption().vm.$emit('select');
      });

      it('emits the correct branch', () => {
        expect(wrapper.emitted('input')[1]).toStrictEqual(
          addValueToBranches([ALL_PROTECTED_BRANCHES]),
        );
      });
    });

    describe('when the footer is clicked for multiple branches', () => {
      beforeEach(async () => {
        createComponent({ allowAllProtectedBranchesOption: true, multiple: true });
        await waitForPromises();
        await findAllProtectedBranchesOption().vm.$emit('select');
      });

      it('emits the correct branch', () => {
        expect(wrapper.emitted('input')).toStrictEqual([
          [addValueToBranches([ALL_PROTECTED_BRANCHES])],
        ]);
      });
    });
  });

  describe('when fetching the branch list fails', () => {
    beforeEach(() => {
      jest.spyOn(Api, 'projectProtectedBranches').mockRejectedValueOnce(error);
      createComponent();
    });

    it('emits the `api-error` event', () => {
      expect(wrapper.emitted('api-error')).toStrictEqual([[{ hasErrored: true, error }]]);
    });

    it('returns just the all branch dropdown item', () => {
      expect(findSelectableBranches()).toStrictEqual([]);
    });
  });
});
