import { GlIcon, GlTooltip, GlLink, GlTruncate } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemAttribute from '~/vue_shared/components/work_item_attribute.vue';

describe('WorkItemAttribute Component', () => {
  let wrapper;

  const createComponent = (propsData = {}, scopedSlots = {}) => {
    wrapper = shallowMountExtended(WorkItemAttribute, {
      propsData,
      scopedSlots,
      stubs: { GlTooltip, GlIcon, GlLink, GlTruncate },
    });
  };

  const findWrapper = () => wrapper.findComponent({ ref: 'wrapperRef' });
  const findIcon = () => wrapper.findComponent(GlIcon);
  const findTooltip = () => wrapper.findComponent(GlTooltip);
  const findLink = () => wrapper.findComponent(GlLink);
  const findTruncate = () => wrapper.findComponent(GlTruncate);

  it('renders the wrapper component with correct class and attributes', () => {
    createComponent({
      wrapperComponent: 'div',
      wrapperComponentClass: 'custom-class',
      anchorId: 'test-id',
    });

    const wrapperEl = findWrapper();
    expect(wrapperEl.exists()).toBe(true);
    expect(wrapperEl.classes()).toContain('custom-class');
    expect(wrapperEl.attributes('data-testid')).toBe('test-id');
  });

  describe('when no props are provided', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the default wrapper component', () => {
      const wrapperEl = findWrapper();
      expect(wrapperEl.exists()).toBe(true);
      expect(wrapperEl.element.tagName.toLowerCase()).toBe('span');
    });
  });

  describe('when `iconName` is provided', () => {
    beforeEach(() => {
      createComponent({
        iconName: 'rocket',
        iconClass: 'custom-icon-class',
        anchorId: 'test-anchor',
      });
    });

    it('renders the icon with correct props', () => {
      const icon = findIcon();
      expect(icon.exists()).toBe(true);
      expect(icon.props('name')).toBe('rocket');
      expect(icon.classes()).toContain('custom-icon-class');
      expect(icon.attributes('data-testid')).toBe('test-anchor-icon');
    });
  });

  it('does not render the icon if `iconName` is not provided', () => {
    createComponent();

    expect(findIcon().exists()).toBe(false);
  });

  describe('when `title` is provided and no slot is used', () => {
    beforeEach(() => {
      createComponent({
        title: 'Test Title',
        titleComponentClass: 'title-class',
        anchorId: 'test-anchor',
      });
    });

    it('renders the title text', () => {
      const titleEl = findTruncate();
      expect(titleEl.exists()).toBe(true);
      expect(titleEl.props('text')).toBe('Test Title');
      expect(titleEl.attributes('data-testid')).toBe('test-anchor-title');
    });
  });

  it('renders the title slot if provided', () => {
    createComponent({}, { title: '<span>Slot Title</span>' });

    expect(wrapper.find('span').text()).toBe('Slot Title');
  });

  describe('when `tooltipText` is provided', () => {
    beforeEach(() => {
      createComponent({ tooltipText: 'Tooltip content', tooltipPlacement: 'top' });
    });

    it('renders the tooltip with correct text', () => {
      const tooltip = findTooltip();
      expect(tooltip.exists()).toBe(true);
      expect(tooltip.props('placement')).toBe('top');
      expect(tooltip.text()).toBe('Tooltip content');
    });
  });

  it('renders the tooltip slot if provided', () => {
    createComponent({}, { 'tooltip-text': '<span>Slot Tooltip</span>' });

    const tooltip = findTooltip();
    expect(tooltip.exists()).toBe(true);
    expect(tooltip.text()).toBe('Slot Tooltip');
  });

  it('binds the tooltip target correctly', () => {
    createComponent();

    const tooltip = findTooltip();
    expect(tooltip.props('target')()).toBe(findWrapper().element);
  });

  describe('`isLink` prop', () => {
    describe('when `isLink` is true', () => {
      beforeEach(() => {
        createComponent({ isLink: true, href: 'https://example.com' });
      });

      it('renders GlLink component instead of span', () => {
        const wrapperEl = findWrapper();
        expect(wrapperEl.exists()).toBe(true);
        expect(wrapperEl.attributes('href')).toBe('https://example.com');
      });
    });

    describe('when `isLink` is false', () => {
      beforeEach(() => {
        createComponent({ isLink: false });
      });

      it('does not render GlLink', () => {
        const wrapperEl = findWrapper();
        expect(wrapperEl.exists()).toBe(true);
        expect(wrapperEl.element.tagName.toLowerCase()).toBe('span');
      });
    });

    it('renders the wrapper component inside the GlLink', () => {
      createComponent({ isLink: true, href: 'https://example.com' });

      const wrapperEl = findWrapper();
      expect(wrapperEl.exists()).toBe(true);
      expect(wrapperEl.element.tagName.toLowerCase()).toBe('a');
    });
  });

  describe('click events', () => {
    describe('when clicked', () => {
      const mockEvent = {
        stopPropagation: jest.fn(),
      };

      beforeEach(() => {
        createComponent({ isLink: true });
        wrapper.vm.$emit('click', mockEvent);
      });

      it('emits click event', () => {
        expect(wrapper.emitted().click).toHaveLength(1);
        expect(wrapper.emitted().click[0][0]).toBe(mockEvent);
      });
    });

    describe('when the link is clicked and href is provided', () => {
      const mockEvent = {
        stopPropagation: jest.fn(),
      };

      beforeEach(() => {
        createComponent({ isLink: true, href: 'https://example.com' });
        findLink().vm.$emit('click', mockEvent);
      });

      it('stops event propagation', () => {
        expect(mockEvent.stopPropagation).toHaveBeenCalled();
      });
    });

    describe('when clicked and href is not provided', () => {
      const mockEvent = {
        stopPropagation: jest.fn(),
      };

      beforeEach(() => {
        createComponent({ isLink: true });

        wrapper.vm.$emit('click', mockEvent);
      });

      it('does not stop propagation', () => {
        expect(mockEvent.stopPropagation).not.toHaveBeenCalled();
      });
    });
  });

  describe('when the icon slot is provided', () => {
    beforeEach(() => {
      createComponent({}, { icon: '<gl-icon name="rocket"></gl-icon>' });
    });

    it('renders icon slot', () => {
      const slotIcon = wrapper.findComponent(GlIcon);
      expect(slotIcon.exists()).toBe(true);
      expect(slotIcon.props('name')).toBe('rocket');
    });
  });

  describe('when the tooltip slot is provided', () => {
    beforeEach(() => {
      createComponent({}, { 'tooltip-text': '<span>Custom Tooltip</span>' });
    });

    it('renders tooltip slot', () => {
      const tooltip = findTooltip();
      expect(tooltip.exists()).toBe(true);
      expect(tooltip.text()).toBe('Custom Tooltip');
    });
  });

  describe('when `srOnlyText` is provided', () => {
    beforeEach(() => {
      createComponent({ srOnlyText: 'Due date (overdue)', anchorId: 'test-anchor' });
    });

    it('renders a visually hidden span with the text', () => {
      const srOnlyEl = wrapper.findByTestId('test-anchor-sr-only');
      expect(srOnlyEl.classes()).toContain('gl-sr-only');
      expect(srOnlyEl.text()).toBe('Due date (overdue)');
    });
  });

  describe('when `srOnlyText` is not provided', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not render a visually hidden span', () => {
      expect(wrapper.find('.gl-sr-only').exists()).toBe(false);
    });
  });

  describe('when `popoverAttributes` is provided', () => {
    const popoverAttributes = {
      'data-reference-type': 'milestone',
      'data-placement': 'top',
      'data-milestone': 1,
    };

    beforeEach(() => {
      createComponent({ popoverAttributes });
    });

    it('does not render tooltip', () => {
      expect(findTooltip().exists()).toBe(false);
    });

    it('binds popover attributes to the wrapper element', () => {
      expect(findWrapper().attributes()).toMatchObject({
        'data-reference-type': 'milestone',
        'data-placement': 'top',
        'data-milestone': '1',
      });
    });
  });
});
