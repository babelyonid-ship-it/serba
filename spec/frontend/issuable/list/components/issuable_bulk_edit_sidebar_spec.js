import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import IssuableBulkEditSidebar from '~/issuable/list/components/issuable_bulk_edit_sidebar.vue';

const createComponent = ({ expanded = true } = {}) =>
  shallowMount(IssuableBulkEditSidebar, {
    propsData: {
      expanded,
    },
    slots: {
      'bulk-edit-actions': `
        <button class="js-edit-issuables">Edit issuables</button>
      `,
      'sidebar-items': `
        <button class="js-sidebar-dropdown">Labels</button>
      `,
    },
  });

describe('IssuableBulkEditSidebar', () => {
  let wrapper;

  const getLayoutPageClasses = () => document.querySelector('.layout-page').classList.toString();

  beforeEach(() => {
    setHTMLFixture('<div class="layout-page right-sidebar-collapsed"></div>');
    wrapper = createComponent();
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  it('sets layoutPage class', async () => {
    await nextTick();

    expect(getLayoutPageClasses()).toBe(
      'layout-page right-sidebar-collapsed issuable-bulk-update-sidebar',
    );
  });

  describe('watch', () => {
    describe('expanded', () => {
      describe.each`
        expanded | layoutPageClass
        ${true}  | ${'layout-page issuable-bulk-update-sidebar right-sidebar-expanded'}
        ${false} | ${'layout-page right-sidebar-collapsed issuable-bulk-update-sidebar'}
      `('when expanded prop is $expanded', ({ expanded, layoutPageClass }) => {
        beforeEach(async () => {
          const wrappeCustom = createComponent({
            expanded: !expanded,
          });

          // We need to manually flip the value of `expanded` for
          // watcher to trigger.
          wrappeCustom.setProps({
            expanded,
          });

          await nextTick();
        });

        it('sets the expected class on element `.layout-page`', () => {
          expect(getLayoutPageClasses()).toBe(layoutPageClass);
        });
      });
    });
  });

  describe('template', () => {
    describe.each`
      expanded | layoutPageClass
      ${true}  | ${'right-sidebar-expanded'}
      ${false} | ${'right-sidebar-collapsed'}
    `('when expanded prop is $expanded', ({ expanded, layoutPageClass }) => {
      let wrappeCustom;

      beforeEach(async () => {
        wrappeCustom = createComponent({
          expanded: !expanded,
        });

        // We need to manually flip the value of `expanded` for
        // watcher to trigger.
        wrappeCustom.setProps({
          expanded,
        });

        await nextTick();
      });

      it('renders component container with the expected class', () => {
        expect(wrappeCustom.classes()).toContain(layoutPageClass);
      });
    });

    it('renders contents for slot `bulk-edit-actions`', () => {
      expect(wrapper.find('button.js-edit-issuables').exists()).toBe(true);
    });

    it('renders contents for slot `sidebar-items`', () => {
      expect(wrapper.find('button.js-sidebar-dropdown').exists()).toBe(true);
    });
  });
});
