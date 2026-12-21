import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import getSessionAlert from 'ee/ai/duo_agents_platform/graphql/queries/get_session_alert.query.graphql';
import AgentSessionAlert from 'ee/ai/duo_agents_platform/pages/show/components/agent_session_alert.vue';
import {
  sessionAlertVariables,
  writeSessionAlert,
} from 'ee/ai/duo_agents_platform/utils/session_alert';

Vue.use(VueApollo);

describe('AgentSessionAlert', () => {
  let wrapper;
  let apolloProvider;

  const workflowId = '123';
  const alert = {
    message: 'Session has been restarted successfully.',
    variant: 'success',
    key: null,
  };

  const readAlert = () =>
    apolloProvider.defaultClient.readQuery({
      query: getSessionAlert,
      variables: sessionAlertVariables(workflowId),
    })?.sessionAlert ?? null;

  const createComponent = ({ isSidePanelView = false } = {}) => {
    apolloProvider = createMockApollo();
    writeSessionAlert(apolloProvider.defaultClient, workflowId, alert);

    wrapper = shallowMountExtended(AgentSessionAlert, {
      apolloProvider,
      propsData: { workflowId, alert },
      provide: { isSidePanelView },
    });
  };

  const findAlert = () => wrapper.findComponent(GlAlert);

  it('renders the message with its variant', () => {
    createComponent();

    expect(findAlert().props('variant')).toBe('success');
    expect(findAlert().text()).toBe(alert.message);
  });

  it.each`
    view            | isSidePanelView | classes
    ${'page'}       | ${false}        | ${[]}
    ${'side panel'} | ${true}         | ${['gl-mx-[--container-padding-x]', 'gl-mt-3']}
  `('spaces the alert for the $view view', ({ isSidePanelView, classes }) => {
    createComponent({ isSidePanelView });

    expect(findAlert().classes()).toEqual(classes);
  });

  describe('when the alert is dismissed', () => {
    it('clears the alert of the session', () => {
      createComponent();

      findAlert().vm.$emit('dismiss');

      expect(readAlert()).toBeNull();
    });
  });
});
