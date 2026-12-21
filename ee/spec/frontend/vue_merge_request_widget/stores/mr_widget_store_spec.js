import getStateQueryResponse from 'test_fixtures/graphql/merge_requests/get_state.query.graphql.json';
import MergeRequestStore from 'ee/vue_merge_request_widget/stores/mr_widget_store';
import mockData from 'ee_jest/vue_merge_request_widget/mock_data';

import { convertToCamelCase } from '~/lib/utils/text_utility';
import { stateKey } from '~/vue_merge_request_widget/stores/state_maps';
import { MWCP_MERGE_STRATEGY } from '~/vue_merge_request_widget/constants';

describe('MergeRequestStore', () => {
  let store;

  beforeEach(() => {
    store = new MergeRequestStore(mockData);
  });

  describe('isNothingToMergeState', () => {
    describe('when nothingToMerge', () => {
      beforeEach(() => {
        store.state = stateKey.nothingToMerge;
      });

      it('returns true', () => {
        expect(store.isNothingToMergeState).toEqual(true);
      });
    });

    describe('when not nothingToMerge', () => {
      beforeEach(() => {
        store.state = 'state';
      });

      it('returns false', () => {
        expect(store.isNothingToMergeState).toEqual(false);
      });
    });
  });

  describe('setData', () => {
    describe('mergePipelinesEnabled', () => {
      describe('when merge_pipelines_enabled is true', () => {
        beforeEach(() => {
          store.setData({ ...mockData, merge_pipelines_enabled: true });
        });

        it('should set mergePipelinesEnabled = true', () => {
          expect(store.mergePipelinesEnabled).toBe(true);
        });
      });

      describe('when merge_pipelines_enabled is not provided', () => {
        beforeEach(() => {
          store.setData({ ...mockData, merge_pipelines_enabled: undefined });
        });

        it('should set mergePipelinesEnabled = false', () => {
          expect(store.mergePipelinesEnabled).toBe(false);
        });
      });
    });
  });

  describe('hasRelatedPipelineSecurityReports', () => {
    describe('when has_related_pipeline_security_reports is true', () => {
      beforeEach(() => {
        store.setData({ ...mockData, has_related_pipeline_security_reports: true });
      });

      it('is true', () => {
        expect(store.hasRelatedPipelineSecurityReports).toBe(true);
      });
    });

    describe('when has_related_pipeline_security_reports is not provided', () => {
      beforeEach(() => {
        store.setData({ ...mockData, has_related_pipeline_security_reports: undefined });
      });

      it('is false', () => {
        expect(store.hasRelatedPipelineSecurityReports).toBe(false);
      });
    });
  });

  describe('setGraphqlData', () => {
    const { mergeRequest } = getStateQueryResponse.data.project;

    it('sets mergeTrainsCount', () => {
      store.setGraphqlData({
        mergeTrains: {
          nodes: [
            {
              cars: {
                count: 2,
              },
            },
          ],
        },
        mergeRequest: {
          ...mergeRequest,
        },
      });

      expect(store.mergeTrainsCount).toBe(2);
    });
  });

  describe('setGraphqlSubscriptionData', () => {
    const { mergeRequest } = getStateQueryResponse.data.project;

    it('sets mergeTrainsCount', () => {
      store.setGraphqlSubscriptionData({
        ...mergeRequest,
        project: {
          mergeTrains: {
            nodes: [
              {
                cars: {
                  count: 2,
                },
              },
            ],
          },
        },
      });

      expect(store.mergeTrainsCount).toBe(2);
    });
  });

  describe('setPaths', () => {
    it.each(['saml_approval_path'])('should set %s path', (property) => {
      // Ensure something is set in the mock data
      expect(property in mockData).toBe(true);
      const expectedValue = mockData[property];

      store.setPaths({ ...mockData });

      expect(store[convertToCamelCase(property)]).toBe(expectedValue);
    });
  });

  describe('preventMerge', () => {
    beforeEach(() => {
      store.hasApprovalsAvailable = true;
    });

    describe('when MR is approved', () => {
      beforeEach(() => {
        store.setApprovals({ approved: true });
      });

      it('is false', () => {
        expect(store.preventMerge).toBe(false);
      });
    });

    describe('when MR is not approved', () => {
      beforeEach(() => {
        store.setApprovals({ approved: false });
      });

      it('is true', () => {
        expect(store.preventMerge).toBe(true);
      });
    });

    describe('when MR is not approved and preferredAutoMergeStrategy is MWCP', () => {
      beforeEach(() => {
        store.setData({ ...mockData, available_auto_merge_strategies: [MWCP_MERGE_STRATEGY] });
        store.setApprovals({ approved: false });
      });

      it('is false', () => {
        expect(store.preventMerge).toBe(false);
      });
    });
  });
});
