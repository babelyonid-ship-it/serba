import { GlButton, GlEmptyState, GlLoadingIcon, GlTableLite } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_INTERNAL_SERVER_ERROR, HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import axios from '~/lib/utils/axios_utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import OfflineTransferImportHistoryApp from '~/import/offline_transfer/import/history/app.vue';
import ImportStatusBadge from '~/import/offline_transfer/import/history/components/import_status_badge.vue';
import TimeAgo from '~/vue_shared/components/time_ago_tooltip.vue';
import PaginationBar from '~/vue_shared/components/pagination_bar/pagination_bar.vue';
import { mockOfflineImports } from '../../mock_data';

jest.mock('~/sentry/sentry_browser_wrapper');

describe('OfflineTransferImportHistoryApp', () => {
  const API_URL = '/api/v4/offline_imports';
  const PAGINATION_HEADERS = {
    'x-page': '1',
    'x-per-page': '20',
    'x-total': '3',
    'x-total-pages': '1',
    'x-next-page': '',
    'x-prev-page': '',
  };

  let wrapper;
  let mock;

  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findErrorState = () => wrapper.findComponentByTestId('import-history-fetch-error');
  const findRetryButton = () => findErrorState().findComponent(GlButton);
  const findTable = () => wrapper.findComponent(GlTableLite);
  const findPaginationBar = () => wrapper.findComponent(PaginationBar);
  const findStatusBadges = () => wrapper.findAllComponents(ImportStatusBadge);
  const findRowCells = (row) => findTable().findAll('tbody tr').at(row).findAll('td');

  const createComponent = ({ mountFn = shallowMountExtended } = {}) => {
    wrapper = mountFn(OfflineTransferImportHistoryApp);
  };

  beforeEach(() => {
    mock = new MockAdapter(axios);
    window.gon = { api_version: 'v4' };
  });

  afterEach(() => {
    mock.restore();
  });

  describe('while requesting imports', () => {
    beforeEach(() => {
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, []);
      createComponent();
    });

    it('renders only the loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findEmptyState().exists()).toBe(false);
      expect(findTable().exists()).toBe(false);
      expect(findPaginationBar().exists()).toBe(false);
    });
  });

  describe('when there are no imports', () => {
    beforeEach(async () => {
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, []);
      createComponent();
      await waitForPromises();
    });

    it('renders the empty state', () => {
      expect(findTable().exists()).toBe(false);
      expect(findEmptyState().props('title')).toBe('No history is available yet');
      expect(findEmptyState().props('description')).toBe(
        'Groups imported through offline transfer appear here.',
      );
      expect(findPaginationBar().exists()).toBe(false);
    });
  });

  describe('when imports exist', () => {
    beforeEach(async () => {
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, mockOfflineImports, PAGINATION_HEADERS);
      createComponent({ mountFn: mountExtended });
      await waitForPromises();
    });

    it('requests the first page with the default page size', () => {
      expect(mock.history.get[0].params).toEqual({ page: 1, per_page: 20 });
    });

    it('does not render the empty state', () => {
      expect(findEmptyState().exists()).toBe(false);
    });

    it('renders a row per import', () => {
      expect(findTable().findAll('tbody tr')).toHaveLength(3);
    });

    it('renders the column headers', () => {
      expect(
        findTable()
          .findAll('thead th')
          .wrappers.map((th) => th.text()),
      ).toEqual(['Source bucket', 'Export prefix', 'Start date', 'Status']);
    });

    it('renders the bucket and export prefix cells', () => {
      expect(findRowCells(0).at(0).text()).toBe('gitlab-exports');
      expect(findRowCells(0).at(1).text()).toBe('2026-09-11_10-00-00_export_ab12cd34');
    });

    it('renders the start date as a time ago', () => {
      expect(findTable().findComponent(TimeAgo).props('time')).toBe('2026-09-11T10:00:00.000Z');
    });

    it('renders a status badge per import', () => {
      expect(findStatusBadges()).toHaveLength(3);
      expect(findStatusBadges().at(0).props()).toMatchObject({
        status: 'finished',
        hasFailures: false,
      });
      expect(findStatusBadges().at(1).props('status')).toBe('timeout');
      expect(findStatusBadges().at(2).props()).toMatchObject({
        status: 'finished',
        hasFailures: true,
      });
    });
  });

  describe('pagination', () => {
    beforeEach(async () => {
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, mockOfflineImports, PAGINATION_HEADERS);
      createComponent();
      await waitForPromises();
    });

    it('passes pagination metadata from the response headers to the pagination bar', () => {
      expect(findPaginationBar().props('pageInfo')).toMatchObject({
        page: 1,
        perPage: 20,
        total: 3,
        totalPages: 1,
      });
    });

    it('requests the selected page', async () => {
      const nextPageImports = [{ ...mockOfflineImports[0], id: 3, export_prefix: 'next-page' }];
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, nextPageImports, {
        ...PAGINATION_HEADERS,
        'x-page': '2',
        'x-total': '21',
        'x-total-pages': '2',
        'x-prev-page': '1',
      });

      findPaginationBar().vm.$emit('set-page', 2);
      await waitForPromises();

      expect(mock.history.get[1].params).toEqual({ page: 2, per_page: 20 });
      expect(findTable().props('items')).toEqual(nextPageImports);
      expect(findPaginationBar().props('pageInfo')).toMatchObject({ page: 2, previousPage: 1 });
    });

    describe('when the page size changes', () => {
      beforeEach(async () => {
        findPaginationBar().vm.$emit('set-page', 2);
        await waitForPromises();
        mock.resetHistory();

        findPaginationBar().vm.$emit('set-page-size', 50);
        await waitForPromises();
      });

      it('resets to the first page', () => {
        expect(mock.history.get).toHaveLength(1);
        expect(mock.history.get[0].params).toEqual({ page: 1, per_page: 50 });
      });
    });

    it('uses the selected page size for subsequent page requests', async () => {
      findPaginationBar().vm.$emit('set-page-size', 50);
      await waitForPromises();
      mock.resetHistory();

      findPaginationBar().vm.$emit('set-page', 2);
      await waitForPromises();

      expect(mock.history.get[0].params).toEqual({ page: 2, per_page: 50 });
    });
  });

  describe('when the request fails', () => {
    beforeEach(async () => {
      mock.onGet(API_URL).reply(HTTP_STATUS_INTERNAL_SERVER_ERROR);
      createComponent();
      await waitForPromises();
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
    });

    it('renders only the error state', () => {
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findErrorState().props('title')).toBe(
        'Something went wrong retrieving offline import history',
      );
      expect(wrapper.findAllComponents(GlEmptyState)).toHaveLength(1);
      expect(findTable().exists()).toBe(false);
      expect(findPaginationBar().exists()).toBe(false);
    });

    it('requests the first page again and renders the imports on retry', async () => {
      mock.onGet(API_URL).reply(HTTP_STATUS_OK, mockOfflineImports, PAGINATION_HEADERS);
      mock.resetHistory();

      findRetryButton().vm.$emit('click');
      await waitForPromises();

      expect(mock.history.get[0].params).toEqual({ page: 1, per_page: 20 });
      expect(findErrorState().exists()).toBe(false);
      expect(findTable().exists()).toBe(true);
    });
  });
});
