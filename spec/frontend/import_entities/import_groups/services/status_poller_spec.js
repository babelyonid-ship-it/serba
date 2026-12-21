import MockAdapter from 'axios-mock-adapter';
import Visibility from 'visibilityjs';
import { HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { createAlert } from '~/alert';
import { STATUSES } from '~/import_entities/constants';
import { StatusPoller } from '~/import_entities/import_groups/services/status_poller';
import axios from '~/lib/utils/axios_utils';
import Poll from '~/lib/utils/poll';

jest.mock('visibilityjs');
jest.mock('~/alert');
jest.mock('~/lib/utils/poll');

const FAKE_POLL_PATH = '/fake/poll/path';

describe('Bulk import status poller', () => {
  let poller;
  let mockAdapter;
  let updateImportStatus;

  const getPollHistory = () => mockAdapter.history.get.filter((x) => x.url === FAKE_POLL_PATH);

  beforeEach(() => {
    mockAdapter = new MockAdapter(axios);
    mockAdapter.onGet(FAKE_POLL_PATH).reply(HTTP_STATUS_OK, {});
    updateImportStatus = jest.fn();
    poller = new StatusPoller({ updateImportStatus, pollPath: FAKE_POLL_PATH });
  });

  it('creates poller with proper config', () => {
    expect(Poll.mock.calls).toHaveLength(1);
    const [[pollConfig]] = Poll.mock.calls;
    expect(typeof pollConfig.method).toBe('string');

    const pollOperation = pollConfig.resource[pollConfig.method];
    expect(typeof pollOperation).toBe('function');
  });

  describe('when polling is performed', () => {
    it('invokes axios', async () => {
      const [[pollConfig]] = Poll.mock.calls;
      const pollOperation = pollConfig.resource[pollConfig.method];
      expect(getPollHistory()).toHaveLength(0);

      pollOperation();
      await axios.waitForAll();

      expect(getPollHistory()).toHaveLength(1);
    });
  });

  it('subscribes to visibility changes', () => {
    expect(Visibility.change).toHaveBeenCalled();
  });

  describe.each`
    isHidden | action
    ${true}  | ${'stop'}
    ${false} | ${'restart'}
  `('when hidden is $isHidden', ({ action, isHidden }) => {
    it(`${action}s polling`, () => {
      const [pollInstance] = Poll.mock.instances;
      const [[changeHandler]] = Visibility.change.mock.calls;
      Visibility.hidden.mockReturnValue(isHidden);
      expect(pollInstance[action]).not.toHaveBeenCalled();

      changeHandler();

      expect(pollInstance[action]).toHaveBeenCalled();
    });
  });

  describe('when constructed', () => {
    it('does not perform polling', async () => {
      await axios.waitForAll();

      expect(getPollHistory()).toHaveLength(0);
    });
  });

  describe('when polling is requested', () => {
    it('immediately start polling', async () => {
      const [pollInstance] = Poll.mock.instances;

      poller.startPolling();
      await Promise.resolve();

      expect(pollInstance.makeRequest).toHaveBeenCalled();
    });
  });

  describe('when error occurs', () => {
    beforeEach(() => {
      const [[pollConfig]] = Poll.mock.calls;
      pollConfig.errorCallback();
    });

    it('shows an alert with error', () => {
      expect(createAlert).toHaveBeenCalled();
    });
  });

  describe('when success response arrives', () => {
    const FAKE_ID = 5;
    const FAKE_RESPONSE = { id: FAKE_ID, status_name: STATUSES.FINISHED };

    beforeEach(() => {
      const [[pollConfig]] = Poll.mock.calls;
      pollConfig.successCallback({ data: [FAKE_RESPONSE] });
    });

    it('updates relevant group status', () => {
      expect(updateImportStatus).toHaveBeenCalledWith(FAKE_RESPONSE);
    });
  });
});
