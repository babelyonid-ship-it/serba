import { nextTick } from 'vue';
import {
  GlAlert,
  GlDisclosureDropdown,
  GlDisclosureDropdownItem,
  GlLoadingIcon,
  GlSearchBoxByType,
} from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { mockTracking, unmockTracking } from 'helpers/tracking_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { stubComponent } from 'helpers/stub_component';
import axios from '~/lib/utils/axios_utils';
import { downloadableArtifactsProjectPipelinePath } from '~/lib/utils/path_helpers/pipelines';
import { HTTP_STATUS_INTERNAL_SERVER_ERROR, HTTP_STATUS_OK } from '~/lib/utils/http_status';
import PipelineArtifactsDropdown from '~/ci/common/pipeline_artifacts_dropdown.vue';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { TRACKING_CATEGORIES } from '~/ci/constants';

describe('PipelineArtifactsDropdown', () => {
  let wrapper;
  let mockAxios;

  const artifacts = [
    { name: 'job my-artifact', path: '/download/path' },
    { name: 'job-2 my-artifact-2', path: '/download/path-two' },
  ];
  const newArtifacts = [{ name: 'job-3 my-new-artifact', path: '/new/download/path' }];
  const fullPath = 'root/ci-project';
  const pipelineId = 108;
  const endpointFor = (id) =>
    downloadableArtifactsProjectPipelinePath(fullPath, id, { format: 'json' });
  const endpoint = endpointFor(pipelineId);

  const createComponent = () => {
    wrapper = shallowMountExtended(PipelineArtifactsDropdown, {
      propsData: { fullPath, pipelineId },
      stubs: {
        GlAlert,
        GlDisclosureDropdown,
        GlDisclosureDropdownItem,
        GlSearchBoxByType: stubComponent(GlSearchBoxByType),
      },
    });
  };

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findAlert = () => wrapper.findByTestId('artifacts-fetch-error');
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findSearchBox = () => wrapper.findComponent(GlSearchBoxByType);
  const findEmptyMessage = () => wrapper.findByTestId('artifacts-empty-message');
  const findItems = () =>
    findDropdown()
      .props('items')
      .map(({ text, href }) => ({ name: text, path: href }));
  const findItemNames = () =>
    wrapper.findAllComponents(GlDisclosureDropdownItem).wrappers.map((item) => item.text());

  const open = () => findDropdown().vm.$emit('shown');
  const openAndWait = async () => {
    open();
    await waitForPromises();
  };

  beforeEach(() => {
    mockAxios = new MockAdapter(axios);
  });

  afterEach(() => {
    mockAxios.restore();
  });

  it('does not fetch the artifacts before it opens', () => {
    createComponent();

    expect(mockAxios.history.get).toHaveLength(0);
  });

  describe('while the first request runs', () => {
    beforeEach(async () => {
      mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_OK, { artifacts });
      createComponent();
      open();
      await nextTick();
    });

    it('shows a loading icon and no empty message', () => {
      expect(findLoadingIcon().exists()).toBe(true);
      expect(findEmptyMessage().exists()).toBe(false);
    });
  });

  describe('with artifacts', () => {
    beforeEach(async () => {
      mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_OK, { artifacts });
      createComponent();
      await openAndWait();
    });

    it('lists the artifacts as download links', () => {
      expect(findItems()).toEqual(artifacts);
      expect(findItemNames()).toEqual(artifacts.map(({ name }) => name));
      expect(findLoadingIcon().exists()).toBe(false);
      expect(findEmptyMessage().exists()).toBe(false);
    });

    it('shows a focused search box', () => {
      expect(findSearchBox().attributes('autofocus')).toBeDefined();
    });

    describe('with a search query', () => {
      beforeEach(async () => {
        findSearchBox().vm.$emit('input', 'job-2');
        await nextTick();
      });

      it('lists the matching artifacts', () => {
        expect(findItems()).toEqual([artifacts[1]]);
      });

      describe('after the dropdown closes', () => {
        beforeEach(async () => {
          findDropdown().vm.$emit('hidden');
          await nextTick();
        });

        it('clears the query', () => {
          expect(findSearchBox().props('value')).toBe('');
          expect(findItems()).toEqual(artifacts);
        });
      });
    });

    describe('with a search query that matches nothing', () => {
      beforeEach(async () => {
        findSearchBox().vm.$emit('input', 'nothing');
        await nextTick();
      });

      it('shows the empty message', () => {
        expect(findEmptyMessage().text()).toBe('No artifacts found');
      });
    });

    describe('while a refetch runs', () => {
      beforeEach(async () => {
        mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_OK, { artifacts: newArtifacts });
        open();
        await nextTick();
      });

      it('keeps the current list, without a loading icon', () => {
        expect(findItems()).toEqual(artifacts);
        expect(findLoadingIcon().exists()).toBe(false);
      });

      it('then lists the new artifacts', async () => {
        await waitForPromises();

        expect(findItems()).toEqual(newArtifacts);
      });
    });

    describe('with a failing refetch', () => {
      beforeEach(async () => {
        mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR);
        await openAndWait();
      });

      it('shows the error and keeps the current list', () => {
        expect(findAlert().text()).toBe('Could not load artifacts.');
        expect(findItems()).toEqual(artifacts);
      });

      it('hides the error after a successful refetch', async () => {
        mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_OK, { artifacts });
        await openAndWait();

        expect(findAlert().exists()).toBe(false);
      });

      describe('with a search query that matches nothing', () => {
        beforeEach(async () => {
          findSearchBox().vm.$emit('input', 'nothing');
          await nextTick();
        });

        it('shows the empty message next to the error', () => {
          expect(findAlert().exists()).toBe(true);
          expect(findEmptyMessage().text()).toBe('No artifacts found');
        });
      });
    });

    describe('after the pipeline changes', () => {
      beforeEach(async () => {
        await wrapper.setProps({ pipelineId: pipelineId + 1 });
      });

      it('clears the list of the old pipeline', () => {
        expect(findItems()).toEqual([]);
      });

      it('fetches the artifacts of the new pipeline', async () => {
        mockAxios.onGet(endpointFor(pipelineId + 1)).replyOnce(HTTP_STATUS_OK, {
          artifacts: newArtifacts,
        });
        await openAndWait();

        expect(findItems()).toEqual(newArtifacts);
      });
    });
  });

  describe('when the pipeline changes during a request', () => {
    let respond;

    beforeEach(async () => {
      mockAxios.onGet(endpoint).replyOnce(
        () =>
          new Promise((resolve) => {
            respond = () => resolve([HTTP_STATUS_OK, { artifacts }]);
          }),
      );
      createComponent();
      await openAndWait();

      await wrapper.setProps({ pipelineId: pipelineId + 1 });
      respond();
      await waitForPromises();
    });

    it('ignores the response for the old pipeline', () => {
      expect(findItems()).toEqual([]);
      expect(findLoadingIcon().exists()).toBe(false);
    });
  });

  describe('without artifacts', () => {
    beforeEach(async () => {
      mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_OK, { artifacts: [] });
      createComponent();
      await openAndWait();
    });

    it('shows the empty message and no search box', () => {
      expect(findEmptyMessage().text()).toBe('No artifacts found');
      expect(findSearchBox().exists()).toBe(false);
      expect(findLoadingIcon().exists()).toBe(false);
    });
  });

  describe('with a failing first request', () => {
    beforeEach(async () => {
      jest.spyOn(Sentry, 'captureException');
      mockAxios.onGet(endpoint).replyOnce(HTTP_STATUS_INTERNAL_SERVER_ERROR);
      createComponent();
      await openAndWait();
    });

    it('shows the error, without the empty message', () => {
      expect(findAlert().text()).toBe('Could not load artifacts.');
      expect(findEmptyMessage().exists()).toBe(false);
      expect(findLoadingIcon().exists()).toBe(false);
    });

    it('reports the error to Sentry', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
    });
  });

  describe('tracking', () => {
    afterEach(() => {
      unmockTracking();
    });

    it('tracks each open', () => {
      createComponent();
      const trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);

      open();

      expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_artifacts_dropdown', {
        label: TRACKING_CATEGORIES.table,
      });
    });
  });
});
