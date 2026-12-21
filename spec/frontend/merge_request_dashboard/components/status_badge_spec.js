import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import StatusBadge from '~/merge_request_dashboard/components/status_badge.vue';

let wrapper;

const findStatusBadge = () => wrapper.findByTestId('merge-request-status-badge');

function createComponent({
  mergeRequest = { reviewers: { nodes: [] } },
  listId = 'waiting_for_assignee',
} = {}) {
  wrapper = shallowMountExtended(StatusBadge, {
    propsData: {
      mergeRequest,
      listId,
    },
  });
}

describe('Merge request status badge component', () => {
  afterEach(() => {
    window.gon = {};
  });

  it('renders badge', () => {
    window.gon = { current_user_id: 1 };

    createComponent({
      mergeRequest: {
        reviewers: {
          nodes: [
            {
              id: 'gid://gitlab/User/1',
              mergeRequestInteraction: { reviewState: 'REVIEWED' },
            },
          ],
        },
      },
    });

    expect(findStatusBadge().element).toMatchSnapshot();
  });

  describe('when currentUser is a reviewer', () => {
    beforeEach(() => {
      window.gon = { current_user_id: 1 };

      createComponent({
        mergeRequest: {
          reviewers: {
            nodes: [
              {
                id: 'gid://gitlab/User/1',
                mergeRequestInteraction: { reviewState: 'REQUESTED_CHANGES' },
              },
            ],
          },
        },
      });
    });

    it('renders badge', () => {
      expect(findStatusBadge().element).toMatchSnapshot();
    });
  });

  describe('ready to merge', () => {
    describe('when there is no failed merge checks', () => {
      beforeEach(() => {
        createComponent({
          mergeRequest: {
            mergeabilityChecks: [{ status: 'SUCCESS' }],
          },
        });
      });

      it('renders ready to merge badge', () => {
        expect(findStatusBadge().text()).toBe('Ready to merge');
        expect(findStatusBadge().attributes('icon')).toBe('status-success');
      });
    });

    describe('when there is failed merge checks', () => {
      beforeEach(() => {
        createComponent({
          mergeRequest: {
            mergeabilityChecks: [{ status: 'FAILED' }],
            reviewers: { nodes: [] },
          },
          listId: 'assigned_to_you',
        });
      });

      it('renders normal status badge', () => {
        expect(findStatusBadge().text()).toBe('Reviewers needed');
      });
    });
  });
});
