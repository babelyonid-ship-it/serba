import { nextTick } from 'vue';
import {
  GlButton,
  GlIcon,
  GlBadge,
  GlAnimatedChevronLgDownUpIcon,
  GlAnimatedChevronLgRightDownIcon,
} from '@gitlab/ui';
import { parseBoolean } from '@gitlab/frontend-utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import { useLocalStorageSpy } from 'helpers/local_storage_helper';

describe('CRUD Component', () => {
  useLocalStorageSpy();

  let wrapper;

  const createComponent = (propsData, slots = {}) => {
    wrapper = shallowMountExtended(CrudComponent, {
      propsData: {
        title: 'CRUD Component title',
        ...propsData,
      },
      scopedSlots: {
        ...slots,
      },
      stubs: { GlButton, GlIcon, GlBadge },
    });
  };

  const findTitle = () => wrapper.findByTestId('crud-title');
  const findHeader = () => wrapper.findByTestId('crud-header');
  const findDescription = () => wrapper.findByTestId('crud-description');
  const findCount = () => wrapper.findByTestId('crud-count');
  const findIcon = () => wrapper.findComponent(GlIcon);
  const findFormToggle = () => wrapper.findComponentByTestId('crud-form-toggle');
  const findActions = () => wrapper.findByTestId('crud-actions');
  const findForm = () => wrapper.findByTestId('crud-form');
  const findSkeletonLoader = () => wrapper.findByTestId('crud-loading');
  const findEmpty = () => wrapper.findByTestId('crud-empty');
  const findBody = () => wrapper.findByTestId('crud-body');
  const findFooter = () => wrapper.findByTestId('crud-footer');
  const findPagination = () => wrapper.findByTestId('crud-pagination');
  const findCollapseToggle = () => wrapper.findComponentByTestId('crud-collapse-toggle');
  const findChevronIcon = () => wrapper.findComponent(GlAnimatedChevronLgDownUpIcon);
  const findRightDownChevronIcon = () => wrapper.findComponent(GlAnimatedChevronLgRightDownIcon);

  afterEach(() => {
    localStorage.clear();
  });

  it('renders title', () => {
    createComponent();

    expect(findTitle().text()).toBe('CRUD Component title');
  });

  it('renders title as h2 by default', () => {
    createComponent();

    expect(findTitle().element.tagName).toBe('H2');
  });

  it('renders title with the specified titleTag', () => {
    createComponent({ titleTag: 'h3' });

    expect(findTitle().element.tagName).toBe('H3');
  });

  describe('when titleTag is div', () => {
    beforeEach(() => {
      createComponent({ titleTag: 'div' });
    });

    it('renders title as a div', () => {
      expect(findTitle().element.tagName).toBe('DIV');
    });
  });

  it('renders the element specified by the containerTag prop', () => {
    createComponent({ containerTag: 'span' });
    expect(wrapper.element.tagName).toBe('SPAN');
  });

  it('renders `title` slot', () => {
    createComponent({}, { title: '<p>Title slot</p>' });

    expect(findTitle().text()).toBe('Title slot');
  });

  it('renders description', () => {
    createComponent({ description: 'Description' });

    expect(findDescription().text()).toBe('Description');
  });

  it('renders `description` slot', () => {
    createComponent({}, { description: '<p>Description slot</p>' });

    expect(findDescription().text()).toBe('Description slot');
  });

  describe('when count does not exist', () => {
    beforeEach(() => {
      createComponent({ icon: 'rocket' });
    });

    it('renders count and icon appropriately', () => {
      expect(findCount().text()).toBe('0');
      expect(findIcon().props('name')).toBe('rocket');
    });
  });

  describe('when count exists', () => {
    beforeEach(() => {
      createComponent({ count: 99, icon: 'rocket' });
    });

    it('renders count and icon appropriately', () => {
      expect(findCount().text()).toBe('99');
      expect(findIcon().props('name')).toBe('rocket');
    });
  });

  it('renders `count` slot', () => {
    createComponent({}, { count: '<p>Count slot</p>' });

    expect(findCount().text()).toBe('Count slot');
  });

  it('renders `actions` slot', () => {
    createComponent({}, { actions: '<p>Actions slot</p>' });

    expect(findActions().text()).toBe('Actions slot');
  });

  it('renders and shows `form` slot', async () => {
    createComponent({ toggleText: 'Form action toggle' }, { form: '<p>Form slot</p>' });

    expect(findForm().exists()).toBe(false);
    expect(findFormToggle().text()).toBe('Form action toggle');

    findFormToggle().vm.$emit('click');
    await nextTick();

    expect(findFormToggle().exists()).toBe(false);
    expect(findForm().text()).toBe('Form slot');
  });

  it("doesn't render content while loading", () => {
    createComponent({ isLoading: true }, { default: '<p>Body slot</p>' });

    expect(findSkeletonLoader().exists()).toBe(true);
    expect(findCount().exists()).toBe(false);
    expect(findIcon().exists()).toBe(false);
    expect(findBody().text()).toBe('');
  });

  it('renders `empty` slot', () => {
    createComponent({}, { empty: '<span>Empty message</span>' });

    expect(findSkeletonLoader().exists()).toBe(false);
    expect(findEmpty().text()).toBe('Empty message');
  });

  it('renders `body` slot', () => {
    createComponent({}, { default: '<p>Body slot</p>' });

    expect(findSkeletonLoader().exists()).toBe(false);
    expect(findBody().text()).toBe('Body slot');
  });

  it('renders `footer` slot', () => {
    createComponent({}, { footer: '<p>Footer slot</p>' });

    expect(findFooter().text()).toBe('Footer slot');
  });

  it('renders `pagination` slot', () => {
    createComponent({}, { default: '<p>Body slot</p>', pagination: '<p>Pagination slot</p>' });

    expect(findPagination().text()).toBe('Pagination slot');
  });

  describe('with custom classes', () => {
    const classesArr = ['my-class1', 'my-class2'];
    const classesObj = { 'my-class1': true, 'my-class2': true };
    const classesStr = 'my-class1 my-class2';
    const expectedClasses = expect.arrayContaining(['my-class1', 'my-class2']);

    describe.each`
      type           | classes
      ${'an array'}  | ${classesArr}
      ${'an object'} | ${classesObj}
      ${'a string'}  | ${classesStr}
    `('with classes as $type', ({ classes }) => {
      it('header', () => {
        createComponent({ headerClass: classes });

        expect(findHeader().classes()).toEqual(expectedClasses);
      });

      it('title', () => {
        createComponent({ titleClass: classes });

        expect(findTitle().classes()).toEqual(expectedClasses);
      });

      it('body', () => {
        createComponent({ bodyClass: classes });

        expect(findBody().classes()).toEqual(expectedClasses);
      });

      it('footer', () => {
        createComponent({ footerClass: classes }, { footer: '<p>Footer slot</p>' });

        expect(findFooter().classes()).toEqual(expectedClasses);
      });
    });
  });

  describe('with persistCollapsedState=true', () => {
    describe('when the localStorage key is undefined', () => {
      beforeEach(() => {
        createComponent(
          {
            isCollapsible: true,
            persistCollapsedState: true,
            anchorId: 'test-anchor',
            toggleText: 'Form action toggle',
          },
          { default: '<p>Body slot</p>' },
        );
      });

      it('the collapsible area is not collapsed initially', () => {
        expect(findBody().text()).toBe('Body slot');
      });

      it('toggles the collapsible area and sets the localStorage key to true', async () => {
        findCollapseToggle().vm.$emit('click');
        await nextTick();

        expect(localStorage.setItem).toHaveBeenCalledWith('crud-collapse-test-anchor', true);
        expect(findBody().isVisible()).toBe(false);
      });

      it('does not emit an event on mounted', () => {
        expect(wrapper.emitted('collapsed')).toBeUndefined();
        expect(wrapper.emitted('expanded')).toBeUndefined();
      });
    });

    describe('when the localStorage key is true', () => {
      beforeEach(() => {
        localStorage.setItem('crud-collapse-test-anchor', 'true');
        createComponent(
          {
            isCollapsible: true,
            persistCollapsedState: true,
            anchorId: 'test-anchor',
            toggleText: 'Form action toggle',
          },
          { default: '<p>Body slot</p>' },
        );
      });

      it('the collapsible area is collapsed initially', () => {
        expect(findBody().isVisible()).toBe(false);
      });

      it('emits an event on mounted', () => {
        expect(wrapper.emitted('collapsed').at(0)).toEqual([]);
        expect(wrapper.emitted('expanded')).toBeUndefined();
      });

      it('toggles the collapsible area and sets the localStorage key to false', async () => {
        findCollapseToggle().vm.$emit('click');
        await nextTick();

        expect(localStorage.setItem).toHaveBeenCalledWith('crud-collapse-test-anchor', false);
        expect(findBody().text()).toBe('Body slot');
      });
    });

    describe('when the localStorage key is false', () => {
      beforeEach(() => {
        localStorage.setItem('crud-collapse-test-anchor', 'false');
        createComponent(
          {
            isCollapsible: true,
            persistCollapsedState: true,
            anchorId: 'test-anchor',
            toggleText: 'Form action toggle',
          },
          { default: '<p>Body slot</p>' },
        );
      });

      it('emits an event on mounted', () => {
        expect(wrapper.emitted('collapsed')).toBeUndefined();
        expect(wrapper.emitted('expanded').at(0)).toEqual([]);
      });
    });
  });

  describe('isCollapsible', () => {
    it('renders collapsible toggle', () => {
      createComponent({ isCollapsible: true }, { default: '<p>Body slot</p>' });

      expect(findCollapseToggle().exists()).toBe(true);
      // Vue compat doesn't know about component props if it extends other component
      expect(
        findChevronIcon().props('isOn') ?? parseBoolean(findChevronIcon().attributes('is-on')),
      ).toBe(true);
    });

    describe('with plainToggle', () => {
      describe.each`
        collapsed | isOn
        ${true}   | ${false}
        ${false}  | ${true}
      `('when collapsed=$collapsed', ({ collapsed, isOn }) => {
        beforeEach(() => {
          createComponent({ isCollapsible: true, collapsed, plainToggle: true });
        });

        it(`renders the right/down chevron with isOn=${isOn}`, () => {
          expect(
            findRightDownChevronIcon().props('isOn') ??
              parseBoolean(findRightDownChevronIcon().attributes('is-on')),
          ).toBe(isOn);
          expect(findChevronIcon().exists()).toBe(false);
          expect(findCollapseToggle().element.parentElement.classList).not.toContain('gl-border-l');
        });
      });
    });

    it('renders the divider and animated chevron by default', () => {
      createComponent({ isCollapsible: true });

      expect(findCollapseToggle().element.parentElement.classList).toContain('gl-border-l');
      expect(findChevronIcon().exists()).toBe(true);
    });

    it('click on toggle hides content', async () => {
      createComponent({ isCollapsible: true }, { default: '<p>Body slot</p>' });

      expect(findBody().isVisible()).toBe(true);

      await findCollapseToggle().vm.$emit('click');

      expect(findBody().isVisible()).toBe(false);
      // Vue compat doesn't know about component props if it extends other component
      expect(
        findChevronIcon().props('isOn') ?? parseBoolean(findChevronIcon().attributes('is-on')),
      ).toBe(false);
    });

    it('`collapsed` hides content by default', () => {
      createComponent({ isCollapsible: true, collapsed: true }, { default: '<p>Body slot</p>' });

      expect(findBody().isVisible()).toBe(false);
    });

    describe('when clicked on a collapsed toggle', () => {
      beforeEach(async () => {
        createComponent({ isCollapsible: true, collapsed: true }, { default: '<p>Body slot</p>' });

        await findCollapseToggle().vm.$emit('click');
      });

      it('emits `expanded`', () => {
        expect(wrapper.emitted('expanded')).toStrictEqual([[]]);
      });

      it('emits `click-expanded`, allowing for click tracking', () => {
        expect(wrapper.emitted('click-expanded')).toStrictEqual([[]]);
      });
    });

    describe('when clicked on an expanded toggle', () => {
      beforeEach(async () => {
        createComponent({ isCollapsible: true }, { default: '<p>Body slot</p>' });

        await findCollapseToggle().vm.$emit('click');
      });

      it('emits `collapsed`', () => {
        expect(wrapper.emitted('collapsed')).toStrictEqual([[]]);
      });

      it('emits `click-collapsed`, allowing for click tracking', () => {
        expect(wrapper.emitted('click-collapsed')).toStrictEqual([[]]);
      });
    });
  });

  describe('collapsed content', () => {
    describe('when collapsed', () => {
      beforeEach(async () => {
        createComponent({ isCollapsible: true }, { default: '<p>Body slot</p>' });

        await findCollapseToggle().vm.$emit('click');
      });

      it('keeps content in DOM', () => {
        expect(findBody().exists()).toBe(true);
        expect(findBody().isVisible()).toBe(false);
      });
    });

    describe('when initially collapsed', () => {
      beforeEach(() => {
        createComponent({ isCollapsible: true, collapsed: true }, { default: '<p>Body slot</p>' });
      });

      it('keeps content in DOM', () => {
        expect(findBody().exists()).toBe(true);
        expect(findBody().isVisible()).toBe(false);
      });
    });

    describe('when expanded', () => {
      beforeEach(async () => {
        createComponent({ isCollapsible: true, collapsed: true }, { default: '<p>Body slot</p>' });

        await findCollapseToggle().vm.$emit('click');
      });

      it('shows content', () => {
        expect(findBody().exists()).toBe(true);
        expect(findBody().isVisible()).toBe(true);
      });
    });
  });

  describe('default slot', () => {
    it('passes the showForm function to the default slot', () => {
      const defaultSlot = jest.fn();
      createComponent({}, { default: defaultSlot });

      expect(defaultSlot).toHaveBeenCalledWith(
        expect.objectContaining({ showForm: wrapper.vm.showForm }),
      );
    });
  });

  describe('actions slot', () => {
    it('passes the showForm function to the actions slot', () => {
      const actionsSlot = jest.fn();
      createComponent({}, { actions: actionsSlot });

      expect(actionsSlot).toHaveBeenCalledWith(
        expect.objectContaining({ showForm: wrapper.vm.showForm }),
      );
    });
  });

  describe('showZeroCount prop', () => {
    describe('when count is falsy and showZeroCount is true', () => {
      beforeEach(() => {
        createComponent({ showZeroCount: true, count: null });
      });

      it('displays "0"', () => {
        expect(findCount().text()).toBe('0');
      });
    });

    describe('when count is falsy and showZeroCount is false', () => {
      beforeEach(() => {
        createComponent({ showZeroCount: false, count: null });
      });

      it('does not display count', () => {
        expect(findCount().exists()).toBe(false);
      });
    });

    describe('when count is 0 and showZeroCount is true', () => {
      beforeEach(() => {
        createComponent({ showZeroCount: true, count: 0 });
      });

      it('displays "0" as string', () => {
        expect(findCount().text()).toBe('0');
      });
    });

    describe('when count exists regardless of showZeroCount', () => {
      beforeEach(() => {
        createComponent({ showZeroCount: true, count: 5 });
      });

      it('displays regular count', () => {
        expect(findCount().text()).toBe('5');
      });
    });
  });
});
