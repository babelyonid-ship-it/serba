import GroupToolCoverageDetails from 'ee/security_inventory/components/group_tool_coverage_details.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('GroupToolCoverageDetails', () => {
  let wrapper;

  const moreProps = {
    updatedAt: '2025-01-01T00:00:00Z',
  };

  const emptyAnalyzerStatus = {
    analyzerType: 'SAST_IAC',
    failure: 0,
    notConfigured: 0,
    success: 0,
  };

  const enabledAnalyzerStatus = {
    analyzerType: 'SAST',
    failure: 0,
    notConfigured: 1,
    success: 2,
    ...moreProps,
  };

  const failedAnalyzerStatuses = {
    analyzerType: 'DEPENDENCY_SCANNING',
    failure: 3,
    notConfigured: 0,
    success: 0,
    ...moreProps,
  };

  const createComponent = (propsData = {}) => {
    wrapper = shallowMountExtended(GroupToolCoverageDetails, {
      propsData: {
        securityScanner: propsData.securityScanner || enabledAnalyzerStatus,
      },
    });
  };

  const findByTestId = (id) => wrapper.findByTestId(id);
  const findIcon = (name) => wrapper.findComponentByTestId(`icon-${name}`);

  describe('single scanner type', () => {
    describe('when the scanner is enabled', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders the correct status label', () => {
        expect(findByTestId('scanner-title-success').text()).toEqual('Enabled:');
        expect(findByTestId('scanner-status-success').text()).toEqual('2');
      });
    });

    describe('when the scanner is disabled', () => {
      beforeEach(() => {
        createComponent({
          securityScanner: failedAnalyzerStatuses,
        });
      });

      it('renders the correct status label', () => {
        expect(findByTestId('scanner-title-failure').text()).toEqual('Failed:');
        expect(findByTestId('scanner-status-failure').text()).toEqual('3');
      });
    });
  });

  describe('empty security scanner', () => {
    describe('when no security scanner data is provided', () => {
      beforeEach(() => {
        createComponent({ securityScanner: emptyAnalyzerStatus });
      });

      it('renders default status', () => {
        expect(findByTestId('scanner-title-notConfigured').text()).toEqual('Not enabled:');
        expect(findByTestId('scanner-status-notConfigured').text()).toEqual('0');
      });
    });
  });

  describe('icons', () => {
    describe.each`
      name               | expectedIconName         | expectedIconVariant
      ${'success'}       | ${'check-circle-filled'} | ${'success'}
      ${'failure'}       | ${'status-failed'}       | ${'danger'}
      ${'stale'}         | ${'status-scheduled'}    | ${'subtle'}
      ${'notConfigured'} | ${'clear'}               | ${'disabled'}
    `('when the scanner is $name', ({ name, expectedIconName, expectedIconVariant }) => {
      beforeEach(() => {
        createComponent();
      });

      it('renders correct icon', () => {
        expect(findIcon(name).exists()).toBe(true);
        expect(findIcon(name).props('name')).toBe(expectedIconName);
        expect(findIcon(name).props('variant')).toBe(expectedIconVariant);
      });
    });
  });

  describe('data updated', () => {
    it('renders data updated', () => {
      createComponent();
      expect(findByTestId('date-updated').exists()).toBe(true);
    });
  });
});
