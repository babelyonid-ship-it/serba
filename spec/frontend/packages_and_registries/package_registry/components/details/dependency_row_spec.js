import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DependencyRow from '~/packages_and_registries/package_registry/components/details/dependency_row.vue';
import { dependencyLinks } from '../../mock_data';

describe('DependencyRow', () => {
  let wrapper;

  const [fullDependencyLink] = dependencyLinks();
  const { dependency, metadata } = fullDependencyLink;

  function createComponent(dependencyLink = fullDependencyLink) {
    wrapper = shallowMountExtended(DependencyRow, {
      propsData: {
        dependencyLink,
      },
    });
  }

  const dependencyVersion = () => wrapper.findByTestId('version-pattern');
  const dependencyFramework = () => wrapper.findByTestId('target-framework');

  describe('renders', () => {
    it('full dependency', () => {
      createComponent();

      expect(wrapper.element).toMatchSnapshot();
    });
  });

  describe('version', () => {
    describe('when not supplied', () => {
      beforeEach(() => {
        createComponent({
          ...fullDependencyLink,
          dependency: { ...dependency, versionPattern: undefined },
        });
      });

      it('does not render any version information', () => {
        expect(dependencyVersion().exists()).toBe(false);
      });
    });

    describe('when it exists', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does render version info', () => {
        expect(dependencyVersion().exists()).toBe(true);
        expect(dependencyVersion().text()).toBe(dependency.versionPattern);
      });
    });
  });

  describe('target framework', () => {
    describe('when not supplied', () => {
      beforeEach(() => {
        createComponent({
          ...fullDependencyLink,
          metadata: { ...metadata, targetFramework: undefined },
        });
      });

      it('does not render any framework information', () => {
        expect(dependencyFramework().exists()).toBe(false);
      });
    });

    describe('when it exists', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does render framework info', () => {
        expect(dependencyFramework().exists()).toBe(true);
        expect(dependencyFramework().text()).toBe(`(${metadata.targetFramework})`);
      });
    });
  });
});
