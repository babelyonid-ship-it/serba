import { mount } from '@vue/test-utils';

import LicensePackages from 'ee/vue_shared/license_compliance/components/license_packages.vue';
import { licenseReport } from '../mock_data';

const examplePackages = licenseReport[0].packages;

describe('LicensePackages', () => {
  let wrapper;

  const createComponent = (packages = examplePackages) => {
    wrapper = mount(LicensePackages, { propsData: { packages } });
  };

  const findShowAllPackagesButton = () => wrapper.find('.btn-show-all-packages');
  const findLicenseDependecies = () => wrapper.find('.js-license-dependencies');

  it('renders packages list for a particular license', () => {
    createComponent();

    const packages = findLicenseDependecies();

    expect(packages.exists()).toBe(true);
    expect(packages.text()).toBe('Used by pg, puma, foo, and');
  });

  it('renders more packages button element', () => {
    createComponent();

    const button = findShowAllPackagesButton();

    expect(button.exists()).toBe(true);
    expect(button.text()).toBe('2 more');
  });

  describe('when count of packages does not exceed `displayPackageCount`', () => {
    beforeEach(() => {
      createComponent(examplePackages.slice(0, 1));
    });

    it('does not render more packages button', () => {
      expect(findShowAllPackagesButton().exists()).toBe(false);
    });
  });

  describe('when show all packages button is clicked', () => {
    beforeEach(async () => {
      createComponent();

      await findShowAllPackagesButton().trigger('click');
    });

    it('renders all packages', () => {
      expect(findLicenseDependecies().text()).toBe('Used by pg, puma, foo, bar, and baz');
    });
  });
});
