import { GlAnimatedChevronLgDownUpIcon } from '@gitlab/ui';
import { nextTick } from 'vue';
import { HTTP_STATUS_OK, parseBoolean } from '@gitlab/frontend-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import HelpPopover from '~/vue_shared/components/help_popover.vue';
import waitForPromises from 'helpers/wait_for_promises';
import { assertProps } from 'helpers/assert_props';
import StatusIcon from '~/vue_merge_request_widget/components/widget/status_icon.vue';
import ActionButtons from '~/vue_merge_request_widget/components/widget/action_buttons.vue';
import Widget from '~/vue_merge_request_widget/components/widget/widget.vue';
import WidgetContentRow from '~/vue_merge_request_widget/components/widget/widget_content_row.vue';
import * as logger from '~/lib/logger';
import axios from '~/lib/utils/axios_utils';

jest.mock('~/vue_merge_request_widget/components/widget/telemetry', () => ({
  createTelemetryHub: jest.fn().mockReturnValue({
    viewed: jest.fn(),
    expanded: jest.fn(),
    fullReportClicked: jest.fn(),
  }),
}));

describe('~/vue_merge_request_widget/components/widget/widget.vue', () => {
  let wrapper;

  const findStatusIcon = () => wrapper.findComponent(StatusIcon);
  const findExpandedSection = () => wrapper.findByTestId('widget-extension-collapsed-section');
  const findActionButtons = () => wrapper.findComponent(ActionButtons);
  const findToggleButton = () => wrapper.findComponentByTestId('toggle-button');
  const findToggleChevron = () => findToggleButton().findComponent(GlAnimatedChevronLgDownUpIcon);
  const findHelpPopover = () => wrapper.findComponent(HelpPopover);
  const findDynamicScroller = () => wrapper.findComponentByTestId('dynamic-content-scroller');

  const createComponent = async ({
    propsData,
    slots,
    mountFn = shallowMountExtended,
    provide = {},
  } = {}) => {
    wrapper = mountFn(Widget, {
      propsData: {
        isCollapsible: false,
        loadingText: 'Loading widget',
        widgetName: 'WidgetTest',
        fetchCollapsedData: () => Promise.resolve({ headers: {}, status: HTTP_STATUS_OK }),
        value: {
          collapsed: null,
          expanded: null,
        },
        ...propsData,
      },
      slots,
      provide,
      stubs: {
        StatusIcon,
        ActionButtons,
        ContentRow: WidgetContentRow,
        RouterLink: true,
      },
    });

    await axios.waitForAll();
  };

  describe('on mount', () => {
    it('fetches collapsed', async () => {
      const fetchCollapsedData = jest
        .fn()
        .mockReturnValue(Promise.resolve({ headers: {}, status: HTTP_STATUS_OK, data: {} }));

      createComponent({ propsData: { fetchCollapsedData } });
      await waitForPromises();
      expect(fetchCollapsedData).toHaveBeenCalled();
      expect(wrapper.vm.summaryError).toBe(null);
    });

    describe('when fetch method fails', () => {
      beforeEach(async () => {
        createComponent({
          propsData: { fetchCollapsedData: jest.fn().mockRejectedValue('Something went wrong') },
        });
        await waitForPromises();
      });

      it('sets the error text', () => {
        expect(wrapper.findByText('Failed to load').exists()).toBe(true);
        expect(findStatusIcon().props()).toMatchObject({ iconName: 'failed', isLoading: false });
      });
    });

    describe('when :has-error is true', () => {
      beforeEach(() => {
        createComponent({
          propsData: { hasError: true, errorText: 'API error' },
        });
      });

      it('displays the error text', () => {
        expect(wrapper.findByText('API error').exists()).toBe(true);
      });
    });

    it('displays loading icon until request is made and then displays status icon', async () => {
      const fetchCollapsedData = jest
        .fn()
        .mockReturnValue(Promise.resolve({ headers: {}, status: HTTP_STATUS_OK, data: {} }));

      createComponent({ propsData: { fetchCollapsedData, statusIconName: 'warning' } });

      // Let on mount be called
      await nextTick();

      expect(findStatusIcon().props('isLoading')).toBe(true);

      // Wait until `fetchCollapsedData` is resolved
      await waitForPromises();

      expect(findStatusIcon().props('isLoading')).toBe(false);
      expect(findStatusIcon().props('iconName')).toBe('warning');
    });

    it('displays the loading text', async () => {
      createComponent({
        propsData: {
          statusIconName: 'warning',
          fetchCollapsedData: jest.fn().mockResolvedValue({}),
        },
      });

      await nextTick();
      expect(wrapper.text()).toContain('Loading');
      await axios.waitForAll();
      expect(wrapper.text()).not.toContain('Loading');
    });
  });

  describe('fetch', () => {
    describe('when multiPolling is false', () => {
      let fetchCollapsedData;

      beforeEach(async () => {
        const mockData = { headers: {}, status: HTTP_STATUS_OK, data: { vulnerabilities: [] } };
        fetchCollapsedData = jest.fn().mockResolvedValue(mockData);
        createComponent({ propsData: { fetchCollapsedData } });
        await waitForPromises();
      });

      it('calls fetchCollapsedData properly', () => {
        expect(fetchCollapsedData).toHaveBeenCalledTimes(1);
      });
    });

    describe('when multiPolling is true', () => {
      let fetchCollapsedData;

      beforeEach(async () => {
        const mockData1 = {
          headers: {},
          status: HTTP_STATUS_OK,
          data: { vulnerabilities: [{ vuln: 1 }] },
        };
        const mockData2 = {
          headers: {},
          status: HTTP_STATUS_OK,
          data: { vulnerabilities: [{ vuln: 2 }] },
        };

        fetchCollapsedData = [
          jest.fn().mockResolvedValue(mockData1),
          jest.fn().mockResolvedValue(mockData2),
        ];

        createComponent({
          propsData: {
            multiPolling: true,
            fetchCollapsedData: () => fetchCollapsedData,
          },
        });

        await waitForPromises();
      });

      it('calls fetchCollapsedData properly', () => {
        expect(fetchCollapsedData[0]).toHaveBeenCalledTimes(1);
        expect(fetchCollapsedData[1]).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the handler does not include headers or status objects', () => {
      let error;

      beforeEach(async () => {
        error = new Error(Widget.MISSING_RESPONSE_HEADERS);
        jest.spyOn(Sentry, 'captureException').mockImplementation();
        jest.spyOn(logger, 'logError').mockImplementation();
        createComponent({
          propsData: {
            fetchCollapsedData: () => Promise.resolve({}),
          },
        });
        await waitForPromises();
      });

      it('throws an error', () => {
        expect(wrapper.emitted('input')).toBeUndefined();
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
        expect(logger.logError).toHaveBeenCalledWith(error.message);
      });
    });

    describe('when failed', () => {
      let error;

      beforeEach(async () => {
        error = new Error('Something went wrong');
        jest.spyOn(Sentry, 'captureException').mockImplementation();
        createComponent({
          propsData: {
            fetchCollapsedData: () => Promise.reject(error),
          },
        });
        await waitForPromises();
      });

      it('calls sentry', () => {
        expect(wrapper.emitted('input')).toBeUndefined();
        expect(Sentry.captureException).toHaveBeenCalledWith(error);
      });
    });
  });

  describe('content', () => {
    describe('when summary slot is not provided', () => {
      beforeEach(async () => {
        await createComponent({
          propsData: {
            summary: { title: 'Hello world' },
          },
        });
      });

      it('displays summary property', () => {
        expect(wrapper.findByTestId('widget-extension-top-level-summary').text()).toBe(
          'Hello world',
        );
      });
    });

    describe('when content slot is not provided', () => {
      beforeEach(async () => {
        const content = [
          {
            id: 'row-1',
            header: ['Header 1', 'Subheader 1'],
            text: 'Content text 1',
          },
          {
            id: 'row-2',
            header: ['Header 2'],
            text: 'Content text 2',
          },
        ];

        await createComponent({
          mountFn: mountExtended,
          propsData: {
            isCollapsible: true,
            content,
          },
        });

        findToggleButton().vm.$emit('click');
        await waitForPromises();
      });

      it('displays content property', () => {
        expect(wrapper.findByText('Content text 1').exists()).toBe(true);
        expect(wrapper.findByText('Content text 2').exists()).toBe(true);
      });
    });

    describe('when the summary slot is provided', () => {
      beforeEach(async () => {
        createComponent({
          slots: {
            summary: '<b>More complex summary</b>',
          },
        });

        await waitForPromises();
      });

      it('displays the summary slot', () => {
        expect(wrapper.findByTestId('widget-extension-top-level-summary').text()).toBe(
          'More complex summary',
        );
      });
    });

    it('does not display action buttons if actionButtons is not provided', () => {
      createComponent();
      expect(findActionButtons().exists()).toBe(false);
    });

    it('does display action buttons if actionButtons is provided', () => {
      const actionButtons = [{ text: 'click-me', href: '#' }];

      createComponent({
        propsData: {
          actionButtons,
        },
      });

      expect(findActionButtons().props('tertiaryButtons')).toEqual(actionButtons);
    });
  });

  describe('help popover', () => {
    it('renders a help popover', () => {
      createComponent({
        propsData: {
          helpPopover: {
            options: { title: 'My help popover title' },
            content: { text: 'Help popover content', learnMorePath: '/path/to/docs' },
          },
        },
      });

      const popover = findHelpPopover();

      expect(popover.props('options')).toEqual({ title: 'My help popover title' });
      expect(popover.props('icon')).toBe('information-o');
      expect(wrapper.findByText('Help popover content').exists()).toBe(true);
      expect(wrapper.findByText('Learn more').attributes('href')).toBe('/path/to/docs');
      expect(wrapper.findByText('Learn more').attributes('target')).toBe('_blank');
    });

    describe('when the help popover is not provided', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render help popover', () => {
        expect(findHelpPopover().exists()).toBe(false);
      });
    });
  });

  describe('handle collapse toggle', () => {
    it('displays the toggle button correctly', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
        },
        slots: {
          content: '<b>More complex content</b>',
        },
      });

      expect(findToggleButton().attributes('title')).toBe('Show details');
      expect(findToggleButton().attributes('aria-label')).toBe('Show details');
    });

    it('displays custom button labels if provided', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
          expandButtonLabel: 'Expand widget details',
          collapseButtonLabel: 'Collapse widget details',
        },
        slots: {
          content: '<b>More complex content</b>',
        },
      });

      expect(findToggleButton().attributes('title')).toBe('Expand widget details');
      expect(findToggleButton().attributes('aria-label')).toBe('Expand widget details');

      findToggleButton().vm.$emit('click');
      await nextTick();
      expect(findToggleButton().attributes('title')).toBe('Collapse widget details');
      expect(findToggleButton().attributes('aria-label')).toBe('Collapse widget details');
    });

    it('displays the chevron correctly after the toggle is clicked', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
        },
        slots: {
          content: '<b>More complex content</b>',
        },
      });

      // Vue compat doesn't know about component props if it extends other component
      expect(
        findToggleChevron().props('isOn') ?? parseBoolean(findToggleChevron().attributes('is-on')),
      ).toBe(false);

      findToggleButton().vm.$emit('click');
      await nextTick();
      expect(
        findToggleChevron().props('isOn') ?? parseBoolean(findToggleChevron().attributes('is-on')),
      ).toBe(true);
      expect(findToggleButton().attributes('title')).toBe('Hide details');
      expect(findToggleButton().attributes('aria-label')).toBe('Hide details');
    });

    it('does not display the content slot until toggle is clicked', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
        },
        slots: {
          content: '<b>More complex content</b>',
        },
      });

      expect(findExpandedSection().exists()).toBe(false);
      findToggleButton().vm.$emit('click');
      await nextTick();
      expect(findExpandedSection().text()).toBe('More complex content');
    });

    it('emits a toggle event once the button is toggled', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
        },
        slots: {
          content: '<b>More complex content</b>',
        },
      });

      expect(findExpandedSection().exists()).toBe(false);
      findToggleButton().vm.$emit('click');
      expect(wrapper.emitted('toggle')).toEqual([[{ expanded: true }]]);
    });

    it('does not display the toggle button if isCollapsible is false', async () => {
      await createComponent({
        propsData: {
          isCollapsible: false,
        },
      });

      expect(findToggleButton().exists()).toBe(false);
    });

    it('collapses the expanded section once it stops being collapsible', async () => {
      await createComponent({
        propsData: {
          isCollapsible: true,
        },
      });

      findToggleButton().vm.$emit('click');
      await nextTick();

      expect(findExpandedSection().exists()).toBe(true);

      await wrapper.setProps({ isCollapsible: false });

      expect(findExpandedSection().exists()).toBe(false);
    });

    it('fetches expanded data on the first click only', async () => {
      const mockDataCollapsed = {
        headers: {},
        status: HTTP_STATUS_OK,
        data: { vulnerabilities: [{ vuln: 1 }] },
      };

      const mockDataExpanded = {
        headers: {},
        status: HTTP_STATUS_OK,
        data: { vulnerabilities: [{ vuln: 2 }] },
      };

      const fetchExpandedData = jest.fn().mockResolvedValue(mockDataExpanded);
      const fetchCollapsedData = jest.fn().mockResolvedValue(mockDataCollapsed);

      await createComponent({
        propsData: {
          isCollapsible: true,
          fetchCollapsedData,
          fetchExpandedData,
        },
      });

      findToggleButton().vm.$emit('click');
      await waitForPromises();

      expect(fetchCollapsedData).toHaveBeenCalledTimes(1);
      expect(fetchExpandedData).toHaveBeenCalledTimes(1);

      // Triggering a click does not call the expanded data again
      findToggleButton().vm.$emit('click');
      await waitForPromises();
      expect(fetchExpandedData).toHaveBeenCalledTimes(1);
    });

    it('allows refetching after fetching expanded data returns an error', async () => {
      const fetchExpandedData = jest.fn().mockRejectedValue({ error: true });

      await createComponent({
        propsData: {
          isCollapsible: true,
          fetchExpandedData,
        },
      });

      findToggleButton().vm.$emit('click');
      await waitForPromises();

      expect(fetchExpandedData).toHaveBeenCalledTimes(1);

      findToggleButton().vm.$emit('click');
      await waitForPromises();
      expect(fetchExpandedData).toHaveBeenCalledTimes(2);
    });

    it('resets the error message after another request is fetched', async () => {
      const fetchExpandedData = jest.fn().mockRejectedValue({ error: true });

      await createComponent({
        propsData: {
          isCollapsible: true,
          fetchExpandedData,
        },
      });

      findToggleButton().vm.$emit('click');
      await waitForPromises();

      expect(wrapper.findByText('Failed to load').exists()).toBe(true);
      fetchExpandedData.mockImplementation(() => new Promise(() => {}));

      findToggleButton().vm.$emit('click');
      await nextTick();

      expect(wrapper.findByText('Failed to load').exists()).toBe(false);
    });
  });

  describe('telemetry - enabled', () => {
    beforeEach(() => {
      createComponent({
        propsData: {
          isCollapsible: true,
          actionButtons: [
            {
              trackFullReportClicked: true,
              href: '#',
              target: '_blank',
              id: 'full-report-button',
              text: 'Full report',
            },
          ],
        },
      });
    });

    it('should call create a telemetry hub', () => {
      expect(wrapper.vm.telemetryHub).not.toBe(null);
    });

    it('should call the viewed state', async () => {
      await nextTick();
      expect(wrapper.vm.telemetryHub.viewed).toHaveBeenCalledTimes(1);
    });

    it('should call the respective telemetry event once the full report is clicked', async () => {
      expect(wrapper.vm.telemetryHub.fullReportClicked).not.toHaveBeenCalled();

      wrapper.findComponentByTestId('extension-actions-button').vm.$emit('click');
      await nextTick();
      expect(wrapper.vm.telemetryHub.fullReportClicked).toHaveBeenCalledTimes(1);
    });
  });

  describe('telemetry - disabled', () => {
    beforeEach(() => {
      createComponent({
        propsData: {
          isCollapsible: true,
          telemetry: false,
        },
      });
    });

    it('should not call create a telemetry hub', () => {
      expect(wrapper.vm.telemetryHub).toBe(null);
    });
  });

  describe('dynamic content', () => {
    const content = [
      {
        id: 'row-id',
        header: ['This is a header', 'This is a subheader'],
        text: 'Main text for the row',
        subtext: 'Optional: Smaller sub-text to be displayed below the main text',
      },
    ];

    beforeEach(async () => {
      await createComponent({
        mountFn: mountExtended,
        propsData: {
          isCollapsible: true,
          content,
        },
      });
    });

    it('uses a dynamic scroller to show the items', async () => {
      findToggleButton().vm.$emit('click');
      await waitForPromises();
      expect(findDynamicScroller().props('items')).toEqual(content);
    });

    it('renders the dynamic content inside the dynamic scroller', async () => {
      findToggleButton().vm.$emit('click');
      await waitForPromises();
      expect(wrapper.findByText('Main text for the row').exists()).toBe(true);
    });
  });

  describe('loading states', () => {
    describe('when loadingState is status_icon', () => {
      beforeEach(async () => {
        await createComponent({
          propsData: {
            loadingState: 'status_icon',
          },
        });
      });

      it('shows loading icon', () => {
        expect(findStatusIcon().props('isLoading')).toBe(true);
      });
    });

    describe('when loadingState is collapsed', () => {
      beforeEach(async () => {
        await createComponent({
          propsData: {
            loadingState: 'collapsed',
            loadingText: 'Custom loading text',
          },
        });
      });

      it('shows loading text', () => {
        expect(wrapper.text()).toContain('Custom loading text');
      });
    });

    it('emits is-loading event once the loading state changes', async () => {
      const fetchCollapsedData = jest
        .fn()
        .mockReturnValue(Promise.resolve({ headers: {}, status: HTTP_STATUS_OK, data: {} }));

      createComponent({ propsData: { fetchCollapsedData } });

      expect(wrapper.emitted('is-loading')).toBeUndefined();

      await waitForPromises();
      expect(wrapper.emitted('is-loading')).toEqual([[false]]);
    });
  });

  describe('error handling', () => {
    describe('when the custom error text is provided', () => {
      beforeEach(() => {
        createComponent({
          propsData: {
            hasError: true,
            errorText: 'Custom error message',
          },
        });
      });

      it('displays custom error text', () => {
        expect(wrapper.findByText('Custom error message').exists()).toBe(true);
      });
    });

    describe('when there is a summary error', () => {
      beforeEach(async () => {
        createComponent({
          propsData: {
            fetchCollapsedData: jest.fn().mockRejectedValue('Error'),
          },
        });

        await waitForPromises();
      });

      it('shows failed status icon', () => {
        expect(findStatusIcon().props('iconName')).toBe('failed');
      });
    });

    describe('when expanded data fetch fails', () => {
      beforeEach(async () => {
        const fetchExpandedData = jest.fn().mockRejectedValue('Expanded error');

        await createComponent({
          propsData: {
            isCollapsible: true,
            fetchExpandedData,
          },
        });

        findToggleButton().vm.$emit('click');
        await waitForPromises();
      });

      it('displays content error', () => {
        expect(wrapper.findByText('Failed to load').exists()).toBe(true);
      });
    });
  });

  describe('widget name validation', () => {
    it('accepts valid widget names starting with Widget', () => {
      expect(() => {
        assertProps(Widget, { widgetName: 'WidgetSecurity', isCollapsible: false });
      }).not.toThrow();
    });

    it('rejects widget names not starting with Widget', () => {
      expect(() => {
        assertProps(Widget, { widgetName: 'SecurityWidget' });
      }).toThrow();
    });
  });

  describe('poll management', () => {
    it('stops polling once the component is unmounted', async () => {
      const fetchCollapsedData = jest.fn().mockReturnValue(
        Promise.resolve({
          headers: { 'POLL-INTERVAL': 3000 },
          status: HTTP_STATUS_OK,
          data: {},
        }),
      );

      createComponent({ propsData: { fetchCollapsedData } });

      // Poll 10 times
      for (let i = 0; i < 10; i += 1) {
        expect(fetchCollapsedData).toHaveBeenCalledTimes(i + 1);
        // eslint-disable-next-line no-await-in-loop
        await waitForPromises();
        jest.advanceTimersByTime(3000);
      }

      fetchCollapsedData.mockClear();

      wrapper.destroy();

      // Wait another round
      await waitForPromises();
      jest.advanceTimersByTime(3000);

      expect(fetchCollapsedData).not.toHaveBeenCalled();
    });
  });

  describe('when rendered as a row (level 2)', () => {
    const createRow = (propsData = {}) =>
      createComponent({
        propsData: {
          level: 2,
          summary: { title: 'Code Quality scans detected 13 findings' },
          statusIconName: 'warning',
          actionButtons: [{ text: 'View report', href: '/reports/code-quality' }],
          ...propsData,
        },
      });

    it('renders a content row instead of a section, with one status icon', async () => {
      await createRow();

      expect(wrapper.findComponent(WidgetContentRow).exists()).toBe(true);
      expect(wrapper.findByTestId('widget-extension').exists()).toBe(false);
      expect(wrapper.findByTestId('widget-extension-row-summary').text()).toBe(
        'Code Quality scans detected 13 findings',
      );
      expect(wrapper.findAllComponents(StatusIcon)).toHaveLength(1);
    });

    it('has no toggle and no expanded section even if collapsible', async () => {
      await createRow({ isCollapsible: true });

      expect(findToggleButton().exists()).toBe(false);
      expect(findExpandedSection().exists()).toBe(false);
    });

    describe('when the fetch failed', () => {
      beforeEach(async () => {
        await createRow({ hasError: true, errorText: 'Failed to load the report' });
      });

      it('shows the error text', () => {
        expect(wrapper.findByTestId('widget-extension-row-summary').text()).toBe(
          'Failed to load the report',
        );
      });
    });

    it('shows the loading text while the collapsed data is still loading', async () => {
      createRow({ fetchCollapsedData: () => new Promise(() => {}) });
      await nextTick();

      expect(wrapper.findByTestId('widget-extension-row-summary').text()).toBe('Loading widget');
    });

    it('still fetches its collapsed data', async () => {
      const fetchCollapsedData = jest
        .fn()
        .mockResolvedValue({ headers: {}, status: HTTP_STATUS_OK });

      await createRow({ fetchCollapsedData });

      expect(fetchCollapsedData).toHaveBeenCalled();
    });
  });
});
