import { GlIcon } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { INCIDENT_SEVERITY } from '~/sidebar/constants';
import SeverityToken from '~/sidebar/components/severity/severity.vue';

describe('SeverityToken', () => {
  let wrapper;

  function createComponent(props) {
    wrapper = shallowMount(SeverityToken, {
      propsData: {
        ...props,
      },
    });
  }

  const findIcon = () => wrapper.findComponent(GlIcon);

  it('renders severity token for each severity type', () => {
    Object.values(INCIDENT_SEVERITY).forEach((severity) => {
      createComponent({ severity });
      expect(findIcon().classes()).toContain(`icon-${severity.icon}`);
      expect(findIcon().attributes('name')).toBe(`severity-${severity.icon}`);
      expect(wrapper.text()).toBe(severity.label);
    });
  });

  describe('when `iconOnly` prop is set to `true`', () => {
    let severity;

    beforeEach(() => {
      severity = INCIDENT_SEVERITY.CRITICAL;
      createComponent({ severity, iconOnly: true });
    });

    it('renders only icon', () => {
      expect(findIcon().classes()).toContain(`icon-${severity.icon}`);
      expect(findIcon().attributes('name')).toBe(`severity-${severity.icon}`);
      expect(wrapper.text()).toBe('');
    });
  });

  describe('icon size', () => {
    describe('when iconSize is not specified', () => {
      let severity;

      beforeEach(() => {
        severity = INCIDENT_SEVERITY.HIGH;
        createComponent({ severity });
      });

      it('renders the icon in default size', () => {
        expect(findIcon().attributes('size')).toBe('12');
      });
    });

    it('renders the icon in provided size', () => {
      const severity = INCIDENT_SEVERITY.HIGH;
      const iconSize = 14;
      createComponent({ severity, iconSize });
      expect(findIcon().attributes('size')).toBe(`${iconSize}`);
    });
  });
});
