import { setActivePinia } from 'pinia';
import { createTestingPinia } from '@pinia/testing';
import MockAdapter from 'axios-mock-adapter';
import {
  HTTP_STATUS_BAD_REQUEST,
  HTTP_STATUS_OK,
  HTTP_STATUS_NO_CONTENT,
  HTTP_STATUS_INTERNAL_SERVER_ERROR,
} from '@gitlab/frontend-utils';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import { useCodeQuality } from '~/rapid_diffs/stores/code_quality';
import axios from '~/lib/utils/axios_utils';

jest.mock('~/alert');

const endpoint = '/codequality_reports.json';
const filePath = 'app/foo.rb';

describe('Code quality store', () => {
  let store;
  let mockAxios;

  beforeEach(() => {
    mockAxios = new MockAdapter(axios);
    const pinia = createTestingPinia({ stubActions: false });
    setActivePinia(pinia);
    store = useCodeQuality();
    store.endpoint = endpoint;
  });

  afterEach(() => {
    mockAxios.restore();
  });

  describe('fetchCodeQuality', () => {
    it('groups the comparer new_errors by file and marks the store as loaded on success', async () => {
      const newErrors = [
        { file_path: filePath, line: 5, description: 'Avoid this', severity: 'major' },
        { file_path: filePath, line: 9, description: 'And this', severity: 'minor' },
        { file_path: 'other/path.rb', line: 1, description: 'Elsewhere', severity: 'info' },
      ];
      mockAxios.onGet(endpoint).reply(HTTP_STATUS_OK, { new_errors: newErrors }, {});

      store.fetchCodeQuality();
      await waitForPromises();

      expect(store.files).toEqual({
        [filePath]: [newErrors[0], newErrors[1]],
        'other/path.rb': [newErrors[2]],
      });
      expect(store.loaded).toBe(true);
    });

    describe('when there are no new errors', () => {
      beforeEach(async () => {
        mockAxios.onGet(endpoint).reply(HTTP_STATUS_OK, { new_errors: [] }, {});

        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('stores null', () => {
        expect(store.files).toBeNull();
        expect(store.loaded).toBe(true);
      });
    });

    describe('when the response is not OK', () => {
      beforeEach(async () => {
        mockAxios.onGet(endpoint).reply(HTTP_STATUS_NO_CONTENT, undefined, {});

        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('does not mark the store as loaded', () => {
        expect(store.loaded).toBe(false);
      });
    });

    describe('when there is no endpoint', () => {
      beforeEach(async () => {
        store.endpoint = null;
        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('does nothing', () => {
        expect(mockAxios.history.get).toHaveLength(0);
      });
    });

    describe('when already loaded', () => {
      beforeEach(async () => {
        store.loaded = true;
        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('does nothing', () => {
        expect(mockAxios.history.get).toHaveLength(0);
      });
    });

    describe('when the request fails', () => {
      beforeEach(async () => {
        mockAxios.onGet(endpoint).reply(HTTP_STATUS_INTERNAL_SERVER_ERROR, {}, {});

        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('stops polling and shows an alert', () => {
        expect(createAlert).toHaveBeenCalledTimes(1);
        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({
            message: 'Failed to load code quality findings. Try reloading the page.',
            captureError: true,
          }),
        );
        expect(store.loaded).toBe(false);
      });
    });

    describe('when the head pipeline has no code quality reports', () => {
      beforeEach(async () => {
        mockAxios
          .onGet(endpoint)
          .reply(
            HTTP_STATUS_BAD_REQUEST,
            { status_reason: 'This merge request does not have codequality reports' },
            {},
          );

        store.fetchCodeQuality();
        await waitForPromises();
      });

      it('shows no alert', () => {
        expect(createAlert).not.toHaveBeenCalled();
        expect(store.files).toBeNull();
        expect(store.loaded).toBe(false);
        expect(mockAxios.history.get).toHaveLength(1);
      });
    });
  });

  describe('findingsForFile', () => {
    it('returns the findings for the given file', () => {
      const findings = [{ line: 5, description: 'Avoid this', severity: 'major' }];
      store.files = { [filePath]: findings };
      expect(store.findingsForFile(filePath)).toEqual(findings);
    });

    it('returns null for an unknown file', () => {
      store.files = { 'other/path.rb': [{ line: 1, description: 'x', severity: 'minor' }] };
      expect(store.findingsForFile(filePath)).toBeNull();
    });
  });
});
