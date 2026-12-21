import {
  getText,
  waitForAssertion,
  waitForElement,
} from 'ee_jest/integration/helpers/test_helpers';
import {
  DAP_IMPACT_SEARCH,
  DAP_IMPACT_VIEWS,
  GROUP_PATH,
  bootDashboard,
  expectPanels,
  findPanel,
  findPanelFooterLink,
  findSection,
  findViewTab,
  panelTitles,
  searchParam,
} from './test_setup';

const selectedTab = () =>
  DAP_IMPACT_VIEWS.find(({ title }) => findViewTab(title)?.getAttribute('aria-selected') === 'true')
    ?.title;

// Waiting for every panel of a view keeps one wait open while dozens of panels render, which a
// slow CI runner pushes past the timeout. Two panels the default view doesn't have prove it opened.
const waitForView = async (index) => {
  await waitForAssertion(() => expect(selectedTab()).toBe(DAP_IMPACT_VIEWS[index].title));
  await waitForAssertion(() =>
    expectPanels(
      panelTitles(index)
        .filter((title) => !panelTitles(0).includes(title))
        .slice(0, 2),
    ),
  );
};

const PANELS_WITH_VIEW_LINKS = DAP_IMPACT_VIEWS.flatMap(({ panels }) =>
  panels.filter((panel) => panel.footer?.dashboardViewLink),
);

describe('DAP Impact dashboard views', () => {
  describe('when the dashboard opens on the default view', () => {
    setupBeforeEach(() => bootDashboard(DAP_IMPACT_SEARCH));

    it.each(PANELS_WITH_VIEW_LINKS.map((panel) => [panel.title, panel]))(
      'opens the view the %s footer links to',
      async (title, { footer }) => {
        const { text, view } = footer.dashboardViewLink;

        const link = await waitForElement(() => findPanelFooterLink(title));

        expect(getText(link)).toBe(text);

        link.click();

        await waitForView(view);
        expect(searchParam('view')).toBe(String(view));
      },
    );

    it('shows only the chosen view, with its section headings', async () => {
      (await waitForElement(() => findViewTab(DAP_IMPACT_VIEWS[1].title))).click();

      await waitForView(1);

      expect(
        panelTitles(0).filter((title) => !panelTitles(1).includes(title) && findPanel(title)),
      ).toEqual([]);
      const sections = [
        { title: 'Users', description: 'Who is using DAP, and how many of them are new.' },
        {
          title: 'Engagement',
          description: 'How deeply and how widely those users engage in the selected date range.',
        },
        {
          title: 'Adoption tiers',
          description:
            'How platform engagement is distributed across all users in the selected date range.',
        },
      ];

      sections.forEach(({ title, description }) => {
        expect(getText(findSection(title))).toContain(title);
        expect(getText(findSection(title))).toContain(description);
      });
    });

    it('opens the view chosen from the tabs and keeps the scope', async () => {
      const lastView = DAP_IMPACT_VIEWS.length - 1;

      (await waitForElement(() => findViewTab(DAP_IMPACT_VIEWS[lastView].title))).click();

      await waitForView(lastView);
      expect(searchParam('view')).toBe(String(lastView));
      expect(searchParam('scope')).toBe(GROUP_PATH);
    });
  });

  describe('when the URL names a view', () => {
    setupBeforeEach(() => bootDashboard(`${DAP_IMPACT_SEARCH}&view=2`, 2));

    it('opens that view', async () => {
      await waitForAssertion(() => expect(selectedTab()).toBe(DAP_IMPACT_VIEWS[2].title));
    });
  });
});
