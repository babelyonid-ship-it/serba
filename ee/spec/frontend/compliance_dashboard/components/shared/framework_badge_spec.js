import { GlLabel, GlButton, GlPopover } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { getIdFromGraphQLId } from '~/graphql_shared/utils';
import { visitUrl } from '~/lib/utils/url_utility';

import FrameworkBadge from 'ee/compliance_dashboard/components/shared/framework_badge.vue';

import { ROUTE_EDIT_FRAMEWORK, ROUTE_FRAMEWORKS } from 'ee/compliance_dashboard/constants';
import { complianceFramework } from '../../mock_data';

jest.mock('~/lib/utils/url_utility', () => ({
  visitUrl: jest.fn().mockName('visitUrlMock'),
}));

describe('FrameworkBadge component', () => {
  let wrapper;
  let routerPushMock;

  const findLabel = () => wrapper.findComponent(GlLabel);
  const findTooltip = () => wrapper.findComponent(GlPopover);
  const findCtaButton = () => wrapper.findComponent(GlPopover).findComponent(GlButton);

  const createComponent = (props = {}, provide = {}) => {
    routerPushMock = jest.fn();
    return shallowMount(FrameworkBadge, {
      propsData: {
        popoverMode: 'details',
        ...props,
      },
      provide: {
        namespaceId: 'gid://gitlab/Group/1',
        ...provide,
      },
      mocks: {
        $router: { push: routerPushMock },
      },
    });
  };

  describe('popover modes', () => {
    it('renders edit button in edit mode', () => {
      wrapper = createComponent({ framework: complianceFramework, popoverMode: 'edit' });

      expect(findCtaButton().text()).toBe('Edit the framework');
    });

    it('renders view details button in details mode', () => {
      wrapper = createComponent({ framework: complianceFramework, popoverMode: 'details' });

      expect(findCtaButton().text()).toBe('View the framework details');
    });

    it('renders disabled view details button in disabled mode', () => {
      wrapper = createComponent({ framework: complianceFramework, popoverMode: 'disabled' });

      const button = findCtaButton();
      expect(button.text()).toBe('View the framework details');
      expect(button.props('disabled')).toBe(true);
    });

    it('shows disabled message in disabled mode', () => {
      wrapper = createComponent({ framework: complianceFramework, popoverMode: 'disabled' });

      expect(findTooltip().text()).toContain(
        'Only group owners and maintainers can view the framework details',
      );
    });

    it('does not render popover in hidden mode', () => {
      wrapper = createComponent({ framework: complianceFramework, popoverMode: 'hidden' });

      expect(findTooltip().exists()).toBe(false);
    });
  });

  describe('CSP framework detection', () => {
    describe('when framework is from different namespace', () => {
      beforeEach(() => {
        const cspFramework = {
          ...complianceFramework,
          namespace: { id: 'gid://gitlab/Group/2' },
        };
        wrapper = createComponent(
          { framework: cspFramework, popoverMode: 'details' },
          { namespaceId: 'gid://gitlab/Group/1' },
        );
      });

      it('shows CSP framework message', () => {
        expect(findTooltip().text()).toContain('Instance level compliance framework');
      });
    });

    describe('when framework is from same namespace', () => {
      beforeEach(() => {
        const localFramework = {
          ...complianceFramework,
          namespace: { id: 'gid://gitlab/Group/1' },
        };
        wrapper = createComponent(
          { framework: localFramework, popoverMode: 'details' },
          { namespaceId: 'gid://gitlab/Group/1' },
        );
      });

      it('does not show CSP framework message', () => {
        expect(findTooltip().text()).not.toContain('Instance level compliance framework');
      });
    });

    describe('when framework namespace is null for a private CSP group', () => {
      beforeEach(() => {
        const privateCspFramework = {
          ...complianceFramework,
          namespaceId: 'gid://gitlab/Group/2',
          namespace: null,
        };
        wrapper = createComponent(
          { framework: privateCspFramework, popoverMode: 'details' },
          { namespaceId: 'gid://gitlab/Group/1' },
        );
      });

      it('shows CSP framework message', () => {
        expect(findTooltip().text()).toContain('Instance level compliance framework');
      });
    });

    describe('when framework namespace is null during rolling upgrade', () => {
      beforeEach(() => {
        const localFramework = {
          ...complianceFramework,
          namespaceId: 'gid://gitlab/Group/1',
          namespace: null,
        };
        wrapper = createComponent(
          { framework: localFramework, popoverMode: 'details' },
          { namespaceId: 'gid://gitlab/Group/1' },
        );
      });

      it('does not show CSP framework message', () => {
        expect(findTooltip().text()).not.toContain('Instance level compliance framework');
      });
    });

    describe('when framework has no namespace field', () => {
      beforeEach(() => {
        const frameworkWithoutNamespace = {
          ...complianceFramework,
        };
        wrapper = createComponent(
          { framework: frameworkWithoutNamespace, popoverMode: 'details' },
          { namespaceId: 'gid://gitlab/Group/1' },
        );
      });

      it('does not show CSP framework message', () => {
        expect(findTooltip().text()).not.toContain('Instance level compliance framework');
      });
    });

    describe('when namespaceId is not injected', () => {
      beforeEach(() => {
        const cspFramework = {
          ...complianceFramework,
          namespace: { id: 'gid://gitlab/Group/2' },
        };
        wrapper = createComponent(
          { framework: cspFramework, popoverMode: 'details' },
          { namespaceId: null },
        );
      });

      it('does not show CSP framework message', () => {
        expect(findTooltip().text()).not.toContain('Instance level compliance framework');
      });
    });

    it('correctly identifies CSP framework using numeric IDs', () => {
      const cspFramework = {
        ...complianceFramework,
        namespace: { id: 'gid://gitlab/Group/999' },
      };

      wrapper = createComponent(
        { framework: cspFramework, popoverMode: 'details' },
        { namespaceId: 'gid://gitlab/Group/123' },
      );

      expect(wrapper.vm.isCSPFramework).toBe(true);
      expect(findTooltip().text()).toContain('Instance level compliance framework');
    });
  });

  describe('navigation behavior', () => {
    describe('when edit button is clicked', () => {
      beforeEach(async () => {
        wrapper = createComponent({ framework: complianceFramework, popoverMode: 'edit' });
        await findCtaButton().vm.$emit('click', new MouseEvent('click'));
      });

      it('navigates to edit page', () => {
        expect(routerPushMock).toHaveBeenCalledWith({
          name: ROUTE_EDIT_FRAMEWORK,
          params: {
            id: getIdFromGraphQLId(complianceFramework.id),
          },
        });
      });
    });

    describe('when view details is clicked', () => {
      beforeEach(async () => {
        wrapper = createComponent({ framework: complianceFramework, popoverMode: 'details' });
        await findCtaButton().vm.$emit('click', new MouseEvent('click'));
      });

      it('navigates to framework details', () => {
        expect(routerPushMock).toHaveBeenCalledWith({
          name: ROUTE_FRAMEWORKS,
          query: {
            id: getIdFromGraphQLId(complianceFramework.id),
          },
        });
      });
    });

    describe('when viewDetailsUrl is provided', () => {
      const viewDetailsUrl = 'http://example.com/framework-details';

      beforeEach(async () => {
        wrapper = createComponent({
          framework: complianceFramework,
          popoverMode: 'details',
          viewDetailsUrl,
        });
        await findCtaButton().vm.$emit('click', new MouseEvent('click'));
      });

      it('navigates to viewDetailsUrl', () => {
        expect(visitUrl).toHaveBeenCalledWith(viewDetailsUrl);
        expect(routerPushMock).not.toHaveBeenCalled();
      });
    });
  });

  describe('label rendering', () => {
    it('renders the framework label', () => {
      wrapper = createComponent({ framework: complianceFramework });

      expect(findLabel().props()).toMatchObject({
        backgroundColor: '#009966',
        title: complianceFramework.name,
      });
      expect(findTooltip().text()).toContain(complianceFramework.description);
    });

    describe('when the framework is default', () => {
      beforeEach(() => {
        wrapper = createComponent({ framework: { ...complianceFramework, default: true } });
      });

      it('renders the default addition', () => {
        expect(findLabel().props('title')).toEqual(`${complianceFramework.name} (default)`);
      });
    });

    describe('when the framework name is long', () => {
      beforeEach(() => {
        wrapper = createComponent({
          framework: {
            ...complianceFramework,
            name: 'A really long standard regulation name that will not fit in one line',
            default: false,
          },
        });
      });

      it('renders the truncated text', () => {
        expect(findLabel().props('title')).toEqual('A really long standard regulat...');
      });
    });

    describe('when the framework is default but component is configured to hide the badge', () => {
      beforeEach(() => {
        wrapper = createComponent({
          framework: { ...complianceFramework, default: true },
          showDefault: false,
        });
      });

      it('does not render the default addition', () => {
        expect(findLabel().props('title')).toEqual(complianceFramework.name);
      });
    });

    describe('when the framework is not default', () => {
      beforeEach(() => {
        wrapper = createComponent({ framework: complianceFramework });
      });

      it('does not render the default addition', () => {
        expect(findLabel().props('title')).toEqual(complianceFramework.name);
      });
    });

    describe('when closeable is true', () => {
      beforeEach(() => {
        wrapper = createComponent({ framework: complianceFramework, closeable: true });
      });

      it('renders closeable label', () => {
        expect(findLabel().props('showCloseButton')).toBe(true);
      });
    });

    describe('when label close button is clicked', () => {
      beforeEach(async () => {
        wrapper = createComponent({ framework: complianceFramework, closeable: true });
        await findLabel().vm.$emit('close');
      });

      it('emits close event', () => {
        expect(wrapper.emitted('close')).toHaveLength(1);
      });
    });
  });
});
