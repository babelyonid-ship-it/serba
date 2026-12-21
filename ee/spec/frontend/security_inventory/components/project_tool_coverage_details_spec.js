import { GlButton, GlIcon, GlLink } from '@gitlab/ui';
import ProjectToolCoverageDetails from 'ee/security_inventory/components/project_tool_coverage_details.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';

describe('ProjectToolCoverageDetails', () => {
  let wrapper;
  const fullPath = 'group1/project1';

  const moreProps = {
    lastCall: '2025-01-01T00:00:00Z',
    buildId: 'gid://git/path/123',
    updatedAt: '2025-01-01T00:00:00Z',
  };

  const emptyAnalyzerStatus = [
    {
      analyzerType: 'SAST_IAC',
    },
  ];

  const singleAnalyzerStatus = [
    {
      analyzerType: 'DEPENDENCY_SCANNING',
      status: 'SUCCESS',
      ...moreProps,
    },
  ];

  const disabledAnalyzerStatus = [
    {
      analyzerType: 'DEPENDENCY_SCANNING',
      status: 'NOT_CONFIGURED',
      ...moreProps,
    },
  ];

  const multipleAnalyzerStatuses = [
    {
      analyzerType: 'SAST',
      status: 'SUCCESS',
      ...moreProps,
    },
    {
      analyzerType: 'SAST_ADVANCED',
      status: 'SUCCESS',
      ...moreProps,
    },
  ];

  const failedAnalyzerStatuses = [
    {
      analyzerType: 'SAST',
      status: 'FAILED',
      ...moreProps,
    },
    {
      analyzerType: 'SAST_ADVANCED',
      status: 'SUCCESS',
      ...moreProps,
    },
  ];

  const staleAnalyzerStatus = [
    {
      analyzerType: 'DEPENDENCY_SCANNING',
      status: 'STALE',
      ...moreProps,
    },
  ];

  const createComponent = (propsData = {}) => {
    wrapper = shallowMountExtended(ProjectToolCoverageDetails, {
      propsData: {
        securityScanner: multipleAnalyzerStatuses,
        fullPath,
        ...propsData,
      },
    });
  };

  const findAllGlIcons = () => wrapper.findAllComponents(GlIcon);
  const findGlIcon = () => wrapper.findComponent(GlIcon);
  const findByTestId = (id) => wrapper.findByTestId(id);
  const findButton = () => wrapper.findComponent(GlButton);

  describe('single scanner type', () => {
    describe('when the scanner is enabled', () => {
      beforeEach(() => {
        createComponent({ securityScanner: singleAnalyzerStatus });
      });

      it('renders the correct status label', () => {
        expect(findByTestId('scanner-title-0').text()).toEqual('Status:');
        expect(findByTestId('scanner-status-0').text()).toEqual('Enabled');
      });
    });

    describe('when the scanner is disabled', () => {
      beforeEach(() => {
        createComponent({
          securityScanner: [{ analyzerType: 'DEPENDENCY_SCANNING', status: 'DISABLED' }],
        });
      });

      it('renders the correct status label', () => {
        expect(findByTestId('scanner-title-0').text()).toEqual('Status:');
        expect(findByTestId('scanner-status-0').text()).toEqual('Not enabled');
      });
    });
  });

  describe('multiple scanners types', () => {
    describe('when the scanners are enabled', () => {
      const expectedTitles = ['Basic SAST:', 'GitLab Advanced SAST:'];

      beforeEach(() => {
        createComponent();
      });

      it('renders multiple status labels', () => {
        expectedTitles.forEach((expectedTitle, index) => {
          expect(findByTestId(`scanner-title-${index}`).text()).toEqual(expectedTitle);
          expect(findByTestId(`scanner-status-${index}`).text()).toEqual('Enabled');
        });
      });
    });

    describe('when the scanners are not enabled', () => {
      const expectedTitles = ['Basic SAST:', 'GitLab Advanced SAST:'];

      beforeEach(() => {
        createComponent({
          securityScanner: [{ analyzerType: 'SAST' }, { analyzerType: 'SAST_ADVANCED' }],
        });
      });

      it('renders multiple status labels', () => {
        expectedTitles.forEach((expectedTitle, index) => {
          expect(findByTestId(`scanner-title-${index}`).text()).toEqual(expectedTitle);
          expect(findByTestId(`scanner-status-${index}`).text()).toEqual('Not enabled');
        });
      });
    });

    describe('when some scanners are enabled and some failed', () => {
      beforeEach(() => {
        createComponent({ securityScanner: failedAnalyzerStatuses });
      });

      it('renders mixed status labels', () => {
        expect(findByTestId('scanner-title-0').text()).toEqual('Basic SAST:');
        expect(findByTestId('scanner-status-0').text()).toEqual('Failed');
        expect(findByTestId('scanner-title-1').text()).toEqual('GitLab Advanced SAST:');
        expect(findByTestId('scanner-status-1').text()).toEqual('Enabled');
      });
    });
  });

  describe('empty security scanner', () => {
    describe('when no security scanner data is provided', () => {
      beforeEach(() => {
        createComponent({ securityScanner: emptyAnalyzerStatus });
      });

      it('renders default status', () => {
        expect(findByTestId('scanner-title-0').text()).toEqual('Status:');
        expect(findByTestId('scanner-status-0').text()).toEqual('Not enabled');
      });
    });
  });

  describe('icons', () => {
    describe.each`
      name               | securityScanner           | expectedIconName         | expectedIconVariant
      ${'enabled'}       | ${singleAnalyzerStatus}   | ${'check-circle-filled'} | ${'success'}
      ${'disabled'}      | ${disabledAnalyzerStatus} | ${'clear'}               | ${'disabled'}
      ${'failed'}        | ${failedAnalyzerStatuses} | ${'status-failed'}       | ${'danger'}
      ${'stale'}         | ${staleAnalyzerStatus}    | ${'status-scheduled'}    | ${'subtle'}
      ${'never enabled'} | ${emptyAnalyzerStatus}    | ${'clear'}               | ${'disabled'}
    `('when the scanner is $name', ({ securityScanner, expectedIconName, expectedIconVariant }) => {
      beforeEach(() => {
        createComponent({ securityScanner });
      });

      it('renders correct icon', () => {
        expect(findGlIcon().exists()).toBe(true);
        expect(findGlIcon().props('name')).toBe(expectedIconName);
        expect(findGlIcon().props('variant')).toBe(expectedIconVariant);
      });
    });

    it('displays correct number of icons for multiple scanners', () => {
      createComponent();
      expect(findAllGlIcons()).toHaveLength(2);
    });
  });

  describe('last scan', () => {
    describe.each`
      name               | securityScanner           | expectedIconExists | expectedIconName
      ${'enabled'}       | ${singleAnalyzerStatus}   | ${false}           | ${null}
      ${'disabled'}      | ${disabledAnalyzerStatus} | ${false}           | ${null}
      ${'failed'}        | ${failedAnalyzerStatuses} | ${false}           | ${null}
      ${'never enabled'} | ${emptyAnalyzerStatus}    | ${true}            | ${'dash'}
    `('when the scanner is $name', ({ securityScanner, expectedIconExists, expectedIconName }) => {
      beforeEach(() => {
        createComponent({ securityScanner });
      });

      it('renders last scan', () => {
        expect(findByTestId('last-scan-0').exists()).toBe(true);
        expect(findByTestId('last-scan-0').text()).toContain('Last scan:');
        const scanIcon = findByTestId('last-scan-0').findComponent(GlIcon);
        expect(scanIcon.exists()).toBe(expectedIconExists);
        if (expectedIconExists && expectedIconName) {
          expect(scanIcon.props('name')).toBe(expectedIconName);
        }
      });
    });
  });

  describe('data updated', () => {
    describe.each`
      name               | securityScanner           | expectedTextExists
      ${'enabled'}       | ${singleAnalyzerStatus}   | ${true}
      ${'disabled'}      | ${disabledAnalyzerStatus} | ${true}
      ${'failed'}        | ${failedAnalyzerStatuses} | ${true}
      ${'never enabled'} | ${emptyAnalyzerStatus}    | ${false}
    `('when the scanner is $name', ({ securityScanner, expectedTextExists }) => {
      beforeEach(() => {
        createComponent({ securityScanner });
      });

      it('renders date updated accordingly', () => {
        expect(findByTestId('date-updated').exists()).toBe(expectedTextExists);
      });
    });
  });

  describe('pipeline job path', () => {
    describe.each`
      name               | securityScanner           | expectedTextContains | expectedIconExists | expectedIconName
      ${'enabled'}       | ${singleAnalyzerStatus}   | ${'Pipeline job: #'} | ${false}           | ${null}
      ${'disabled'}      | ${disabledAnalyzerStatus} | ${'Pipeline job: #'} | ${false}           | ${null}
      ${'failed'}        | ${failedAnalyzerStatuses} | ${'Pipeline job: #'} | ${false}           | ${null}
      ${'never enabled'} | ${emptyAnalyzerStatus}    | ${'Pipeline job:'}   | ${true}            | ${'dash'}
    `(
      'when the scanner is $name',
      ({ securityScanner, expectedTextContains, expectedIconExists, expectedIconName }) => {
        beforeEach(() => {
          createComponent({ securityScanner });
        });

        it('renders pipeline job path', () => {
          expect(findByTestId('pipeline-job-0').exists()).toBe(true);
          expect(findByTestId('pipeline-job-0').text()).toContain(expectedTextContains);
          const scanIcon = findByTestId('pipeline-job-0').findComponent(GlIcon);
          expect(scanIcon.exists()).toBe(expectedIconExists);
          if (expectedIconExists && expectedIconName) {
            expect(scanIcon.props('name')).toBe(expectedIconName);
          }
        });
      },
    );
  });

  describe('manage configuration button', () => {
    it('renders "Manage configuration" button', () => {
      createComponent();
      expect(findButton().exists()).toBe(true);
      expect(findButton().text()).toBe('Manage configuration');
      expect(findButton().attributes('href')).toBe('/group1/project1/-/security/configuration');
      expect(findButton().props('category')).toBe('secondary');
      expect(findButton().props('variant')).toBe('confirm');
      expect(findButton().props('size')).toBe('small');
    });
  });

  describe('pipeline job link', () => {
    it('links to the job under the project path', () => {
      createComponent({
        securityScanner: [{ ...singleAnalyzerStatus[0], buildId: 'gid://gitlab/Ci::Build/123' }],
      });
      expect(findByTestId('pipeline-job-0').findComponent(GlLink).attributes('href')).toBe(
        '/group1/project1/-/jobs/123',
      );
    });
  });
});
