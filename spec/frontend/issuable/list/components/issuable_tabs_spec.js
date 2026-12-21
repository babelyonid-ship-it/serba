import { GlTab, GlBadge } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mount, shallowMount } from '@vue/test-utils';
import { setLanguage } from 'helpers/locale_helper';

import IssuableTabs from '~/issuable/list/components/issuable_tabs.vue';

import { mockIssuableListProps } from '../mock_data';

const createComponent = ({
  tabs = mockIssuableListProps.tabs,
  tabCounts = mockIssuableListProps.tabCounts,
  currentTab = mockIssuableListProps.currentTab,
  maxCount = null,
  truncateCounts = false,
  mountFn = shallowMount,
} = {}) =>
  mountFn(IssuableTabs, {
    propsData: {
      tabs,
      tabCounts,
      currentTab,
      truncateCounts,
      maxCount,
    },
    slots: {
      'nav-actions': `<button class="js-new-issuable">New issuable</button>`,
      title: '<h1 class="title">Tab title slot</h1>',
    },
  });

describe('IssuableTabs', () => {
  let wrapper;

  beforeEach(() => {
    setLanguage('en');
  });

  afterEach(() => {
    setLanguage(null);
  });

  const findTopArea = () => wrapper.find('.top-area');

  describe('top area', () => {
    describe('when there are no tabs and no nav actions', () => {
      beforeEach(() => {
        wrapper = shallowMount(IssuableTabs, { propsData: { tabs: [], currentTab: 'opened' } });
      });

      it('is not rendered', () => {
        expect(findTopArea().exists()).toBe(false);
      });
    });

    describe.each`
      case             | propsData                               | slots
      ${'tabs'}        | ${{ tabs: mockIssuableListProps.tabs }} | ${{}}
      ${'nav actions'} | ${{ tabs: [] }}                         | ${{ 'nav-actions': '<button />' }}
    `('when there are $case', ({ propsData, slots }) => {
      beforeEach(() => {
        wrapper = shallowMount(IssuableTabs, {
          propsData: { currentTab: 'opened', ...propsData },
          slots,
        });
      });

      it('is rendered', () => {
        expect(findTopArea().exists()).toBe(true);
      });
    });
  });

  const findAllGlBadges = () => wrapper.findAllComponents(GlBadge);
  const findAllGlTabs = () => wrapper.findAllComponents(GlTab);

  describe('tabs', () => {
    describe.each`
      currentTab  | returnValue
      ${'opened'} | ${'true'}
      ${'closed'} | ${undefined}
    `('when "$currentTab" is the selected tab', ({ currentTab, returnValue }) => {
      beforeEach(() => {
        wrapper = createComponent({ currentTab });
      });

      it('sets the Open tab active state', () => {
        const openTab = findAllGlTabs().at(0);

        expect(openTab.attributes('active')).toBe(returnValue);
      });
    });
  });

  describe('template', () => {
    it('renders gl-tab for each tab within `tabs` array', () => {
      wrapper = createComponent();

      const tabs = findAllGlTabs();

      expect(tabs).toHaveLength(mockIssuableListProps.tabs.length);
    });

    it('renders gl-badge component within a tab', async () => {
      wrapper = createComponent({ mountFn: mount });
      await nextTick();

      const badges = findAllGlBadges();

      // Does not render `All` badge since it has an undefined count
      expect(badges).toHaveLength(2);
      expect(badges.at(0).text()).toBe('5,678');
      expect(badges.at(1).text()).toBe(`${mockIssuableListProps.tabCounts.closed}`);
    });

    it('renders contents for slot "nav-actions"', () => {
      wrapper = createComponent();

      const button = wrapper.find('button.js-new-issuable');

      expect(button.text()).toBe('New issuable');
    });
  });

  describe('counts', () => {
    it('can display as truncated', async () => {
      wrapper = createComponent({ truncateCounts: true, mountFn: mount });
      await nextTick();

      expect(findAllGlBadges().at(0).text()).toBe('5.7k');
    });
  });

  describe('events', () => {
    it('gl-tab component emits `click` event on `click` event', () => {
      wrapper = createComponent();

      const openTab = findAllGlTabs().at(0);

      openTab.vm.$emit('click', 'opened');

      expect(wrapper.emitted('click')).toEqual([['opened']]);
    });
  });

  describe('maxCount prop', () => {
    describe.each`
      count | maxCount | renders
      ${1}  | ${10}    | ${'1'}
      ${10} | ${10}    | ${'10'}
      ${11} | ${10}    | ${`10+`}
      ${11} | ${null}  | ${`11`}
    `('when maxCount is $maxCount and count is $count', ({ count, maxCount, renders }) => {
      beforeEach(() => {
        wrapper = createComponent({
          tabCounts: {
            opened: count,
            closed: 0,
            all: undefined,
          },
          maxCount,
        });
      });

      it(`renders ${renders}`, () => {
        const openTab = findAllGlTabs().at(0);

        expect(openTab.text()).toContain(renders);
      });
    });
  });
});
