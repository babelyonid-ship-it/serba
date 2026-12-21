import { GlPopover } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import GroupCapabilitiesIndicator from 'ee/security_inventory/components/group_capabilities_indicator.vue';
import SegmentedBar from 'ee/security_inventory/components/segmented_bar.vue';

describe('GroupCapabilitiesIndicator', () => {
  let wrapper;

  const createComponent = (counters = {}, analyzerStatuses, projectsCount) => {
    wrapper = shallowMountExtended(GroupCapabilitiesIndicator, {
      propsData: {
        item: {
          path: 'sub',
          projectsCount,
          analyzerStatuses: analyzerStatuses ?? [{ totalProjectsCount: 7 }],
          triageAndRemediationCoverageCounters: {
            enabledCount: 3,
            flowMissingCount: 1,
            ...counters,
          },
        },
      },
    });
  };

  const findBar = () => wrapper.findComponent(SegmentedBar);
  const findPopover = () => wrapper.findComponent(GlPopover);
  const findRow = (key) => wrapper.findByTestId(`capabilities-row-${key}`);

  it('renders the label under the bar', () => {
    createComponent();

    expect(wrapper.findByTestId('capabilities-label').text()).toBe('Automated Triage');
  });

  it('opens the popover on hover and focus', () => {
    createComponent();

    expect(findPopover().props()).toMatchObject({
      target: 'capabilities-sub-bar',
      title: 'Automated Triage and Remediation',
      triggers: 'hover focus',
    });
  });

  it('renders a bar segment per status in order', () => {
    createComponent();

    expect(
      findBar()
        .props('segments')
        .map(({ count }) => count),
    ).toEqual([2, 1, 4]);
  });

  describe('with needsAttentionCount and notEnabledCount', () => {
    beforeEach(() => {
      createComponent({
        enabledCount: 3,
        needsAttentionCount: 2,
        notEnabledCount: 5,
      });
    });

    it('renders a bar segment per status from the returned counts', () => {
      expect(
        findBar()
          .props('segments')
          .map(({ count }) => count),
      ).toEqual([3, 2, 5]);
    });

    it('renders each row with the direct count', () => {
      expect(findRow('enabled').text()).toContain('3 projects');
      expect(findRow('needsAttention').text()).toContain('2 projects');
      expect(findRow('notEnabled').text()).toContain('5 projects');
    });

    describe('when fields are null from an older backend', () => {
      beforeEach(() => {
        createComponent({
          enabledCount: 3,
          needsAttentionCount: null,
          notEnabledCount: null,
          flowMissingCount: 1,
        });
      });

      it('falls back to the computed counts', () => {
        expect(
          findBar()
            .props('segments')
            .map(({ count }) => count),
        ).toEqual([2, 1, 4]);
      });
    });
  });

  it.each`
    key                 | text                           | icon
    ${'enabled'}        | ${'Enabled 2 projects'}        | ${'check-circle-filled'}
    ${'needsAttention'} | ${'Needs attention 1 project'} | ${'status-alert'}
    ${'notEnabled'}     | ${'Not enabled 4 projects'}    | ${'clear'}
  `('renders the $key row with its icon and count', ({ key, text, icon }) => {
    createComponent();

    expect(findRow(key).text().replace(/\s+/g, ' ')).toBe(text);
    expect(findRow(key).findComponent({ name: 'GlIcon' }).props('name')).toBe(icon);
  });

  it('treats missing counts as zero', () => {
    createComponent({ enabledCount: undefined, flowMissingCount: undefined });

    expect(findRow('enabled').text()).toContain('0 projects');
    expect(findRow('needsAttention').text()).toContain('0 projects');
  });

  describe('without analyzer statuses', () => {
    it('falls back to the direct projects count for the total', () => {
      createComponent({ enabledCount: 1, flowMissingCount: 0 }, [], 3);

      expect(findRow('notEnabled').text()).toContain('2 projects');
    });

    describe('when the total is unknown', () => {
      beforeEach(() => {
        createComponent({}, []);
      });

      it('shows no projects as not enabled', () => {
        expect(findRow('notEnabled').text()).toContain('0 projects');
      });
    });
  });

  it('renders a labelled button as the popover target', () => {
    createComponent();

    const button = wrapper.findByTestId('capabilities-button');

    expect(button.element.tagName).toBe('BUTTON');
    expect(button.attributes()).toMatchObject({
      id: 'capabilities-sub-bar',
      'aria-labelledby': 'capabilities-sub-label',
    });
  });

  it('renders the bar without a tab stop', () => {
    createComponent();

    expect(findBar().attributes('tabindex')).toBeUndefined();
  });
});
