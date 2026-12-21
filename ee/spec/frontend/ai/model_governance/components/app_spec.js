import { GlButton, GlSkeletonLoader } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { createAlert } from '~/alert';
import App from 'ee/ai/model_governance/components/app.vue';
import getModelBoundaryQuery from 'ee/ai/model_governance/graphql/get_model_boundary.query.graphql';
import updateModelBoundaryMutation from 'ee/ai/model_governance/graphql/update_model_boundary.mutation.graphql';
import { boundaryResponse, mockBoundary, mockModels, updateResponse } from '../mock_data';

jest.mock('~/alert');

Vue.use(VueApollo);

describe('ModelGovernanceApp', () => {
  let wrapper;
  let apollo;
  let boundaryHandler;
  let updateHandler;
  const toast = jest.fn();

  const createComponent = ({ boundary = boundaryResponse(), update } = {}) => {
    boundaryHandler = jest.fn().mockResolvedValue(boundary);
    updateHandler = update || jest.fn().mockResolvedValue(updateResponse());
    apollo = createControlledMockApollo([
      [getModelBoundaryQuery, boundaryHandler],
      [updateModelBoundaryMutation, updateHandler],
    ]);

    wrapper = mountExtended(App, {
      apolloProvider: apollo.apolloProvider,
      propsData: { fullPath: 'acme' },
      mocks: { $toast: { show: toast } },
    });
  };

  const findSummary = () => wrapper.findByTestId('boundary-summary');
  const findSaveState = () => wrapper.findByTestId('save-state');
  const findSave = () => wrapper.findByTestId('save-button');
  const findSaveButton = () =>
    wrapper
      .findAllComponents(GlButton)
      .wrappers.find((button) => button.attributes('data-testid') === 'save-button');
  const loadBoundary = () => apollo.resolveQuery(getModelBoundaryQuery);
  const finishSave = () => apollo.resolveMutation(updateModelBoundaryMutation);
  const findCancel = () => wrapper.findByTestId('cancel-button');
  const findCheckbox = (name) =>
    wrapper
      .findAll('input[type="checkbox"]')
      .wrappers.find(
        (input) =>
          input.attributes('aria-label') === name ||
          wrapper.find(`label[for="${input.attributes('id')}"]`).text() === name,
      );
  const findRow = (name) =>
    wrapper.findAll('tbody tr').wrappers.find((row) => row.text().includes(name));
  const expand = async () => {
    await wrapper.findByTestId('settings-block-toggle').trigger('click');
  };
  const setChecked = async (input, checked) => {
    input.setChecked(checked);
    await waitForPromises();
  };
  const sections = () => wrapper.findAll('h2').wrappers.map((h) => h.text());

  describe('while the boundary loads', () => {
    it('shows the heading and a skeleton, and no count', () => {
      createComponent();

      expect(wrapper.find('h1').text()).toBe('Model governance');
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
      expect(wrapper.text()).not.toMatch(/models allowed/);
    });
  });

  describe('for a group', () => {
    beforeEach(async () => {
      createComponent();
      await loadBoundary();
    });

    it('queries the group boundary', () => {
      expect(boundaryHandler).toHaveBeenCalledWith({ fullPath: 'acme' });
    });

    it('shows the intro with the group name', () => {
      expect(wrapper.text()).toContain(
        'Choose which models GitLab Duo can use in acme. Subgroups and projects inherit these settings and can only narrow them.',
      );
    });

    it('shows the sections in order', () => {
      expect(sections()).toEqual(['Provenance', 'Providers', 'Model families', 'Models']);
    });

    it('shows the developer the query returns for each model', async () => {
      await expand();

      expect(findRow('Codestral 25.01').text()).toContain('Mistral AI · developed in France');
    });

    it('shows the saved state', () => {
      expect(findSummary().text()).toContain('2 of 6 models allowed');
      expect(findSaveState().text()).toBe('All changes saved.');
    });

    describe('when Allow is unchecked for a model', () => {
      beforeEach(async () => {
        await expand();
        await setChecked(findCheckbox('Allow GPT-6 Astra'), false);
      });

      it('asks for a reason with Cost chosen', () => {
        const select = findRow('GPT-6 Astra').find('select');

        expect(select.element.value).toBe('COST');
        expect(findRow('GPT-6 Astra').text()).toContain('Reason');
      });

      it('previews the block', () => {
        expect(findSummary().text()).toContain('1 of 6 models allowed');
        expect(findRow('GPT-6 Astra').text()).toContain('Reason: Cost');
        expect(findRow('GPT-6 Astra').text()).not.toContain('Set by');
        expect(findSaveState().text()).toBe(
          'Unsaved changes. After you save: 1 of 6 models allowed (now 2).',
        );
      });

      it('changes the reason', async () => {
        await findRow('GPT-6 Astra').find('select').setValue('NO_ZDR');
        await waitForPromises();

        expect(findRow('GPT-6 Astra').text()).toContain('Reason: No zero data retention');
      });

      it('restores the saved state on Cancel', async () => {
        await findCancel().trigger('click');

        expect(findCheckbox('Allow GPT-6 Astra').element.checked).toBe(true);
        expect(findSaveState().text()).toBe('All changes saved.');
      });

      it('sends all four lists with their reasons on save', async () => {
        await findSave().trigger('click');
        await finishSave();

        expect(updateHandler).toHaveBeenCalledWith({
          input: {
            fullPath: 'acme',
            excludedDeveloperCountries: ['CN'],
            blockedFamilies: [],
            blockedProviders: [],
            blockedModels: [
              { baseModel: 'claude_opus_5', reason: 'COST' },
              { baseModel: 'gpt_6_astra', reason: 'COST' },
            ],
          },
        });
      });
    });

    it('previews a family and a provider block in the summary and Status', async () => {
      await setChecked(findCheckbox('Codestral'), false);
      await expand();

      expect(findRow('Codestral 25.01').text()).toContain('Codestral models are blocked');
      expect(findRow('Codestral 25.01').text()).not.toContain('Set by');
      expect(findSummary().text()).toContain('1 model blocked by family');

      await setChecked(findCheckbox('Codestral'), true);
      await setChecked(findCheckbox('OpenAI'), false);

      expect(findRow('GPT-6 Astra').text()).toContain('No allowed provider');
      expect(findSummary().text()).toContain('1 model with no allowed provider');
    });

    it('disables Allow for a model a family blocks, and saves the family without blocking the model', async () => {
      await setChecked(findCheckbox('Claude'), false);
      await setChecked(findCheckbox('Codestral'), false);
      await expand();

      expect(findCheckbox('Allow Codestral 25.01').element.checked).toBe(false);
      expect(findCheckbox('Allow Codestral 25.01').attributes('disabled')).toBeDefined();
      expect(findCheckbox('Allow Claude Opus 5').attributes('disabled')).toBeDefined();

      await findSave().trigger('click');
      await finishSave();

      expect(updateHandler.mock.calls[0][0].input).toMatchObject({
        blockedFamilies: ['Claude', 'Codestral'],
        blockedModels: [{ baseModel: 'claude_opus_5', reason: 'COST' }],
      });
    });
  });

  describe('when no model has a recorded developer country', () => {
    const modelsWithoutCountries = mockModels.map((node) => ({
      ...node,
      developerCountry: null,
      ...(node.rule === 'boundary.provenance'
        ? { status: 'ALLOWED', rule: null, setBy: null }
        : {}),
    }));

    describe('and no country is excluded', () => {
      beforeEach(async () => {
        createComponent({
          boundary: boundaryResponse(
            mockBoundary({
              models: modelsWithoutCountries,
              excludedDeveloperCountries: [],
              allowed: 5,
            }),
          ),
        });
        await loadBoundary();
      });

      it('hides the Provenance section', () => {
        expect(sections()).toEqual(['Providers', 'Model families', 'Models']);
      });

      it('does not mention provenance in the summary', () => {
        expect(findSummary().text()).toContain('5 of 6 models allowed');
        expect(findSummary().text()).not.toContain('provenance');
      });
    });

    describe('and the saved boundary excludes a country', () => {
      beforeEach(async () => {
        createComponent({
          boundary: boundaryResponse(
            mockBoundary({
              models: mockModels.map((node) => ({
                ...node,
                developerCountry: null,
                ...(node.status === 'ALLOWED'
                  ? { status: 'BLOCKED', rule: 'boundary.provenance', setBy: 'acme' }
                  : {}),
              })),
              excludedDeveloperCountries: ['CN'],
              allowed: 0,
            }),
          ),
        });
        await loadBoundary();
      });

      it('shows the Provenance section, so the exclusion can be lifted', async () => {
        expect(sections()).toEqual(['Provenance', 'Providers', 'Model families', 'Models']);

        await setChecked(findCheckbox('Exclude models developed in China'), false);
        await findSave().trigger('click');
        await finishSave();

        expect(updateHandler.mock.calls[0][0].input.excludedDeveloperCountries).toEqual([]);
      });
    });
  });

  describe('saving', () => {
    it('keeps an excluded country the page has no checkbox for', async () => {
      createComponent({
        boundary: boundaryResponse(mockBoundary({ excludedDeveloperCountries: ['CN', 'RU'] })),
      });
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
      await finishSave();

      expect(updateHandler.mock.calls[0][0].input.excludedDeveloperCountries).toEqual([
        'CN',
        'RU',
        'US',
      ]);
    });

    it('shows the errors of the payload and keeps the draft', async () => {
      createComponent({
        update: jest.fn().mockResolvedValue(updateResponse({ errors: ['Nope.'] })),
      });
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
      await finishSave();

      expect(createAlert).toHaveBeenCalledWith({ message: 'Nope.' });
      expect(findCheckbox('Exclude models developed in the United States').element.checked).toBe(
        true,
      );
      expect(findSaveState().text()).toContain('Unsaved changes.');
      expect(toast).not.toHaveBeenCalled();
    });

    describe('when the request fails', () => {
      it('shows an alert', async () => {
        createComponent({ update: jest.fn().mockRejectedValue(new Error('boom')) });
        await loadBoundary();
        await setChecked(findCheckbox('Exclude models developed in the United States'), true);
        await findSave().trigger('click');
        await finishSave();

        expect(createAlert).toHaveBeenCalledWith(
          expect.objectContaining({ message: 'The changes could not be saved. Try again.' }),
        );
        expect(findSaveState().text()).toContain('Unsaved changes.');
      });
    });

    it('shows the saved boundary from the response without loading it again', async () => {
      const saved = mockBoundary({
        excludedDeveloperCountries: ['CN', 'US'],
        models: mockModels.map((node) =>
          node.developerCountry === 'US' && node.status === 'ALLOWED'
            ? { ...node, status: 'BLOCKED', rule: 'boundary.provenance', setBy: 'acme' }
            : node,
        ),
        allowed: 1,
      });
      createComponent({ update: jest.fn().mockResolvedValue(updateResponse({ boundary: saved })) });
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
      await finishSave();

      expect(boundaryHandler).toHaveBeenCalledTimes(1);
      expect(toast).toHaveBeenCalledWith('Changes saved.');
      expect(findSaveState().text()).toBe('All changes saved.');
      expect(findSaveButton().props('disabled')).toBe(true);
      expect(findSummary().text()).toContain('1 of 6 models allowed');
      expect(findCheckbox('Exclude models developed in the United States').element.checked).toBe(
        true,
      );
    });
  });

  describe('while a save is in flight', () => {
    beforeEach(async () => {
      createComponent();
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
    });

    it('shows Save as loading and disabled until the response arrives', async () => {
      expect(findSaveButton().props()).toMatchObject({ loading: true, disabled: true });

      await finishSave();

      expect(findSaveButton().props()).toMatchObject({ loading: false, disabled: true });
    });

    it('keeps a change made after the save started', async () => {
      await setChecked(findCheckbox('OpenAI'), false);
      await finishSave();

      expect(toast).toHaveBeenCalledWith('Changes saved.');
      expect(findCheckbox('OpenAI').element.checked).toBe(false);
      expect(findSaveState().text()).toContain('Unsaved changes.');
    });
  });

  describe('when the save commits while the model catalog is down', () => {
    beforeEach(async () => {
      const saved = mockBoundary({ excludedDeveloperCountries: ['CN', 'US'] });
      createComponent({
        update: jest.fn().mockResolvedValue({
          data: {
            aiModelBoundaryUpdate: {
              __typename: 'AiModelBoundaryUpdatePayload',
              boundary: { ...saved, models: null, summary: null },
              errors: [],
            },
          },
          errors: [{ message: 'The model catalog is unavailable.' }],
        }),
      });
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
      await finishSave();
    });

    it('says the changes are saved, with no error', () => {
      expect(toast).toHaveBeenCalledWith('Changes saved.');
      expect(createAlert).not.toHaveBeenCalled();
    });

    it('keeps the form with the saved lists and the last roster', () => {
      expect(findSaveState().text()).toBe('All changes saved.');
      expect(findCheckbox('Exclude models developed in the United States').element.checked).toBe(
        true,
      );
      expect(findSummary().text()).toContain('2 of 6 models allowed');
    });
  });

  describe('after a failed save', () => {
    it('clears the error once a later save succeeds', async () => {
      const dismiss = jest.fn();
      createAlert.mockReturnValue({ dismiss });
      createComponent({
        update: jest
          .fn()
          .mockRejectedValueOnce(new Error('boom'))
          .mockResolvedValue(updateResponse()),
      });
      await loadBoundary();
      await setChecked(findCheckbox('Exclude models developed in the United States'), true);
      await findSave().trigger('click');
      await finishSave();

      expect(dismiss).not.toHaveBeenCalled();

      await findSave().trigger('click');
      await finishSave();

      expect(dismiss).toHaveBeenCalledTimes(1);
    });
  });

  describe('when the catalog lists no models', () => {
    it('reports the empty roster to Sentry with the load error', async () => {
      createComponent({ boundary: boundaryResponse(mockBoundary({ models: [], allowed: 0 })) });
      await loadBoundary();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: 'Model governance settings could not be loaded. Refresh the page to try again.',
          captureError: true,
          error: new Error('Model governance roster was empty'),
        }),
      );
    });
  });

  describe('when the boundary cannot be loaded', () => {
    it.each`
      description                      | boundary
      ${'the query fails'}             | ${{ errors: [{ message: 'The model catalog is unavailable.' }] }}
      ${'the catalog lists no models'} | ${boundaryResponse(mockBoundary({ models: [], allowed: 0 }))}
    `('shows an alert and no form: $description', async ({ boundary }) => {
      createComponent({ boundary });
      await loadBoundary();

      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: 'Model governance settings could not be loaded. Refresh the page to try again.',
        }),
      );
      expect(findSummary().exists()).toBe(false);
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(false);
      expect(findSave().exists()).toBe(false);
    });
  });
});
