import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlDisclosureDropdown, GlSkeletonLoader, GlDisclosureDropdownItem } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent, RENDER_ALL_SLOTS_TEMPLATE } from 'helpers/stub_component';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import OpenMrBadge from '~/badges/components/open_mr_badge/open_mr_badge.vue';
import getOpenMrCountsForBlobPath from '~/repository/queries/open_mr_count.query.graphql';
import getOpenMrsForBlobPath from '~/repository/queries/open_mrs.query.graphql';
import MergeRequestListItem from '~/badges/components/open_mr_badge/merge_request_list_item.vue';
import { logError } from '~/lib/logger';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { useFakeDate } from 'helpers/fake_date';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { openMRQueryResult, zeroOpenMRQueryResult, openMRsDetailResult } from './mock_data';

Vue.use(VueApollo);
jest.mock('~/lib/logger');
jest.mock('~/sentry/sentry_browser_wrapper');

describe('OpenMrBadge', () => {
  let wrapper;
  let openMrsCountQueryHandler;
  let openMrsQueryHandler;

  const defaultProps = {
    projectPath: 'group/project',
    blobPath: 'path/to/file.js',
    currentRef: 'main',
  };

  useFakeDate('2020-04-15 09:00:00 GMT+2');

  function createComponent(
    props = {},
    mockResolver = openMRQueryResult,
    mrDetailResolver = openMRsDetailResult,
  ) {
    openMrsCountQueryHandler = mockResolver;
    openMrsQueryHandler = mrDetailResolver;

    const mockApollo = createMockApollo([
      [getOpenMrCountsForBlobPath, mockResolver],
      [getOpenMrsForBlobPath, mrDetailResolver],
    ]);

    wrapper = shallowMountExtended(OpenMrBadge, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      apolloProvider: mockApollo,
      stubs: {
        GlDisclosureDropdown: stubComponent(GlDisclosureDropdown, {
          template: RENDER_ALL_SLOTS_TEMPLATE,
        }),
        GlDisclosureDropdownItem,
      },
    });
  }

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findOpenMrBadge = () => wrapper.findComponentByTestId('open-mr-badge');
  const findAllMergeRequestItems = () => wrapper.findAllComponents(MergeRequestListItem);
  const findLoader = () => wrapper.findComponent(GlSkeletonLoader);

  describe('rendering', () => {
    it('does not render the badge while the query is loading', () => {
      createComponent();
      expect(findOpenMrBadge().exists()).toBe(false);
    });

    describe('when there are no open MRs', () => {
      beforeEach(async () => {
        createComponent({}, zeroOpenMRQueryResult);
        await waitForPromises();
      });

      it('does not render badge', () => {
        expect(findOpenMrBadge().exists()).toBe(false);
      });
    });

    describe('when the response has no project', () => {
      beforeEach(async () => {
        createComponent({}, jest.fn().mockResolvedValue({ data: { project: null } }));
        await waitForPromises();
      });

      it('does not render badge', () => {
        expect(findOpenMrBadge().exists()).toBe(false);
      });
    });
  });

  describe('computed properties', () => {
    beforeEach(() => {
      createComponent({});
    });

    it('computes queryVariables correctly', () => {
      expect(openMrsCountQueryHandler).toHaveBeenCalledWith({
        blobPath: 'path/to/file.js',
        createdAfter: '2020-03-17 07:00:00 UTC',
        projectPath: 'group/project',
        targetBranch: ['main'],
      });
    });
  });

  describe('apollo query', () => {
    describe('fetchOpenMrCount', () => {
      describe('when data is available', () => {
        beforeEach(async () => {
          createComponent();
          await waitForPromises();
        });

        it('renders the badge with the open MR count', () => {
          const badge = findOpenMrBadge();
          expect(badge.exists()).toBe(true);
          expect(badge.props('variant')).toBe('success');
          expect(badge.props('icon')).toBe('merge-request');
          expect(badge.props('tag')).toBe('a');
          expect(badge.attributes('title')).toBe(
            'Open merge requests created in the past 30 days that target this branch and modify this file.',
          );
          expect(badge.text()).toBe('3 Open');
        });
      });

      describe('when fetching the MR count fails', () => {
        let mockError;

        beforeEach(async () => {
          mockError = new Error();
          createComponent({}, jest.fn().mockRejectedValueOnce(mockError));
          await waitForPromises();
        });

        it('does not render the dropdown and reports the error', () => {
          expect(findDropdown().exists()).toBe(false);
          expect(logError).toHaveBeenCalledWith(
            'Failed to fetch merge request count. See exception details for more information.',
            mockError,
          );
          expect(Sentry.captureException).toHaveBeenCalledWith(mockError, {
            tags: { feature_category: 'source_code_management' },
          });
        });
      });

      it('does not report stale tab createdAfter errors to Sentry', async () => {
        const mockError = new Error(
          'createdAfter must be within the last 30 days to filter by blobPath',
        );
        createComponent({}, jest.fn().mockRejectedValueOnce(mockError));
        await waitForPromises();

        expect(logError).toHaveBeenCalled();
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });

    describe('fetchOpenMrs', () => {
      describe('when the dropdown is shown', () => {
        beforeEach(async () => {
          createComponent();
          await waitForPromises();
          findDropdown().vm.$emit('shown');
          await waitForPromises();
        });

        it('fetches the open MRs, renders them and does not render the loader', () => {
          expect(openMrsQueryHandler).toHaveBeenCalledWith({
            blobPath: 'path/to/file.js',
            createdAfter: '2020-03-17 07:00:00 UTC',
            projectPath: 'group/project',
            targetBranch: ['main'],
          });

          expect(findAllMergeRequestItems()).toHaveLength(2);
          expect(findLoader().exists()).toBe(false);
        });
      });

      describe('when fetching the open MRs fails', () => {
        let mockError;

        beforeEach(async () => {
          mockError = new Error('Failed to fetch MRs');
          const errorResolver = jest.fn().mockRejectedValue(mockError);

          createComponent({}, openMRQueryResult, errorResolver);
          await waitForPromises();

          findDropdown().vm.$emit('shown');
          await waitForPromises();
        });

        it('logs and reports the error', () => {
          expect(logError).toHaveBeenCalledWith(
            'Failed to fetch merge requests. See exception details for more information.',
            mockError,
          );
          expect(Sentry.captureException).toHaveBeenCalledWith(mockError, {
            tags: { feature_category: 'source_code_management' },
          });
        });
      });

      it('does not report stale tab createdAfter errors to Sentry', async () => {
        const mockError = new Error(
          'createdAfter must be within the last 30 days to filter by blobPath',
        );
        const errorResolver = jest.fn().mockRejectedValue(mockError);

        createComponent({}, openMRQueryResult, errorResolver);
        await waitForPromises();

        findDropdown().vm.$emit('shown');
        await waitForPromises();

        expect(logError).toHaveBeenCalled();
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });
    });
  });

  describe('tracking', () => {
    const { bindInternalEventDocument } = useMockInternalEventsTracking();

    describe('when open MRs are found', () => {
      let trackEventSpy;

      beforeEach(async () => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        createComponent();
        await waitForPromises();
      });

      it('tracks an event', () => {
        expect(trackEventSpy).toHaveBeenCalledWith(
          'render_recent_mrs_for_file_on_branch_badge',
          {
            value: 3,
          },
          undefined,
        );
      });
    });

    describe('when no open MRs are found', () => {
      let trackEventSpy;

      beforeEach(async () => {
        ({ trackEventSpy } = bindInternalEventDocument(wrapper.element));

        createComponent({}, zeroOpenMRQueryResult);
        await waitForPromises();
      });

      it('does not track an event', () => {
        expect(trackEventSpy).not.toHaveBeenCalled();
      });
    });
  });

  describe('dropdown functionality', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('sets correct props on the dropdown', () => {
      expect(findDropdown().props()).toMatchObject({
        fluidWidth: true,
        loading: false,
        placement: 'bottom-end',
      });
    });

    it('shows the skeleton loader before the open MRs are fetched', () => {
      expect(findLoader().exists()).toBe(true);
    });

    describe('when dropdown is shown', () => {
      beforeEach(async () => {
        await waitForPromises();
        findDropdown().vm.$emit('shown');
        await nextTick();
      });

      it('queries the open MRs', () => {
        expect(openMrsQueryHandler).toHaveBeenCalled();
      });
    });
  });
});
