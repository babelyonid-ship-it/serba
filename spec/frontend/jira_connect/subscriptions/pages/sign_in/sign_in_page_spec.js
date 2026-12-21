import { shallowMount } from '@vue/test-utils';
import { createTestingPinia } from '@pinia/testing';
import { PiniaVuePlugin } from 'pinia';
import Vue from 'vue';

import SignInPage from '~/jira_connect/subscriptions/pages/sign_in/sign_in_page.vue';
import SignInGitlabCom from '~/jira_connect/subscriptions/pages/sign_in/sign_in_gitlab_com.vue';
import SignInGitlabMultiversion from '~/jira_connect/subscriptions/pages/sign_in/sign_in_gitlab_multiversion/index.vue';

Vue.use(PiniaVuePlugin);

describe('SignInPage', () => {
  let wrapper;

  const findSignInGitlabCom = () => wrapper.findComponent(SignInGitlabCom);
  const findSignInGitabMultiversion = () => wrapper.findComponent(SignInGitlabMultiversion);

  const createComponent = ({ publicKeyStorageEnabled, hasContextJwt = false } = {}) => {
    const pinia = createTestingPinia();

    wrapper = shallowMount(SignInPage, {
      global: { plugins: [pinia] },
      provide: { hasContextJwt },
      propsData: {
        hasSubscriptions: false,
        publicKeyStorageEnabled,
      },
    });
  };

  describe.each`
    publicKeyStorageEnabled | shouldRenderDotCom | shouldRenderMultiversion
    ${true}                 | ${false}           | ${true}
    ${false}                | ${true}            | ${false}
  `(
    'when publicKeyStorageEnabled is $publicKeyStorageEnabled',
    ({ publicKeyStorageEnabled, shouldRenderDotCom, shouldRenderMultiversion }) => {
      beforeEach(() => {
        createComponent({ publicKeyStorageEnabled });
      });

      it(`${shouldRenderMultiversion ? 'renders the multiversion' : 'renders the GitLab.com'} sign in component`, () => {
        expect(findSignInGitlabCom().exists()).toBe(shouldRenderDotCom);
        expect(findSignInGitabMultiversion().exists()).toBe(shouldRenderMultiversion);
      });
    },
  );

  describe('when the page has a GitLab-minted token', () => {
    beforeEach(() => {
      createComponent({ publicKeyStorageEnabled: true, hasContextJwt: true });
    });

    it('hides the GitLab version form', () => {
      expect(findSignInGitlabCom().exists()).toBe(true);
      expect(findSignInGitabMultiversion().exists()).toBe(false);
    });
  });
});
