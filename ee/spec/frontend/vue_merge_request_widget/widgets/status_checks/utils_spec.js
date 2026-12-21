import {
  responseHasPendingChecks,
  statusChecksSummary,
} from 'ee/vue_merge_request_widget/widgets/status_checks/utils';
import { FAILED, PASSED, PENDING } from 'ee/ci/reports/status_checks_report/constants';

describe('status checks widget extension utils', () => {
  describe('responseHasPendingChecks', () => {
    describe('when there is a pending check', () => {
      let response;

      beforeEach(() => {
        response = {
          data: [
            { id: 1, status: FAILED },
            { id: 2, status: PENDING },
            { id: 3, status: PASSED },
          ],
        };
      });

      it('returns true', () => {
        const result = responseHasPendingChecks(response);

        expect(result).toBe(true);
      });
    });

    describe('when there are no pending checks', () => {
      let response;

      beforeEach(() => {
        response = {
          data: [
            { id: 1, status: FAILED },
            { id: 2, status: FAILED },
            { id: 3, status: PASSED },
          ],
        };
      });

      it('returns false', () => {
        const result = responseHasPendingChecks(response);

        expect(result).toBe(false);
      });
    });
  });

  describe('statusChecksSummary', () => {
    describe('when every check is approved', () => {
      let summary;

      beforeEach(() => {
        summary = statusChecksSummary({ approved: [{ id: 1 }] });
      });

      it('reports all passed', () => {
        expect(summary).toEqual({
          title: 'Status checks all passed',
        });
      });
    });

    it.each`
      description             | checks                                           | subtitle
      ${'failed only'}        | ${{ failed: [{ id: 1 }] }}                       | ${'%{danger_start}1 failed%{danger_end}'}
      ${'pending only'}       | ${{ pending: [{ id: 1 }] }}                      | ${'%{same_start}1 pending%{same_end}'}
      ${'failed and pending'} | ${{ failed: [{ id: 1 }], pending: [{ id: 2 }] }} | ${'%{danger_start}1 failed%{danger_end}, %{same_start}1 pending%{same_end}'}
      ${'no checks at all'}   | ${{}}                                            | ${''}
    `('summarises $description', ({ checks, subtitle }) => {
      expect(statusChecksSummary(checks)).toEqual({ title: 'Status checks', subtitle });
    });
  });
});
