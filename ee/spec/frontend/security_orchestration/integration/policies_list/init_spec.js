import initPoliciesList from 'ee/security_orchestration/init_security_policies_list';
import * as initVueAppModule from '~/lib/utils/vue3compat/init_vue_app';
import setWindowLocation from 'helpers/set_window_location_helper';
import { TEST_HOST } from 'helpers/test_constants';
import { NAMESPACE_TYPES } from 'ee/security_orchestration/constants';
import { DEFAULT_PROVIDE } from './mocks';

const EMPTY_DIV = document.createElement('div');

describe('Policies List', () => {
  let vm;
  let root;

  beforeEach(() => {
    window.gon.features = {};
    root = document.createElement('div');
    document.body.appendChild(root);

    setWindowLocation(`${TEST_HOST}/-/security/policies`);
  });

  afterEach(() => {
    if (vm) {
      vm.$destroy();
    }
    root.remove();
  });

  const createComponent = ({ data, type }) => {
    const el = document.createElement('div');
    Object.assign(el.dataset, { ...DEFAULT_PROVIDE, ...data });
    root.appendChild(el);
    vm = initPoliciesList(el, type);
  };

  const createEmptyComponent = () => {
    vm = initPoliciesList(null, null);
  };

  describe('default states', () => {
    it('sets up project-level', () => {
      createComponent({
        data: { namespacePath: 'path/to/project' },
        type: NAMESPACE_TYPES.PROJECT,
      });
      expect(root).not.toStrictEqual(EMPTY_DIV);
    });

    it('sets up group-level', () => {
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
      expect(root).not.toStrictEqual(EMPTY_DIV);
    });
  });

  describe.each`
    flag         | expected
    ${true}      | ${true}
    ${false}     | ${false}
    ${undefined} | ${false}
  `('when the package version flag is $flag', ({ flag, expected }) => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      window.gon.features = { dependencyFirewallPackageVersion: flag };
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it(`provides dependencyFirewallPackageVersionEnabled as ${expected}`, () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ dependencyFirewallPackageVersionEnabled: expected }),
        }),
      );
    });
  });

  describe.each`
    flag         | expected
    ${true}      | ${true}
    ${false}     | ${false}
    ${undefined} | ${false}
  `('when the age rule flag is $flag', ({ flag, expected }) => {
    beforeEach(() => {
      jest.spyOn(initVueAppModule, 'initVueApp');
      window.gon.features = { dependencyFirewallAgeRule: flag };
      createComponent({ data: { namespacePath: 'path/to/group' }, type: NAMESPACE_TYPES.GROUP });
    });

    it(`provides dependencyFirewallAgeRuleEnabled as ${expected}`, () => {
      expect(initVueAppModule.initVueApp).toHaveBeenCalledWith(
        expect.objectContaining({
          provide: expect.objectContaining({ dependencyFirewallAgeRuleEnabled: expected }),
        }),
      );
    });
  });

  describe('error states', () => {
    it('does not have an element', () => {
      createEmptyComponent();

      expect(root).toStrictEqual(EMPTY_DIV);
    });
  });
});
