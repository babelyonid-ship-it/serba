import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import WikiHistoryApp from '~/wikis/components/wiki_history_app.vue';
import WikiHistoryPanel from '~/wikis/components/wiki_history_panel.vue';

describe('WikiHistoryPanel', () => {
  let wrapper;

  const WikiHistoryAppStub = {
    name: 'WikiHistoryApp',
    inject: ['pagePath', 'diffPath', 'viewedVersionId'],
    props: { inPanel: { type: Boolean, default: false } },
    template: '<div></div>',
  };

  const createComponent = (provide = {}) => {
    wrapper = shallowMountExtended(WikiHistoryPanel, {
      attachTo: document.body,
      provide: {
        pageVersion: { id: 'abc123' },
        ...provide,
        historyUrl: '/group/project/-/wikis/setup/history',
        wikiUrl: '/group/project/-/wikis/setup',
        diffUrl: '/group/project/-/wikis/setup/diff',
      },
      stubs: {
        MountingPortal: { template: '<div><slot></slot></div>' },
        DynamicPanel,
        WikiHistoryApp: WikiHistoryAppStub,
      },
    });
  };

  const findPanel = () => wrapper.findComponent(DynamicPanel);
  const findHistoryApp = () => wrapper.findComponent(WikiHistoryApp);

  beforeEach(() => {
    createComponent();
  });

  it('names the panel History in its header', () => {
    expect(findPanel().find('.panel-header').text()).toContain('History');
  });

  it('opens at the narrow panel width', () => {
    expect(findPanel().classes()).toContain('contextual-panel-narrow');
  });

  it('links the maximize button to the history page', () => {
    expect(findPanel().props('maximizeUrl')).toBe('/group/project/-/wikis/setup/history');
  });

  it('renders the history in panel mode', () => {
    expect(findHistoryApp().props('inPanel')).toBe(true);
  });

  it('wraps the history in a section named by its heading', () => {
    const section = findHistoryApp().element.closest('section');

    expect(section.getAttribute('aria-labelledby')).toBe('wiki-history-panel-heading');
  });

  it('provides the page and diff paths to the history, keeping the panel open on version links', () => {
    expect(findHistoryApp().vm.pagePath).toBe('/group/project/-/wikis/setup?show_history=true');
    expect(findHistoryApp().vm.diffPath).toBe('/group/project/-/wikis/setup/diff');
  });

  it('marks the version the page shows as viewed', () => {
    expect(findHistoryApp().vm.viewedVersionId).toBe('abc123');
  });

  describe('when the page has no version', () => {
    beforeEach(() => {
      createComponent({ pageVersion: null });
    });

    it('marks no version as viewed', () => {
      expect(findHistoryApp().vm.viewedVersionId).toBeNull();
    });
  });

  it('moves focus to the panel header', async () => {
    await nextTick();

    expect(document.activeElement.textContent).toBe('History');
  });

  describe('when the panel closes', () => {
    beforeEach(() => {
      findPanel().vm.$emit('close');
    });

    it('emits close', () => {
      expect(wrapper.emitted('close')).toHaveLength(1);
    });
  });
});
