import IntegrationForm from '~/clusters/forms/components/integration_form.vue';
import initIntegrationForm from '~/clusters/forms/show';
import { initVueApp } from '~/lib/utils/vue3compat/init_vue_app';

jest.mock('~/lib/utils/vue3compat/init_vue_app');

describe('initIntegrationForm', () => {
  afterEach(() => {
    document.body.innerHTML = '';
  });

  it('passes the parsed dataset to the integration form', () => {
    document.body.innerHTML = `
      <div id="js-cluster-details-form"
        data-enabled="false"
        data-editable="true"
        data-environment-scope="production"
        data-base-domain="example.com"
        data-auto-devops-help-path="/help/auto-devops"
        data-external-endpoint-help-path="/help/clusters#base-domain"></div>`;

    initIntegrationForm();

    expect(initVueApp).toHaveBeenCalledWith(
      expect.objectContaining({
        el: document.getElementById('js-cluster-details-form'),
        component: IntegrationForm,
        provide: {
          enabled: false,
          editable: true,
          environmentScope: 'production',
          baseDomain: 'example.com',
          autoDevopsHelpPath: '/help/auto-devops',
          externalEndpointHelpPath: '/help/clusters#base-domain',
        },
      }),
    );
  });
});
