import { GlLink, GlIcon, GlBadge } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import AgentIntegrationStatusRow from '~/clusters/agents/components/agent_integration_status_row.vue';

const defaultProps = {
  text: 'Default integration status',
};

describe('IntegrationStatus', () => {
  let wrapper;

  const createWrapper = ({ props = {}, glFeatures = {}, glLicensedFeatures = {} } = {}) => {
    wrapper = shallowMount(AgentIntegrationStatusRow, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      provide: {
        glLicensedFeatures,
        glFeatures,
      },
    });
  };

  const findLink = () => wrapper.findComponent(GlLink);
  const findIcon = () => wrapper.findComponent(GlIcon);
  const findBadge = () => wrapper.findComponent(GlBadge);

  describe('icon', () => {
    const icon = 'status-success';
    const iconClass = 'gl-text-success';

    describe.each`
      props                  | iconName         | iconClassName
      ${{ icon, iconClass }} | ${icon}          | ${iconClass}
      ${{ icon }}            | ${icon}          | ${'!gl-fill-icon-info'}
      ${{ iconClass }}       | ${'information'} | ${iconClass}
      ${null}                | ${'information'} | ${'!gl-fill-icon-info'}
    `('when props are $props', ({ props, iconName, iconClassName }) => {
      beforeEach(() => {
        createWrapper({ props });
      });

      it('displays the icon with its name and class', () => {
        expect(findIcon().props('name')).toBe(iconName);
        expect(findIcon().attributes('class')).toContain(iconClassName);
      });
    });
  });

  describe('helpUrl', () => {
    describe('when provided in props', () => {
      const props = {
        helpUrl: 'help-page-path',
      };

      beforeEach(() => {
        createWrapper({ props });
      });

      it('displays a link with the correct help url', () => {
        expect(findLink().attributes('href')).toBe(props.helpUrl);
        expect(findLink().text()).toBe(defaultProps.text);
      });
    });

    describe("when it's not provided", () => {
      beforeEach(() => {
        createWrapper();
      });

      it('displays the text without a link', () => {
        expect(findLink().exists()).toBe(false);
        expect(wrapper.text()).toBe(defaultProps.text);
      });
    });
  });

  describe('badge', () => {
    describe('when featureName is not provided', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('does not display premium feature badge', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when featureName is provided and is available for the project via glFeatures', () => {
      beforeEach(() => {
        createWrapper({ props: { featureName: 'feature' }, glFeatures: { feature: true } });
      });

      it('does not display premium feature badge', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when featureName is provided and is available for the project via glLicensedFeatures', () => {
      beforeEach(() => {
        createWrapper({
          props: { featureName: 'feature' },
          glLicensedFeatures: { feature: true },
        });
      });

      it('does not display premium feature badge', () => {
        expect(findBadge().exists()).toBe(false);
      });
    });

    describe('when featureName is provided and is not available for the project via glFeatures', () => {
      beforeEach(() => {
        createWrapper({ props: { featureName: 'feature' }, glFeatures: { feature: false } });
      });

      it('displays premium feature badge', () => {
        expect(findBadge().props()).toMatchObject({
          icon: 'license',
          variant: 'tier',
        });
        expect(findBadge().text()).toBe('Premium');
      });
    });

    describe('when featureName is provided and is not available for the project via glLicensedFeatures', () => {
      beforeEach(() => {
        createWrapper({
          props: { featureName: 'feature' },
          glLicensedFeatures: { feature: false },
        });
      });

      it('displays premium feature badge', () => {
        expect(findBadge().props()).toMatchObject({
          icon: 'license',
          variant: 'tier',
        });
        expect(findBadge().text()).toBe('Premium');
      });
    });
  });
});
