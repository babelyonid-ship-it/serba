import { createTestingPinia } from '@pinia/testing';
import MockAdapter from 'axios-mock-adapter';
import { HTTP_STATUS_BAD_REQUEST, HTTP_STATUS_OK } from '@gitlab/frontend-utils';
import { TEST_HOST } from 'helpers/test_constants';
import { useErrorTrackingSettings } from '~/error_tracking_settings/store';
import axios from '~/lib/utils/axios_utils';
import { refreshCurrentPage } from '~/lib/utils/url_utility';
import {
  initialEmptyState,
  initialPopulatedState,
  normalizedProject,
  projectList,
  projectWithHtmlTemplate,
  sampleBackendProject,
  staleProject,
} from '../mock';

jest.mock('~/lib/utils/url_utility');
jest.mock('~/alert');

describe('error_tracking_settings store', () => {
  let store;
  let axiosMock;

  beforeAll(() => {
    axiosMock = new MockAdapter(axios);
  });

  afterEach(() => {
    axiosMock.reset();
    refreshCurrentPage.mockClear();
  });

  afterAll(() => {
    axiosMock.restore();
  });

  beforeEach(() => {
    createTestingPinia({ stubActions: false });
    store = useErrorTrackingSettings();
  });

  describe('getters', () => {
    describe('hasProjects', () => {
      describe('when no projects exist', () => {
        it('returns false', () => {
          expect(store.hasProjects).toBe(false);
        });
      });

      describe('when projects exist', () => {
        beforeEach(() => {
          store.projects = projectList;
        });

        it('returns true', () => {
          expect(store.hasProjects).toBe(true);
        });
      });
    });

    describe('isProjectInvalid', () => {
      describe('when a project is valid', () => {
        beforeEach(() => {
          store.projects = projectList;
          [store.selectedProject] = projectList;
        });

        it('is false', () => {
          expect(store.isProjectInvalid).toBe(false);
        });
      });

      describe('when a project is invalid', () => {
        beforeEach(() => {
          store.projects = projectList;
          store.selectedProject = staleProject;
        });

        it('is true', () => {
          expect(store.isProjectInvalid).toBe(true);
        });
      });
    });

    describe('dropdownLabel', () => {
      describe('when there are no projects available', () => {
        it('displays correctly', () => {
          expect(store.dropdownLabel).toBe('No projects available');
        });
      });

      describe('when a project is selected', () => {
        beforeEach(() => {
          [store.selectedProject] = projectList;
        });

        it('displays correctly', () => {
          expect(store.dropdownLabel).toBe('organizationName | slug');
        });
      });

      describe('when no project is selected', () => {
        beforeEach(() => {
          store.projects = projectList;
        });

        it('displays correctly', () => {
          expect(store.dropdownLabel).toBe('Select project');
        });
      });
    });

    describe('invalidProjectLabel', () => {
      it('displays an error containing the project name', () => {
        [store.selectedProject] = projectList;

        expect(store.invalidProjectLabel).toBe(
          'Project "name" is no longer available. Select another project to continue.',
        );
      });

      it('properly escapes the label text', () => {
        store.selectedProject = projectWithHtmlTemplate;

        expect(store.invalidProjectLabel).toBe(
          'Project "&lt;strong&gt;bold&lt;/strong&gt;" is no longer available. Select another project to continue.',
        );
      });
    });

    describe('projectSelectionLabel', () => {
      describe('when the token is empty', () => {
        it('shows the correct message', () => {
          expect(store.projectSelectionLabel).toBe(
            'To enable project selection, enter a valid Auth Token.',
          );
        });
      });

      describe('when token exists', () => {
        beforeEach(() => {
          store.token = 'test-token';
        });

        it('shows the correct message', () => {
          expect(store.projectSelectionLabel).toBe(
            'Click Connect to reestablish the connection to Sentry and activate the dropdown.',
          );
        });
      });
    });
  });

  describe('setInitialState', () => {
    it('creates an empty initial state correctly', () => {
      store.setInitialState({ ...initialEmptyState });

      expect(store.apiHost).toBe('');
      expect(store.enabled).toBe(false);
      expect(store.integrated).toBe(false);
      expect(store.selectedProject).toBeNull();
      expect(store.token).toBe('');
      expect(store.listProjectsEndpoint).toBe(TEST_HOST);
      expect(store.operationsSettingsEndpoint).toBe(TEST_HOST);
    });

    it('populates the initial state correctly', () => {
      store.setInitialState({ ...initialPopulatedState });

      expect(store.apiHost).toBe('apiHost');
      expect(store.enabled).toBe(true);
      expect(store.integrated).toBe(true);
      expect(store.selectedProject).toEqual(projectList[0]);
      expect(store.token).toBe('token');
      expect(store.listProjectsEndpoint).toBe(TEST_HOST);
      expect(store.operationsSettingsEndpoint).toBe(TEST_HOST);
    });
  });

  describe('fetchProjects', () => {
    beforeEach(() => {
      store.listProjectsEndpoint = TEST_HOST;
    });

    it('requests and transforms the project list', async () => {
      axiosMock.onGet(TEST_HOST).reply(HTTP_STATUS_OK, { projects: [sampleBackendProject] });

      await store.fetchProjects();

      expect(store.projects).toEqual([normalizedProject]);
      expect(store.connectSuccessful).toBe(true);
      expect(store.connectError).toBe(false);
      expect(store.isLoadingProjects).toBe(false);
    });

    it('strips out unnecessary project properties', async () => {
      axiosMock.onGet(TEST_HOST).reply(HTTP_STATUS_OK, {
        projects: [{ ...sampleBackendProject, extra_property: 'extra' }],
      });

      await store.fetchProjects();

      expect(store.projects).toEqual([normalizedProject]);
    });

    it('handles a server error', async () => {
      axiosMock.onGet(TEST_HOST).reply(HTTP_STATUS_BAD_REQUEST);

      await store.fetchProjects();

      expect(store.projects).toEqual([]);
      expect(store.connectSuccessful).toBe(false);
      expect(store.connectError).toBe(true);
      expect(store.isLoadingProjects).toBe(false);
    });

    it('sets isLoadingProjects=true mid-flight', () => {
      axiosMock.onGet(TEST_HOST).reply(() => new Promise(() => {}));

      store.fetchProjects();

      expect(store.isLoadingProjects).toBe(true);
    });

    describe('when starting a new request', () => {
      beforeEach(() => {
        axiosMock.onGet(TEST_HOST).reply(() => new Promise(() => {}));
        store.connectSuccessful = true;
        store.connectError = true;

        store.fetchProjects();
      });

      it('resets connect flags', () => {
        expect(store.connectSuccessful).toBe(false);
        expect(store.connectError).toBe(false);
      });
    });
  });

  describe('updateSettings', () => {
    beforeEach(() => {
      store.operationsSettingsEndpoint = TEST_HOST;
    });

    it('saves the page and refreshes on success', async () => {
      axiosMock.onPatch(TEST_HOST).reply(HTTP_STATUS_OK);

      await store.updateSettings();

      expect(axiosMock.history.patch).toHaveLength(1);
      expect(refreshCurrentPage).toHaveBeenCalled();
    });

    it('handles a server error and resets settingsLoading', async () => {
      axiosMock.onPatch(TEST_HOST).reply(HTTP_STATUS_BAD_REQUEST);

      await store.updateSettings();

      expect(axiosMock.history.patch).toHaveLength(1);
      expect(store.settingsLoading).toBe(false);
    });

    it('sets settingsLoading=true mid-flight', () => {
      axiosMock.onPatch(TEST_HOST).reply(() => new Promise(() => {}));

      store.updateSettings();

      expect(store.settingsLoading).toBe(true);
    });
  });

  describe('generic setters', () => {
    it.each([true, false])('sets `integrated` to `%s`', (payload) => {
      store.updateIntegrated(payload);

      expect(store.integrated).toBe(payload);
    });

    describe('when updating the api host', () => {
      beforeEach(() => {
        store.connectSuccessful = true;
        store.connectError = true;

        store.updateApiHost('new-host');
      });

      it('resets the connect success flag', () => {
        expect(store.apiHost).toBe('new-host');
        expect(store.connectSuccessful).toBe(false);
        expect(store.connectError).toBe(false);
      });
    });

    describe('when updating the token', () => {
      beforeEach(() => {
        store.connectSuccessful = true;
        store.connectError = true;

        store.updateToken('new-token');
      });

      it('resets the connect success flag', () => {
        expect(store.token).toBe('new-token');
        expect(store.connectSuccessful).toBe(false);
        expect(store.connectError).toBe(false);
      });
    });
  });
});
