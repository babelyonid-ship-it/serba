import { createRouter } from 'ee/compliance_dashboard/router';
import StandardsReport from 'ee/compliance_dashboard/components/standards_adherence_report/report.vue';
import StandardsAdherenceUpsell from 'ee/compliance_dashboard/components/standards_adherence_report/standards_adherence_upsell.vue';
import { ROUTE_STANDARDS_ADHERENCE } from 'ee/compliance_dashboard/constants';

describe('compliance dashboard router', () => {
  const basePath = '/-/compliance_dashboard';
  const baseProps = {
    groupPath: 'example-group',
    routes: [ROUTE_STANDARDS_ADHERENCE],
  };

  const componentForRoute = (router, path) => {
    const { matched } = router.resolve(path);
    const leaf = matched[matched.length - 1];
    return leaf.components.default;
  };

  describe('when the adherence report is not enabled', () => {
    let router;

    beforeEach(() => {
      router = createRouter(basePath, {
        ...baseProps,
        adherenceReportEnabled: false,
        adherenceReportUpgradePath: '/groups/example-group/-/billings',
      });
    });

    it('renders the upsell component', () => {
      expect(componentForRoute(router, `/${ROUTE_STANDARDS_ADHERENCE}`)).toBe(
        StandardsAdherenceUpsell,
      );
    });
  });

  describe('when the adherence report is enabled', () => {
    let router;

    beforeEach(() => {
      router = createRouter(basePath, {
        ...baseProps,
        adherenceReportEnabled: true,
      });
    });

    it('renders the real report', () => {
      expect(componentForRoute(router, `/${ROUTE_STANDARDS_ADHERENCE}`)).toBe(StandardsReport);
    });
  });

  it('keeps the standards_adherence route registered under its own name regardless of the flag', () => {
    const router = createRouter(basePath, {
      ...baseProps,
      adherenceReportEnabled: false,
      adherenceReportUpgradePath: '/groups/example-group/-/billings',
    });

    const { matched } = router.resolve(`/${ROUTE_STANDARDS_ADHERENCE}`);
    const names = matched.map((route) => route.name);

    expect(names).toContain(ROUTE_STANDARDS_ADHERENCE);
  });
});
