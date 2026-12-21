import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { createAlert } from '~/alert';
import ModelSelectionApp from 'ee/ai/model_selection/app.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import FeatureSettings from 'ee/ai/model_selection/feature_settings.vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import aiNamespaceFeatureSettingsQuery from 'ee/ai/model_selection/graphql/get_ai_namepace_feature_settings.query.graphql';
import waitForPromises from 'helpers/wait_for_promises';

import { mockAiFeatureSettings } from './mock_data';

Vue.use(VueApollo);
jest.mock('~/alert');

describe('ModelSelectionApp', () => {
  let wrapper;

  const groupId = 'gid://gitlab/Group/1';
  const getAiNamespaceFeatureSettingsSuccessHandler = jest.fn().mockResolvedValue({
    data: {
      aiModelSelectionNamespaceSettings: {
        nodes: mockAiFeatureSettings,
        errors: [],
      },
    },
  });

  const createComponent = ({
    apolloHandlers = [
      [aiNamespaceFeatureSettingsQuery, getAiNamespaceFeatureSettingsSuccessHandler],
    ],
  } = {}) => {
    const mockApollo = createMockApollo([...apolloHandlers]);

    wrapper = shallowMountExtended(ModelSelectionApp, {
      apolloProvider: mockApollo,
      provide: {
        groupId,
      },
    });
  };

  const findTitle = () => wrapper.findByTestId('model-selection-title');
  const findFeatureSettings = () => wrapper.findComponent(FeatureSettings);

  it('has a title', () => {
    createComponent();

    expect(findTitle().text()).toBe('Model selection');
  });

  it('has a description', () => {
    createComponent();

    expect(wrapper.text()).toMatch(
      'Manage GitLab Duo by configuring and assigning models to AI-native features.',
    );
  });

  describe('when data is loading', () => {
    it('passes the correct loading state to `FeatureSettings`', () => {
      createComponent();

      expect(findFeatureSettings().props('isLoading')).toBe(true);
    });
  });

  describe('when the query succeeds', () => {
    beforeEach(async () => {
      createComponent();
      await waitForPromises();
    });

    it('passes the correct props to `FeatureSettings`', () => {
      expect(findFeatureSettings().props('isLoading')).toBe(false);
      expect(findFeatureSettings().props('featureSettings')).toEqual(mockAiFeatureSettings);
    });
  });

  describe('when the query throws an error', () => {
    beforeEach(async () => {
      createComponent({
        apolloHandlers: [[aiNamespaceFeatureSettingsQuery, jest.fn().mockRejectedValue('ERROR')]],
      });
      await waitForPromises();
    });

    it('displays an error message', () => {
      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({
          message: 'An error occurred while loading the AI feature settings. Please try again.',
        }),
      );
    });
  });
});
