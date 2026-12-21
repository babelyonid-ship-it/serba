import { GlAttributeList } from '@gitlab/ui';
import { MountingPortal } from 'portal-vue';
import CrudComponent from '~/vue_shared/components/crud_component.vue';
import DynamicPanel from '~/vue_shared/components/dynamic_panel.vue';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import BaseLayout from '~/vue_shared/components/base_layout.vue';
import PageHeading from '~/vue_shared/components/page_heading.vue';
import { stubComponent } from 'helpers/stub_component';
import { shallowMountExtended, mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import PersonalAccessTokenDrawer from '~/personal_access_tokens/components/personal_access_token_drawer.vue';
import PersonalAccessTokenGranularScopes from '~/personal_access_tokens/components/personal_access_token_granular_scopes.vue';
import PersonalAccessTokenLegacyScopes from '~/personal_access_tokens/components/personal_access_token_legacy_scopes.vue';
import PersonalAccessTokenStatusBadge from '~/personal_access_tokens/components/personal_access_token_status_badge.vue';
import { mockTokens, mockLegacyScopes } from '../mock_data';

describe('PersonalAccessTokenDrawer', () => {
  let wrapper;

  const mockToken = mockTokens[0];

  const createComponent = ({
    token = mockToken,
    mountFn = shallowMountExtended,
    provide = {},
  } = {}) => {
    wrapper = mountFn(PersonalAccessTokenDrawer, {
      propsData: {
        token,
      },
      provide: {
        granularTokensEnforced: false,
        ...provide,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: {
        DynamicPanel,
        DetailLayout,
        BaseLayout,
        PageHeading,
        MountingPortal: stubComponent(MountingPortal, { name: 'MountingPortal' }),
      },
    });
  };

  const findMountingPortal = () => wrapper.findComponent(MountingPortal);
  const findDynamicPanel = () => wrapper.findComponent(DynamicPanel);
  const findAttributeList = () => wrapper.findComponent(GlAttributeList);
  const findRotateButton = () => wrapper.findComponentByTestId('rotate-token');
  const findRevokeButton = () => wrapper.findComponentByTestId('revoke-token');
  const findDuplicateButton = () => wrapper.findComponentByTestId('duplicate-token');
  const findStatusBadge = () => wrapper.findComponent(PersonalAccessTokenStatusBadge);
  const findSudoBadge = () => wrapper.findComponentByTestId('token-sudo-badge');
  const findPageTitle = () => wrapper.findByTestId('page-heading');

  const findTokenExpiry = () => wrapper.findByTestId('token-expiry');
  const findTokenLastUsed = () => wrapper.findByTestId('token-last-used');
  const findTokenCreatedOn = () => wrapper.findByTestId('token-created-on');

  const findCrudComponent = () => wrapper.findComponent(CrudComponent);
  const findGranularScopes = () => wrapper.findComponent(PersonalAccessTokenGranularScopes);
  const findLegacyScopes = () => wrapper.findComponent(PersonalAccessTokenLegacyScopes);

  beforeEach(() => {
    createComponent();
  });

  it('renders into the mounting portal', () => {
    expect(findMountingPortal().attributes()).toMatchObject({
      'mount-to': '#contextual-panel-portal',
    });
  });

  describe('when token is null', () => {
    beforeEach(() => {
      createComponent({ token: null });
    });

    it('is closed', () => {
      expect(findMountingPortal().exists()).toBe(false);
    });
  });

  describe('when token is provided', () => {
    it('is open', () => {
      expect(findMountingPortal().exists()).toBe(true);
    });
  });

  describe('when dynamic panel emits a close event', () => {
    beforeEach(() => {
      findDynamicPanel().vm.$emit('close');
    });

    it('emits a close event', () => {
      expect(wrapper.emitted('close')).toHaveLength(1);
    });
  });

  describe('title and basic info', () => {
    it('renders title with token name', () => {
      expect(wrapper.text()).toContain('Personal access token detail');
      expect(findPageTitle().text()).toContain('Token 1');
      expect(findPageTitle().element.tagName).toBe('H2');
    });

    it('renders attribute list with token details', () => {
      expect(findAttributeList().props('items')).toEqual([
        {
          icon: 'token',
          label: 'Type',
          text: 'Fine-grained token',
        },
        {
          icon: 'text-description',
          label: 'Description',
          text: 'Test token 1',
        },
        { icon: 'expire', type: 'expiresAt', label: 'Expires', text: '' },
        { icon: 'history', type: 'lastUsedAt', label: 'Last used', text: '' },
        { icon: 'earth', type: 'ipUsage', label: 'IP Usage', text: '' },
      ]);
    });

    describe('when the token has no sudo capability', () => {
      it('does not render the sudo badge', () => {
        expect(findSudoBadge().exists()).toBe(false);
      });
    });

    describe('when the token has the sudo capability', () => {
      beforeEach(() => {
        createComponent({ mountFn: mountExtended, token: { ...mockToken, sudo: true } });
      });

      it('renders a neutral sudo badge', () => {
        expect(findSudoBadge().exists()).toBe(true);
        expect(findSudoBadge().props('variant')).toBe('neutral');
        expect(findSudoBadge().text()).toBe('Sudo');
      });
    });

    describe('when description is missing', () => {
      beforeEach(() => {
        createComponent({ token: { ...mockToken, description: null } });
      });

      it('renders placeholder', () => {
        expect(findAttributeList().props('items')).toEqual(
          expect.arrayContaining([
            expect.objectContaining({
              icon: 'text-description',
              label: 'Description',
              text: 'No description provided.',
            }),
          ]),
        );
      });
    });

    it('renders the legacy token type', () => {
      createComponent({ token: { ...mockTokens[1] } });

      expect(findAttributeList().props('items')).toEqual(
        expect.arrayContaining([
          expect.objectContaining({
            icon: 'token',
            label: 'Type',
            text: 'Legacy token',
          }),
        ]),
      );
    });
  });

  describe('dates', () => {
    beforeEach(() => {
      createComponent({ mountFn: mountExtended });
    });

    it('renders expiry date with tooltip', () => {
      expect(findTokenExpiry().text()).toBe('Dec 31, 2025');

      expect(getBinding(findTokenExpiry().element, 'gl-tooltip').value).toBe(
        'December 31, 2025 at 12:00:00 AM GMT',
      );
    });

    it('renders last used date with tooltip', () => {
      expect(findTokenLastUsed().text()).toBe('Nov 1, 2025');

      expect(getBinding(findTokenLastUsed().element, 'gl-tooltip').value).toBe(
        'November 1, 2025 at 10:00:00 AM GMT',
      );
    });

    it('renders created on date with tooltip', () => {
      expect(findTokenCreatedOn().text()).toBe('Created on Oct 1, 2025');

      expect(getBinding(findTokenCreatedOn().element, 'gl-tooltip').value).toBe(
        'October 1, 2025 at 10:00:00 AM GMT',
      );
    });
  });

  describe('IP usage', () => {
    it('renders the section if last used IPs exist', () => {
      createComponent({ mountFn: mountExtended });

      expect(wrapper.text()).toContain('IP Usage');
      expect(wrapper.text()).toContain('192.168.1.1');
      expect(wrapper.text()).toContain('192.168.0.0');
    });

    it('renders placeholder if IP usage is empty', () => {
      createComponent({ mountFn: mountExtended, token: { ...mockTokens[1] } });

      expect(wrapper.text()).toContain('No IP activity recorded yet.');
    });
  });

  describe('header actions', () => {
    describe('when the token is granular', () => {
      describe('when the token is active', () => {
        it('shows rotate, revoke and duplicate actions', () => {
          expect(findRotateButton().exists()).toBe(true);

          expect(findRevokeButton().exists()).toBe(true);
          expect(findRevokeButton().props('variant')).toBe('danger');

          expect(findDuplicateButton().exists()).toBe(true);
        });
      });

      describe('when the token is inactive', () => {
        beforeEach(() => {
          createComponent({
            token: { ...mockToken, granular: true, active: false },
            mountFn: mountExtended,
          });
        });

        it('does not show rotate or revoke, but shows duplicate action', () => {
          expect(findRotateButton().exists()).toBe(false);
          expect(findRevokeButton().exists()).toBe(false);
          expect(findDuplicateButton().exists()).toBe(true);
        });
      });
    });

    describe('when the token is not granular', () => {
      describe('when the token is active', () => {
        beforeEach(() => {
          createComponent({
            token: { ...mockToken, granular: false, active: true, scopes: mockLegacyScopes },
            mountFn: mountExtended,
          });
        });

        it('shows rotate and revoke actions only', () => {
          expect(findRotateButton().exists()).toBe(true);

          expect(findRevokeButton().exists()).toBe(true);
          expect(findRevokeButton().props('variant')).toBe('danger');

          expect(findDuplicateButton().exists()).toBe(false);
        });
      });

      describe('when the token is inactive', () => {
        beforeEach(() => {
          createComponent({
            token: { ...mockToken, granular: false, active: false, scopes: mockLegacyScopes },
            mountFn: mountExtended,
          });
        });

        it('does not show any actions', () => {
          expect(findRotateButton().exists()).toBe(false);
          expect(findRevokeButton().exists()).toBe(false);
          expect(findDuplicateButton().exists()).toBe(false);
        });
      });
    });

    describe('when granular tokens are enforced', () => {
      describe('when the token is granular and active', () => {
        beforeEach(() => {
          createComponent({
            token: { ...mockToken, granular: true, active: true },
            mountFn: mountExtended,
            provide: { granularTokensEnforced: true },
          });
        });

        it('shows rotate button', () => {
          expect(findRotateButton().exists()).toBe(true);
          expect(findRevokeButton().exists()).toBe(true);
        });
      });

      describe('when the token is not granular and active', () => {
        beforeEach(() => {
          createComponent({
            token: { ...mockToken, granular: false, active: true, scopes: mockLegacyScopes },
            mountFn: mountExtended,
            provide: { granularTokensEnforced: true },
          });
        });

        it('does not show rotate button', () => {
          expect(findRotateButton().exists()).toBe(false);
          expect(findRevokeButton().exists()).toBe(true);
        });
      });
    });

    describe('when rotate is clicked', () => {
      beforeEach(() => {
        createComponent({ mountFn: mountExtended });
        findRotateButton().vm.$emit('click');
      });

      it('emits `rotate` event', () => {
        expect(wrapper.emitted('rotate')).toHaveLength(1);
        expect(wrapper.emitted('rotate')[0]).toEqual([mockToken]);
      });
    });

    describe('when revoke is clicked', () => {
      beforeEach(() => {
        findRevokeButton().vm.$emit('click');
      });

      it('emits `revoke` event', () => {
        expect(wrapper.emitted('revoke')).toHaveLength(1);
        expect(wrapper.emitted('revoke')[0]).toEqual([mockToken]);
      });
    });

    describe('when duplicate is clicked', () => {
      beforeEach(() => {
        createComponent({ mountFn: mountExtended });
        findDuplicateButton().vm.$emit('click');
      });

      it('emits `duplicate` event', () => {
        expect(wrapper.emitted('duplicate')).toHaveLength(1);
        expect(wrapper.emitted('duplicate')[0]).toEqual([mockToken]);
      });
    });
  });

  describe('status', () => {
    it('renders status badge', () => {
      expect(findStatusBadge().exists()).toBe(true);
      expect(findStatusBadge().props('token')).toEqual(mockToken);
    });
  });

  describe('scopes', () => {
    it('renders crud component', () => {
      createComponent({ mountFn: mountExtended });

      expect(findCrudComponent().exists()).toBe(true);
      expect(findCrudComponent().text()).toContain('Scopes');
    });

    describe('when token is granular', () => {
      beforeEach(() => {
        createComponent({ token: { ...mockToken, granular: true } });
      });

      it('renders granular scopes component', () => {
        expect(findGranularScopes().exists()).toBe(true);
        expect(findGranularScopes().props('scopes')).toEqual(mockToken.scopes);

        expect(findLegacyScopes().exists()).toBe(false);
      });
    });

    describe('when token is not granular', () => {
      beforeEach(() => {
        createComponent({ token: { ...mockToken, granular: false } });
      });

      it('renders legacy scopes component', () => {
        expect(findLegacyScopes().exists()).toBe(true);
        expect(findLegacyScopes().props('scopes')).toEqual(mockToken.scopes);

        expect(findGranularScopes().exists()).toBe(false);
      });
    });
  });
});
