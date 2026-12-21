import { GlLink, GlSprintf } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';

import PackagesListRow from '~/packages_and_registries/infrastructure_registry/shared/package_list_row.vue';
import PackagePath from '~/packages_and_registries/shared/components/package_path.vue';
import PackageTags from '~/packages_and_registries/shared/components/package_tags.vue';
import { PACKAGE_ERROR_STATUS } from '~/packages_and_registries/shared/constants';

import ListItem from '~/vue_shared/components/registry/list_item.vue';
import { packageList, npmPackage } from '../mock_data';

describe('packages_list_row', () => {
  let wrapper;
  let store;

  const [packageWithoutTags, packageWithTags] = packageList;

  const InfrastructureIconAndName = { name: 'InfrastructureIconAndName', template: '<div></div>' };

  const findPackageTags = () => wrapper.findComponent(PackageTags);
  const findPackagePath = () => wrapper.findComponent(PackagePath);
  const findDeleteButton = () => wrapper.findComponentByTestId('action-delete');
  const findInfrastructureIconAndName = () => wrapper.findComponent(InfrastructureIconAndName);
  const findPackageLink = () => wrapper.findComponent(GlLink);
  const findWarningIcon = () => wrapper.findComponentByTestId('warning-icon');

  const mountComponent = ({
    isGroup = false,
    packageEntity = packageWithoutTags,
    showPackageType = true,
    disableDelete = false,
    provide,
  } = {}) => {
    wrapper = shallowMountExtended(PackagesListRow, {
      store,
      provide,
      stubs: {
        ListItem,
        InfrastructureIconAndName,
        GlSprintf,
      },
      propsData: {
        packageLink: 'foo',
        packageEntity,
        isGroup,
        showPackageType,
        disableDelete,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
  };

  it('renders', () => {
    mountComponent();
    expect(wrapper.element).toMatchSnapshot();
  });

  describe('tags', () => {
    describe('when a package has tags', () => {
      beforeEach(() => {
        mountComponent({ isGroup: false, packageEntity: packageWithTags });
      });

      it('renders package tags', () => {
        expect(findPackageTags().exists()).toBe(true);
      });
    });

    describe('when there are no tags', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('does not render', () => {
        expect(findPackageTags().exists()).toBe(false);
      });
    });
  });

  describe('when is is group', () => {
    it('has a package path component', () => {
      mountComponent({ isGroup: true });

      expect(findPackagePath().exists()).toBe(true);
      expect(findPackagePath().props()).toMatchObject({ path: 'foo/bar/baz' });
    });
  });

  describe('showPackageType', () => {
    describe('when set', () => {
      beforeEach(() => {
        mountComponent();
      });

      it('shows the type', () => {
        expect(findInfrastructureIconAndName().exists()).toBe(true);
      });
    });

    describe('when not set', () => {
      beforeEach(() => {
        mountComponent({ showPackageType: false });
      });

      it('does not show the type', () => {
        expect(findInfrastructureIconAndName().exists()).toBe(false);
      });
    });
  });

  describe('published by author', () => {
    describe('when user is set', () => {
      beforeEach(() => {
        mountComponent({
          packageEntity: { ...npmPackage },
        });
      });

      it('shows the text', () => {
        expect(wrapper.text()).toContain('published by foo');
      });
    });

    describe('when user is null', () => {
      beforeEach(() => {
        mountComponent({
          packageEntity: { ...npmPackage, pipeline: { ...npmPackage.pipeline, user: null } },
        });
      });

      it('is hidden', () => {
        expect(wrapper.text()).not.toContain('published by');
      });
    });
  });

  describe('deleteAvailable', () => {
    describe('when not set', () => {
      beforeEach(() => {
        mountComponent({ disableDelete: true });
      });

      it('does not show', () => {
        expect(findDeleteButton().exists()).toBe(false);
      });
    });
  });

  describe('delete button', () => {
    it('exists and has the correct props', () => {
      mountComponent({ packageEntity: packageWithoutTags });

      expect(findDeleteButton().exists()).toBe(true);
      expect(findDeleteButton().attributes()).toMatchObject({
        icon: 'remove',
        category: 'secondary',
        variant: 'danger',
        title: 'Remove package',
      });
    });

    describe('when the delete button is clicked', () => {
      beforeEach(async () => {
        mountComponent({ packageEntity: packageWithoutTags });
        findDeleteButton().vm.$emit('click');
        await nextTick();
      });

      it('emits the package-to-delete event', () => {
        expect(wrapper.emitted('package-to-delete')).toHaveLength(1);
        expect(wrapper.emitted('package-to-delete')[0]).toEqual([packageWithoutTags]);
      });
    });
  });

  describe(`when the package is in ${PACKAGE_ERROR_STATUS} status`, () => {
    beforeEach(() => {
      mountComponent({ packageEntity: { ...packageWithoutTags, status: PACKAGE_ERROR_STATUS } });
    });

    it('details link is disabled', () => {
      expect(findPackageLink().attributes('disabled')).toBeDefined();
    });

    it('has a warning icon', () => {
      const icon = findWarningIcon();
      const tooltip = getBinding(icon.element, 'gl-tooltip');
      expect(icon.props('icon')).toBe('warning');
      expect(tooltip.value).toMatchObject({
        title: 'Invalid Package: failed metadata extraction',
      });
    });

    it('delete button is disabled', () => {
      expect(findDeleteButton().props('disabled')).toBe(true);
    });
  });
});
