import { shallowMount } from '@vue/test-utils';
import { GlPagination } from '@gitlab/ui';
import EmptyResult from '~/vue_shared/components/empty_result.vue';
import { queryToObject, objectToQuery } from '~/lib/utils/url_utility';
import setWindowLocation from 'helpers/set_window_location_helper';
import AbuseReportsApp from '~/admin/abuse_reports/components/app.vue';
import AbuseReportsFilteredSearchBar from '~/admin/abuse_reports/components/abuse_reports_filtered_search_bar.vue';
import AbuseReportRow from '~/admin/abuse_reports/components/abuse_report_row.vue';
import { mockAbuseReports } from '../mock_data';

describe('AbuseReportsApp', () => {
  let wrapper;

  const findFilteredSearchBar = () => wrapper.findComponent(AbuseReportsFilteredSearchBar);
  const findEmptyState = () => wrapper.findComponent(EmptyResult);
  const findAbuseReportRows = () => wrapper.findAllComponents(AbuseReportRow);
  const findPagination = () => wrapper.findComponent(GlPagination);

  const createComponent = (props = {}) => {
    wrapper = shallowMount(AbuseReportsApp, {
      propsData: {
        abuseReports: mockAbuseReports,
        pagination: { currentPage: 1, perPage: 20, totalItems: mockAbuseReports.length },
        ...props,
      },
    });
  };

  it('renders AbuseReportsFilteredSearchBar', () => {
    createComponent();

    expect(findFilteredSearchBar().exists()).toBe(true);
  });

  it('renders one AbuseReportRow for each abuse report', () => {
    createComponent();

    expect(findEmptyState().exists()).toBe(false);
    expect(findAbuseReportRows()).toHaveLength(mockAbuseReports.length);
  });

  describe('when there are no reports', () => {
    beforeEach(() => {
      createComponent({
        abuseReports: [],
        pagination: { currentPage: 1, perPage: 20, totalItems: 0 },
      });
    });

    it('renders empty state', () => {
      expect(findEmptyState().exists()).toBe(true);
    });
  });

  describe('pagination', () => {
    const pagination = {
      currentPage: 1,
      perPage: 1,
      totalItems: mockAbuseReports.length,
    };

    describe('when pagination is needed', () => {
      beforeEach(() => {
        createComponent({ pagination });
      });

      it('renders GlPagination with the correct props', () => {
        expect(findPagination().exists()).toBe(true);
        expect(findPagination().props()).toMatchObject({
          value: pagination.currentPage,
          perPage: pagination.perPage,
          totalItems: pagination.totalItems,
          labelNextPage: 'Go to next page',
          labelPrevPage: 'Go to previous page',
          align: 'center',
        });
      });
    });

    describe('when pagination is not needed', () => {
      beforeEach(() => {
        createComponent({ pagination: { currentPage: 1, perPage: 2, totalItems: 2 } });
      });

      it('does not render GlPagination', () => {
        expect(findPagination().exists()).toBe(false);
      });
    });

    describe('linkGen prop', () => {
      const existingQuery = {
        user: 'mr_okay',
        status: 'closed',
      };
      const expectedGeneratedQuery = {
        ...existingQuery,
        page: '2',
      };

      beforeEach(() => {
        setWindowLocation(`https://localhost?${objectToQuery(existingQuery)}`);
      });

      it('generates the correct page URL', () => {
        createComponent({ pagination });

        const linkGen = findPagination().props('linkGen');
        const generatedUrl = linkGen(expectedGeneratedQuery.page);
        const [, generatedQuery] = generatedUrl.split('?');

        expect(queryToObject(generatedQuery)).toMatchObject(expectedGeneratedQuery);
      });
    });
  });
});
