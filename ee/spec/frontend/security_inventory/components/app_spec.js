import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SecurityInventoryApp from 'ee/security_inventory/components/app.vue';
import BlsaWhatsNewSpotlight from 'ee/vue_shared/components/blsa_whats_new_spotlight.vue';

describe('SecurityInventoryApp', () => {
  let wrapper;

  const createComponent = ({ provide = {} } = {}) => {
    wrapper = shallowMountExtended(SecurityInventoryApp, {
      provide: {
        showBlsaSpotlight: false,
        canAdminRootGroup: false,
        blsaModelSelectionPath: '/groups/test/-/settings/gitlab_duo/model_selection',
        ...provide,
      },
    });
  };

  const findBlsaSpotlight = () => wrapper.findComponent(BlsaWhatsNewSpotlight);

  describe('BLSA spotlight', () => {
    describe('when showBlsaSpotlight is true', () => {
      beforeEach(() => {
        createComponent({ provide: { showBlsaSpotlight: true } });
      });

      it('renders it', () => {
        expect(findBlsaSpotlight().exists()).toBe(true);
      });
    });

    describe('when showBlsaSpotlight is false', () => {
      beforeEach(() => {
        createComponent({ provide: { showBlsaSpotlight: false } });
      });

      it('does not render it', () => {
        expect(findBlsaSpotlight().exists()).toBe(false);
      });
    });

    it('passes canAdminRootGroup as canAct and the Model selection path through', () => {
      createComponent({ provide: { showBlsaSpotlight: true, canAdminRootGroup: true } });

      expect(findBlsaSpotlight().props()).toMatchObject({
        canAct: true,
        modelSelectionPath: '/groups/test/-/settings/gitlab_duo/model_selection',
      });
    });
  });
});
