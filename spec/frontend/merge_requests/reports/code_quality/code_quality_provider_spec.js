import MockAdapter from 'axios-mock-adapter';
import { mount } from '@vue/test-utils';
import {
  HTTP_STATUS_OK,
  HTTP_STATUS_BAD_REQUEST,
  HTTP_STATUS_INTERNAL_SERVER_ERROR,
} from '@gitlab/frontend-utils';
import waitForPromises from 'helpers/wait_for_promises';
import axios from '~/lib/utils/axios_utils';
import Poll from '~/lib/utils/poll';
import CodeQualityProvider from '~/merge_requests/reports/code_quality/code_quality_provider.vue';
import {
  newFinding,
  resolvedFinding,
  responseNewFindings,
  responseResolvedFindings,
  responseNewAndResolvedFindings,
  responseNoFindings,
} from 'jest/vue_merge_request_widget/widgets/code_quality/mock_data';

describe('CodeQualityProvider', () => {
  let wrapper;
  let mock;

  const DEFAULT_MR_PROPS = {
    codequalityReportsPath: '/codequality_reports',
  };

  const InjectedChild = {
    inject: [
      'isCodeQualityLoading',
      'errorMessage',
      'statusMessage',
      'newErrorsCount',
      'resolvedErrorsCount',
      'statusIconName',
      'sections',
    ],
    template: `
      <div data-testid="child">
        <span data-testid="is-loading">{{ isCodeQualityLoading }}</span>
        <span data-testid="error-message">{{ errorMessage }}</span>
        <span data-testid="status-message">{{ statusMessage }}</span>
        <span data-testid="new-errors-count">{{ newErrorsCount }}</span>
        <span data-testid="resolved-errors-count">{{ resolvedErrorsCount }}</span>
        <span data-testid="status-icon-name">{{ statusIconName }}</span>
        <span data-testid="sections-json">{{ JSON.stringify(sections) }}</span>
      </div>
    `,
  };

  const mockApi = (statusCode, data) => {
    mock.onGet(DEFAULT_MR_PROPS.codequalityReportsPath).reply(statusCode, data, {});
  };

  const createComponent = ({ mr = DEFAULT_MR_PROPS } = {}) => {
    wrapper = mount(CodeQualityProvider, {
      propsData: { mr },
      slots: {
        default: InjectedChild,
      },
    });
  };

  const findByTestId = (testId) => wrapper.find(`[data-testid="${testId}"]`);
  const getTextByTestId = (testId) => findByTestId(testId).text();
  const findIsLoading = () => getTextByTestId('is-loading');
  const findErrorMessage = () => getTextByTestId('error-message');
  const findStatusMessage = () => getTextByTestId('status-message');
  const findStatusIconName = () => getTextByTestId('status-icon-name');
  const findNewErrorsCount = () => getTextByTestId('new-errors-count');
  const findResolvedErrorsCount = () => getTextByTestId('resolved-errors-count');
  const findSections = () => JSON.parse(getTextByTestId('sections-json'));

  beforeEach(() => {
    mock = new MockAdapter(axios);
    mockApi(HTTP_STATUS_OK, responseNewFindings);
  });

  afterEach(() => {
    mock.restore();
  });

  describe('rendering', () => {
    it('renders slot content', async () => {
      createComponent();
      await waitForPromises();

      expect(findByTestId('child').exists()).toBe(true);
    });
  });

  describe('data fetching', () => {
    describe('when code quality endpoint is missing', () => {
      beforeEach(async () => {
        createComponent({ mr: {} });
        await waitForPromises();
      });

      it('does not fetch', () => {
        expect(mock.history.get).toHaveLength(0);
        expect(findStatusMessage()).toBe('Code quality results are not available');
        expect(findErrorMessage()).toBe('');
        expect(findStatusIconName()).toBe('warning');
        expect(findIsLoading()).toBe('false');
      });
    });

    describe('loading', () => {
      it('is true while the request is in progress', () => {
        createComponent();

        expect(findIsLoading()).toBe('true');
      });

      it('is false after the request completes', async () => {
        createComponent();
        await waitForPromises();

        expect(findIsLoading()).toBe('false');
      });

      describe('when the request fails', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_INTERNAL_SERVER_ERROR);
          createComponent();
          await waitForPromises();
        });

        it('is false', () => {
          expect(findIsLoading()).toBe('false');
        });
      });
    });

    describe('response data', () => {
      it('provides new errors count from response', async () => {
        createComponent();
        await waitForPromises();

        expect(findNewErrorsCount()).toBe(String(responseNewFindings.new_errors.length));
      });

      describe('when no new errors', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_OK, responseNoFindings);
          createComponent();
          await waitForPromises();
        });

        it('provides zero count', () => {
          expect(findNewErrorsCount()).toBe('0');
        });
      });

      it('provides resolved errors count from response', async () => {
        mockApi(HTTP_STATUS_OK, responseResolvedFindings);
        createComponent();
        await waitForPromises();

        expect(findResolvedErrorsCount()).toBe(
          String(responseResolvedFindings.resolved_errors.length),
        );
      });

      describe('when no resolved errors', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_OK, responseNoFindings);
          createComponent();
          await waitForPromises();
        });

        it('provides zero resolved count', () => {
          expect(findResolvedErrorsCount()).toBe('0');
        });
      });
    });

    describe('error handling', () => {
      describe('when fetch fails without status_reason', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_INTERNAL_SERVER_ERROR);
          createComponent();
          await waitForPromises();
        });

        it('sets error message', () => {
          expect(findErrorMessage()).toBe('Code quality failed loading results');
          expect(findStatusMessage()).toBe('');
        });
      });

      describe('when fetch fails with status_reason', () => {
        let statusReason;

        beforeEach(async () => {
          statusReason = 'This merge request does not have codequality reports';
          mockApi(HTTP_STATUS_BAD_REQUEST, { status_reason: statusReason });
          createComponent();
          await waitForPromises();
        });

        it('sets status message', () => {
          expect(findStatusMessage()).toBe(statusReason);
          expect(findErrorMessage()).toBe('');
        });
      });

      it('has no error or status message on success', async () => {
        createComponent();
        await waitForPromises();

        expect(findErrorMessage()).toBe('');
        expect(findStatusMessage()).toBe('');
      });
    });

    describe('statusIconName', () => {
      describe('when fetch fails without status_reason', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_INTERNAL_SERVER_ERROR);
          createComponent();
          await waitForPromises();
        });

        it('returns error', () => {
          expect(findStatusIconName()).toBe('error');
        });
      });

      describe('when fetch fails with status_reason', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_BAD_REQUEST, { status_reason: 'Some status reason' });
          createComponent();
          await waitForPromises();
        });

        it('returns warning', () => {
          expect(findStatusIconName()).toBe('warning');
        });
      });

      describe('when new errors exist', () => {
        beforeEach(async () => {
          createComponent();
          await waitForPromises();
        });

        it('returns warning', () => {
          expect(findStatusIconName()).toBe('warning');
        });
      });

      describe('when no new errors', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_OK, responseNoFindings);
          createComponent();
          await waitForPromises();
        });

        it('returns success', () => {
          expect(findStatusIconName()).toBe('success');
        });
      });
    });

    describe('sections', () => {
      it('provides sections with new findings from response', async () => {
        createComponent();
        await waitForPromises();

        const sections = findSections();
        const [firstSection] = sections;
        const [firstChild] = firstSection.children;

        expect(sections).toHaveLength(1);
        expect(firstSection.children).toHaveLength(responseNewFindings.new_errors.length);
        expect(firstChild.text).toContain(newFinding.description);
        expect(firstChild.link.href).toBe(newFinding.web_url);
      });

      it('provides sections with resolved findings from response', async () => {
        mockApi(HTTP_STATUS_OK, responseResolvedFindings);
        createComponent();
        await waitForPromises();

        const sections = findSections();
        const [firstSection] = sections;
        const [firstChild] = firstSection.children;

        expect(sections).toHaveLength(1);
        expect(firstSection.children).toHaveLength(responseResolvedFindings.resolved_errors.length);
        expect(firstChild.text).toContain(resolvedFinding.description);
        expect(firstChild.badge.text).toBe('Fixed');
      });

      it('provides sections with new findings first and resolved findings after', async () => {
        mockApi(HTTP_STATUS_OK, responseNewAndResolvedFindings);
        createComponent();
        await waitForPromises();

        const [firstSection] = findSections();
        const [firstChild] = firstSection.children;

        expect(firstSection.children).toHaveLength(
          responseNewAndResolvedFindings.new_errors.length +
            responseNewAndResolvedFindings.resolved_errors.length,
        );
        expect(firstChild.text).toContain(newFinding.description);
        expect(firstChild.link).toBeDefined();
        expect(
          firstSection.children[responseNewAndResolvedFindings.new_errors.length].text,
        ).toContain(resolvedFinding.description);
        expect(
          firstSection.children[responseNewAndResolvedFindings.new_errors.length].badge.text,
        ).toBe('Fixed');
      });

      describe('when no findings', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_OK, responseNoFindings);
          createComponent();
          await waitForPromises();
        });

        it('provides empty sections', () => {
          expect(findSections()).toEqual([]);
        });
      });

      describe('when fetch fails', () => {
        beforeEach(async () => {
          mockApi(HTTP_STATUS_INTERNAL_SERVER_ERROR);
          createComponent();
          await waitForPromises();
        });

        it('provides empty sections', () => {
          expect(findSections()).toEqual([]);
        });
      });
    });

    describe('polling', () => {
      describe('when data is resolved', () => {
        let stopSpy;

        beforeEach(async () => {
          stopSpy = jest.spyOn(Poll.prototype, 'stop');
          createComponent();
          await waitForPromises();
        });

        it('stops the poll', () => {
          expect(stopSpy).toHaveBeenCalled();
        });
      });
    });
  });
});
