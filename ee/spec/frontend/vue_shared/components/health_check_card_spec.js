import { GlAnimatedChevronRightDownIcon, GlCollapse, GlExperimentBadge } from '@gitlab/ui';
import { parseBoolean } from '@gitlab/frontend-utils';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import HealthCheckCard from 'ee/vue_shared/components/health_check_card.vue';

describe('HealthCheckCard', () => {
  let wrapper;

  const findGlCollapse = () => wrapper.findComponent(GlCollapse);
  const findExpandButton = () => wrapper.findComponentByTestId('health-check-card-expand-button');
  const findExpandIcon = () => wrapper.findComponent(GlAnimatedChevronRightDownIcon);
  const findIcon = () => wrapper.findComponentByTestId('health-check-card-icon');
  const findTitle = () => wrapper.findByTestId('health-check-card-title');
  const findExpandText = () => wrapper.findByTestId('health-check-card-expand-text');

  const createComponent = ({ props = {}, slots = {} } = {}) => {
    wrapper = mountExtended(HealthCheckCard, {
      propsData: {
        title: 'Some check',
        icon: 'status-health',
        contentId: 'some-check-results',
        expanded: false,
        ...props,
      },
      slots,
    });
  };

  it('renders the title and icon', () => {
    createComponent({ props: { icon: 'check-circle-filled', iconVariant: 'success' } });

    expect(findTitle().text()).toBe('Some check');
    expect(findIcon().props('name')).toBe('check-circle-filled');
    expect(findIcon().props('variant')).toBe('success');
  });

  describe('when icon is not provided', () => {
    beforeEach(() => {
      createComponent({ props: { icon: null } });
    });

    it('does not render the icon', () => {
      expect(findIcon().exists()).toBe(false);
    });
  });

  describe('when titleMuted is true', () => {
    beforeEach(() => {
      createComponent({ props: { titleMuted: true } });
    });

    it('mutes the title', () => {
      expect(findTitle().classes()).toContain('gl-text-subtle');
    });
  });

  describe('when titleMuted is false', () => {
    beforeEach(() => {
      createComponent({ props: { titleMuted: false } });
    });

    it('does not mute the title', () => {
      expect(findTitle().classes()).not.toContain('gl-text-subtle');
    });
  });

  it('renders the actions slot in the header', () => {
    createComponent({ slots: { actions: '<button data-testid="my-action">Run</button>' } });

    expect(wrapper.findByTestId('my-action').exists()).toBe(true);
  });

  it('renders the expand-text slot and the beta badge', () => {
    createComponent({ slots: { 'expand-text': 'Ready to run' } });

    expect(findExpandText().text()).toBe('Ready to run');
    expect(wrapper.findComponent(GlExperimentBadge).props('type')).toBe('beta');
  });

  it('renders the default slot inside the collapse', () => {
    createComponent({ slots: { default: '<div data-testid="my-body">Body</div>' } });

    expect(findGlCollapse().find('[data-testid="my-body"]').exists()).toBe(true);
  });

  describe('when collapsed', () => {
    beforeEach(() => {
      createComponent({ props: { expanded: false } });
    });

    it('renders the collapse as not visible', () => {
      expect(findGlCollapse().props('visible')).toBe(false);
    });

    it('renders the expand button as collapsed', () => {
      expect(
        findExpandIcon().props('isOn') ?? parseBoolean(findExpandIcon().attributes('is-on')),
      ).toBe(false);
      expect(findExpandButton().attributes('aria-label')).toBe('Show results');
      expect(findExpandButton().attributes('aria-expanded')).toBe('false');
      expect(findExpandButton().attributes('aria-controls')).toBe('some-check-results');
    });

    it('does not render the footer slot', () => {
      createComponent({
        props: { expanded: false },
        slots: { footer: '<div data-testid="my-footer">Footer</div>' },
      });

      expect(wrapper.findByTestId('my-footer').exists()).toBe(false);
    });
  });

  describe('when expanded', () => {
    beforeEach(() => {
      createComponent({ props: { expanded: true } });
    });

    it('renders the collapse as visible', () => {
      expect(findGlCollapse().props('visible')).toBe(true);
    });

    it('renders the expand button as expanded', () => {
      expect(
        findExpandIcon().props('isOn') ?? parseBoolean(findExpandIcon().attributes('is-on')),
      ).toBe(true);
      expect(findExpandButton().attributes('aria-label')).toBe('Hide results');
    });

    it('renders the footer slot', () => {
      createComponent({
        props: { expanded: true },
        slots: { footer: '<div data-testid="my-footer">Footer</div>' },
      });

      expect(wrapper.findByTestId('my-footer').exists()).toBe(true);
    });
  });

  describe('when the expand button is clicked', () => {
    beforeEach(async () => {
      createComponent();

      await findExpandButton().trigger('click');
    });

    it('emits toggle', () => {
      expect(wrapper.emitted('toggle')).toHaveLength(1);
    });
  });

  it('does not disable the expand button by default', () => {
    createComponent();

    expect(findExpandButton().props('disabled')).toBe(false);
  });

  describe('when expandDisabled is true', () => {
    beforeEach(() => {
      createComponent({ props: { expandDisabled: true } });
    });

    it('disables the expand button', () => {
      expect(findExpandButton().props('disabled')).toBe(true);
    });
  });
});
