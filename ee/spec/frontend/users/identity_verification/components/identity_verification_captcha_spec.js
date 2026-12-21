import { nextTick } from 'vue';
import { shallowMount } from '@vue/test-utils';
import PhoneVerificationArkoseApp from 'ee/arkose_labs/components/phone_verification_arkose_app.vue';
import ReCaptcha from '~/captcha/captcha_modal.vue';
import IdentityVerificationCaptcha from 'ee/users/identity_verification/components/identity_verification_captcha.vue';

describe('Identity Verification Captcha component', () => {
  let wrapper;

  const findRecaptcha = () => wrapper.findComponent(ReCaptcha);
  const findArkose = () => wrapper.findComponent(PhoneVerificationArkoseApp);

  const createComponent = (props = {}) => {
    wrapper = shallowMount(IdentityVerificationCaptcha, {
      propsData: {
        showArkoseChallenge: false,
        showRecaptchaChallenge: false,
        ...props,
      },
    });
  };

  describe('When component loads', () => {
    beforeEach(() => {
      createComponent();
    });

    it('does not render either captcha', () => {
      expect(findRecaptcha().exists()).toBe(false);
      expect(findArkose().exists()).toBe(false);
    });
  });

  describe('when showArkoseChallenge prop is true', () => {
    beforeEach(() => {
      createComponent({ showArkoseChallenge: true });
    });

    it('renders arkose', () => {
      expect(findArkose().exists()).toBe(true);

      expect(findArkose().props()).toMatchObject({ resetSession: false });
    });

    it('emits `captcha-shown` event', () => {
      expect(wrapper.emitted('captcha-shown')).toHaveLength(1);
    });

    describe('when `challenge-solved` event is emitted', () => {
      beforeEach(async () => {
        findArkose().vm.$emit('challenge-solved', 'mock-arkose-token');
        await nextTick();
      });

      it('emits `captcha-solved` event', () => {
        expect(wrapper.emitted('captcha-solved')[0]).toEqual([
          { arkose_labs_token: 'mock-arkose-token' },
        ]);
      });
    });

    describe('when `verificationAttempts` prop is changed', () => {
      beforeEach(async () => {
        // setProps is justified here because we are testing the component's
        // reactive behavior which constitutes an exception
        // see https://docs.gitlab.com/ee/development/fe_guide/style/vue.html#setting-component-state

        await wrapper.setProps({
          verificationAttempts: 1,
        });
      });

      it('resets captcha', () => {
        expect(findArkose().props()).toMatchObject({
          resetSession: true,
        });
      });
    });
  });

  describe('when recaptcha is enabled', () => {
    beforeEach(() => {
      window.gon.recaptcha_sitekey = 'site-key';

      createComponent({ showRecaptchaChallenge: true });
    });

    it('renders recaptcha', () => {
      expect(findRecaptcha().exists()).toBe(true);

      expect(findRecaptcha().props()).toMatchObject({
        needsCaptchaResponse: true,
        captchaSiteKey: 'site-key',
        showModal: false,
        resetSession: false,
      });
    });

    it('emits `captcha-shown` event', () => {
      expect(wrapper.emitted('captcha-shown')).toHaveLength(1);
    });

    describe('when `received-captcha-response` event is emitted', () => {
      beforeEach(async () => {
        findRecaptcha().vm.$emit('received-captcha-response', 'mock-recaptcha-token');
        await nextTick();
      });

      it('emits `captcha-solved` event', () => {
        expect(wrapper.emitted('captcha-solved')[0]).toEqual([
          { 'g-recaptcha-response': 'mock-recaptcha-token' },
        ]);
      });
    });

    describe('when `verificationAttempts` prop is changed', () => {
      beforeEach(async () => {
        // setProps is justified here because we are testing the component's
        // reactive behavior which constitutes an exception
        // see https://docs.gitlab.com/ee/development/fe_guide/style/vue.html#setting-component-state

        await wrapper.setProps({
          verificationAttempts: 1,
        });
      });

      it('resets captcha', () => {
        expect(findRecaptcha().props()).toMatchObject({
          resetSession: true,
        });
      });
    });
  });
});
