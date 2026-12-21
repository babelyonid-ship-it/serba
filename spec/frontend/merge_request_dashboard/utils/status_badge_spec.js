import {
  returnedToYouBadge,
  reviewsRequestedBadge,
  assignedToYouBadge,
  waitingForAssigneeBadge,
  approvalBadge,
  mergedBadge,
} from '~/merge_request_dashboard/utils/status_badge';

describe('returnedToYouBadge', () => {
  describe.each`
    reviewState            | data
    ${'REQUESTED_CHANGES'} | ${{ icon: 'status-alert', text: 'Changes requested', iconOpticallyAligned: true }}
    ${'REVIEWED'}          | ${{ icon: 'comment-lines', text: 'Reviewer commented' }}
  `('when reviewState is $reviewState', ({ reviewState, data }) => {
    let result;

    beforeEach(() => {
      result = returnedToYouBadge({
        mergeRequest: {
          reviewers: {
            nodes: [
              {
                mergeRequestInteraction: {
                  reviewState,
                },
              },
            ],
          },
        },
      });
    });

    it('returns the badge data', () => {
      expect(result).toEqual(data);
    });
  });
});

describe('reviewsRequestedBadge', () => {
  describe.each`
    reviewState         | data
    ${'REVIEW_STARTED'} | ${{ icon: 'comment-dots', text: 'Review started' }}
    ${'UNREVIEWED'}     | ${{ icon: 'review-list', text: 'Requested' }}
  `('when currentUserAsReviewer reviewState is $reviewState', ({ reviewState, data }) => {
    let result;

    beforeEach(() => {
      result = reviewsRequestedBadge({
        currentUserAsReviewer: {
          mergeRequestInteraction: {
            reviewState,
          },
        },
      });
    });

    it('returns the badge data', () => {
      expect(result).toEqual(data);
    });
  });
});

describe('assignedToYouBadge', () => {
  describe.each`
    draft    | reviewers                      | data
    ${true}  | ${[]}                          | ${{ text: 'Draft' }}
    ${false} | ${[]}                          | ${{ icon: 'user', text: 'Reviewers needed' }}
    ${false} | ${[{ username: 'root' }]}      | ${null}
    ${false} | ${[{ username: 'GitLabDuo' }]} | ${{ icon: 'user', text: 'Reviewers needed' }}
    ${false} | ${[{ username: 'gitlabduo' }]} | ${{ icon: 'user', text: 'Reviewers needed' }}
  `('when draft is $draft and reviewers are $reviewers', ({ draft, data, reviewers }) => {
    let result;

    beforeEach(() => {
      result = assignedToYouBadge({
        mergeRequest: {
          draft,
          reviewers: { nodes: reviewers },
        },
      });
    });

    it('returns the badge data', () => {
      expect(result).toEqual(data);
    });
  });
});

describe('waitingForAssigneeBadge', () => {
  describe.each`
    reviewState            | data
    ${'REQUESTED_CHANGES'} | ${{ icon: 'status-alert', text: 'You requested changes', iconOpticallyAligned: true, variant: 'neutral' }}
    ${'REVIEWED'}          | ${{ icon: 'comment-lines', text: 'You commented', variant: 'neutral' }}
  `('when reviewState is $reviewState', ({ reviewState, data }) => {
    let result;

    beforeEach(() => {
      result = waitingForAssigneeBadge({
        currentUserAsReviewer: {
          mergeRequestInteraction: {
            reviewState,
          },
        },
      });
    });

    it('returns the badge data', () => {
      expect(result).toEqual(data);
    });
  });
});

describe('approvalBadge', () => {
  describe('when approvalsLeft is more than 0', () => {
    describe.each`
      approvalsLeft | data
      ${1}          | ${{ icon: 'hourglass', text: '1 approval required', variant: 'neutral' }}
      ${2}          | ${{ icon: 'hourglass', text: '2 approvals required', variant: 'neutral' }}
    `('and approvalsLeft is $approvalsLeft', ({ approvalsLeft, data }) => {
      let result;

      beforeEach(() => {
        result = approvalBadge({
          mergeRequest: {
            approvalsLeft,
            reviewers: { nodes: [{ mergeRequestInteraction: { reviewState: 'REVIEWED' } }] },
          },
        });
      });

      it('returns the badge data', () => {
        expect(result).toEqual(data);
      });
    });
  });

  describe('with approvalsRequired', () => {
    describe.each`
      approvalsRequired | approvalsLeft | reviewState   | data
      ${0}              | ${0}          | ${'APPROVED'} | ${{ icon: 'check-circle-filled', text: 'Approved' }}
      ${1}              | ${0}          | ${'APPROVED'} | ${{ icon: 'check-circle-filled', text: 'Approved' }}
      ${0}              | ${1}          | ${'APPROVED'} | ${{ icon: 'hourglass', text: '1 approval required' }}
      ${0}              | ${2}          | ${'APPROVED'} | ${{ icon: 'hourglass', text: '2 approvals required' }}
      ${0}              | ${0}          | ${'REVIEWED'} | ${{ icon: 'hourglass', text: 'Waiting for approval' }}
    `(
      'and approvalsRequired is $approvalsRequired, reviewState is $reviewState, approvalsLeft is $approvalsLeft',
      ({ approvalsRequired, approvalsLeft, reviewState, data }) => {
        let result;

        beforeEach(() => {
          result = approvalBadge({
            mergeRequest: {
              approvalsRequired,
              approvalsLeft,
              reviewers: { nodes: [{ mergeRequestInteraction: { reviewState } }] },
            },
          });
        });

        it('returns the badge data', () => {
          expect(result).toEqual(expect.objectContaining(data));
        });
      },
    );
  });

  describe('when using approved by current user', () => {
    describe.each`
      approved | data
      ${true}  | ${{ icon: 'check-circle-filled', text: 'Approved', variant: 'neutral', iconOpticallyAligned: true }}
      ${false} | ${{ icon: 'hourglass', text: 'Waiting for approval', variant: 'neutral' }}
    `('and approved is $approved', ({ approved, data }) => {
      let result;

      beforeEach(() => {
        result = approvalBadge({
          currentUserId: 1,
          mergeRequest: {
            reviewers: { nodes: [] },
            approvedBy: { nodes: [{ id: approved ? 1 : 2 }] },
          },
        });
      });

      it('returns the badge data', () => {
        expect(result).toEqual(data);
      });
    });
  });
});

describe('mergedBadge', () => {
  it('returns badge data', () => {
    expect(mergedBadge({ mergeRequest: { mergedAt: '01-01-2025' } })).toEqual(
      expect.objectContaining({
        icon: 'check-circle-filled',
        text: 'Merged',
        variant: 'info',
        iconOpticallyAligned: true,
      }),
    );
  });
});
