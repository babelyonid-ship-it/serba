import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlAlert, GlModal } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import { stubComponent } from 'helpers/stub_component';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import ClaudeMemberDisableModal from 'ee/ai/integrations/components/member_access/claude_member_disable_modal.vue';

jest.mock('~/sentry/sentry_browser_wrapper');

Vue.use(VueApollo);

const GROUP_PATH = 'my-group';

const member = (id, name) => ({
  access: 'ENABLED',
  connection: 'CONNECTED',
  user: { id: `gid://gitlab/User/${id}`, name, username: `member${id}` },
});

const ADA = member(2, 'Ada Byron');
const BOB = member(3, 'Bob Stone');

describe('ClaudeMemberDisableModal', () => {
  let wrapper;
  let disableResolver;
  let settleDisable;

  const createComponent = ({ visible = true, members = [ADA], attachTo } = {}) => {
    disableResolver = jest.fn(
      () =>
        new Promise((resolve, reject) => {
          settleDisable = { resolve, reject };
        }),
    );
    const { apolloProvider } = createControlledMockApollo([], {
      Mutation: { claudeMembersDisable: disableResolver },
    });

    wrapper = shallowMountExtended(ClaudeMemberDisableModal, {
      apolloProvider,
      propsData: { groupFullPath: GROUP_PATH, visible, members },
      attachTo,
      stubs: {
        GlAlert,
        GlModal: stubComponent(GlModal, { template: '<div><slot></slot></div>' }),
      },
    });
  };

  const disabledPayload = (attributes) => ({
    __typename: 'ClaudeMembersDisablePayload',
    users: [{ __typename: 'UserCore', id: ADA.user.id }],
    errors: [],
    ...attributes,
  });

  const findModal = () => wrapper.findComponent(GlModal);
  const findError = () => wrapper.findComponent(GlAlert);
  const isLoading = () => findModal().props('actionPrimary').attributes.loading;
  const isCancelDisabled = () => findModal().props('actionCancel').attributes.disabled;
  const hide = (trigger) => {
    const event = { trigger, preventDefault: jest.fn() };

    findModal().vm.$emit('hide', event);

    return event;
  };
  const confirm = () => findModal().vm.$emit('primary', { preventDefault: jest.fn() });

  describe('before it is made visible', () => {
    beforeEach(() => {
      createComponent({ visible: false });
    });

    it('stays closed', () => {
      expect(findModal().props('visible')).toBe(false);
    });
  });

  describe('for one member', () => {
    beforeEach(() => {
      createComponent();
    });

    it('asks about that member by name, with the dangerous action named', () => {
      expect(findModal().props()).toMatchObject({
        visible: true,
        size: 'sm',
        title: 'Disable Claude access for Ada Byron?',
        actionPrimary: {
          text: 'Disable access',
          attributes: { variant: 'danger', loading: false, disabled: false },
        },
        actionCancel: { text: 'Cancel', attributes: { disabled: false } },
      });
    });

    it('says what disabling does for that member, with no error', () => {
      expect(findModal().text()).toBe(
        'Ada Byron can no longer use Claude in this group. They stay connected and can still use Claude in other groups. You can enable access again at any time.',
      );
      expect(findError().exists()).toBe(false);
    });

    it.each(['cancel', 'esc', 'backdrop', 'headerclose'])('can be closed with %s', (trigger) => {
      expect(hide(trigger).preventDefault).not.toHaveBeenCalled();
    });

    it('tells its host about a change of visibility and about being hidden', () => {
      findModal().vm.$emit('change', false);
      findModal().vm.$emit('hidden');

      expect(wrapper.emitted('change')).toEqual([[false]]);
      expect(wrapper.emitted('hidden')).toHaveLength(1);
    });

    it('disables nobody before it is confirmed', () => {
      expect(disableResolver).not.toHaveBeenCalled();
    });

    it('stays open on confirmation, for its host to close', () => {
      const event = { preventDefault: jest.fn() };

      findModal().vm.$emit('primary', event);

      expect(event.preventDefault).toHaveBeenCalledTimes(1);
    });

    describe('once confirmed', () => {
      beforeEach(async () => {
        confirm();
        await Vue.nextTick();
      });

      it('disables that member in the group and shows that it is working', () => {
        expect(disableResolver).toHaveBeenCalledTimes(1);
        expect(disableResolver).toHaveBeenCalledWith(
          {},
          { groupPath: GROUP_PATH, userIds: [ADA.user.id] },
          expect.anything(),
          expect.anything(),
        );
        expect(isLoading()).toBe(true);
      });

      it.each(['cancel', 'esc', 'backdrop', 'headerclose'])(
        'cannot be closed with %s, and says so on Cancel',
        (trigger) => {
          expect(hide(trigger).preventDefault).toHaveBeenCalledTimes(1);
          expect(isCancelDisabled()).toBe(true);
        },
      );

      it('can still be closed by its host', () => {
        expect(hide(null).preventDefault).not.toHaveBeenCalled();
      });

      it('ignores a second confirmation', async () => {
        confirm();
        await Vue.nextTick();

        expect(disableResolver).toHaveBeenCalledTimes(1);
      });

      describe('and the access is disabled', () => {
        beforeEach(async () => {
          settleDisable.resolve(disabledPayload());
          await waitForPromises();
        });

        it('tells its host once who changed, and stays loading for the host to close it', () => {
          expect(wrapper.emitted('disabled')).toEqual([
            [[expect.objectContaining({ id: ADA.user.id })]],
          ]);
          expect(findError().exists()).toBe(false);
          expect(isLoading()).toBe(true);
          expect(Sentry.captureException).not.toHaveBeenCalled();
        });

        it('stays closed to the user until its host decides', () => {
          expect(hide('esc').preventDefault).toHaveBeenCalledTimes(1);
        });

        it('is ready for another round once its host has closed it', async () => {
          findModal().vm.$emit('hidden');
          await Vue.nextTick();

          expect(isLoading()).toBe(false);
          expect(isCancelDisabled()).toBe(false);
          expect(wrapper.emitted('hidden')).toHaveLength(1);
        });
      });

      describe('and the member was already disabled', () => {
        beforeEach(async () => {
          settleDisable.resolve(disabledPayload({ users: [] }));
          await waitForPromises();
        });

        it('tells its host that nobody changed, without an error', () => {
          expect(wrapper.emitted('disabled')).toEqual([[[]]]);
          expect(findError().exists()).toBe(false);
        });
      });

      describe.each([
        [
          'the answer carries an error',
          () => settleDisable.resolve(disabledPayload({ users: null, errors: ['own_access'] })),
          0,
        ],
        [
          'the answer carries an error next to users',
          () => settleDisable.resolve(disabledPayload({ errors: ['not_allowed'] })),
          0,
        ],
        [
          'the answer names no users',
          () => settleDisable.resolve(disabledPayload({ users: null })),
          0,
        ],
        ['there is no answer', () => settleDisable.resolve(null), 0],
        ['the request fails', () => settleDisable.reject(new Error('QuotaExceededError')), 1],
      ])('and %s', (_, settle, reports) => {
        beforeEach(async () => {
          settle();
          await waitForPromises();
        });

        it('stays open and says so with our own text, in place', () => {
          expect(findError().text()).toBe('Could not disable access. Try again.');
          expect(findError().props()).toMatchObject({ variant: 'danger', dismissible: false });
          expect(wrapper.text()).not.toContain('own_access');
          expect(wrapper.emitted('disabled')).toBeUndefined();
        });

        it('reports only a failed request', () => {
          expect(Sentry.captureException).toHaveBeenCalledTimes(reports);
        });

        it.each(['cancel', 'esc', 'backdrop', 'headerclose'])(
          'can be closed with %s',
          (trigger) => {
            expect(hide(trigger).preventDefault).not.toHaveBeenCalled();
            expect(isCancelDisabled()).toBe(false);
          },
        );

        it('opens without the error the next time', async () => {
          findModal().vm.$emit('hidden');
          await Vue.nextTick();

          expect(findError().exists()).toBe(false);
        });

        describe('and it is confirmed again', () => {
          beforeEach(async () => {
            confirm();
            await Vue.nextTick();
          });

          it('tries again for the same member, without the error while it is working', () => {
            expect(disableResolver).toHaveBeenCalledTimes(2);
            expect(disableResolver.mock.calls[1][1]).toEqual({
              groupPath: GROUP_PATH,
              userIds: [ADA.user.id],
            });
            expect(isLoading()).toBe(true);
            expect(findError().exists()).toBe(false);
          });

          it('tells its host once the access is disabled', async () => {
            settleDisable.resolve(disabledPayload());
            await waitForPromises();

            expect(wrapper.emitted('disabled')).toHaveLength(1);
            expect(findError().exists()).toBe(false);
          });
        });
      });
    });
  });

  describe('for a member whose name has special characters', () => {
    beforeEach(() => {
      createComponent({ members: [member(7, "Seán O'Brien & <Co>")] });
    });

    it('shows the name as written', () => {
      expect(findModal().props('title')).toBe("Disable Claude access for Seán O'Brien & <Co>?");
      expect(findModal().text()).toContain("Seán O'Brien & <Co> can no longer use Claude");
    });
  });

  describe('when the request fails with the modal in the page', () => {
    beforeEach(async () => {
      createComponent({ attachTo: document.body });
      confirm();
      await Vue.nextTick();
      settleDisable.reject(new Error('boom'));
      await waitForPromises();
    });

    it('moves focus to the error', () => {
      expect(document.activeElement).toBe(findError().element);
    });
  });

  describe('when its host closes it while the request is under way', () => {
    let settleFirst;

    beforeEach(async () => {
      createComponent();
      confirm();
      await Vue.nextTick();
      settleFirst = settleDisable;
      findModal().vm.$emit('hidden');
      await Vue.nextTick();
    });

    it.each([
      ['fails', () => settleFirst.reject(new Error('boom'))],
      [
        'carries an error',
        () => settleFirst.resolve(disabledPayload({ users: null, errors: ['x'] })),
      ],
    ])('opens clean the next time if that request %s', async (_, settle) => {
      settle();
      await waitForPromises();

      expect(findError().exists()).toBe(false);
      expect(isLoading()).toBe(false);
      expect(wrapper.emitted('disabled')).toBeUndefined();
    });

    it('tells its host apart from an open round who changed if that request succeeds', async () => {
      settleFirst.resolve(disabledPayload());
      await waitForPromises();

      expect(wrapper.emitted('disabled-after-close')).toEqual([
        [[{ __typename: 'UserCore', id: ADA.user.id }]],
      ]);
      expect(wrapper.emitted('disabled')).toBeUndefined();
      expect(findError().exists()).toBe(false);
      expect(isLoading()).toBe(false);
    });

    describe('and a new round is under way before that request succeeds', () => {
      beforeEach(async () => {
        confirm();
        await Vue.nextTick();
        settleFirst.resolve(disabledPayload());
        await waitForPromises();
      });

      it('does not report the old answer as the answer of the new round', () => {
        expect(wrapper.emitted('disabled')).toBeUndefined();
        expect(wrapper.emitted('disabled-after-close')).toHaveLength(1);
        expect(isLoading()).toBe(true);
      });

      it('still shows the error if the new round fails', async () => {
        settleDisable.reject(new Error('boom'));
        await waitForPromises();

        expect(findError().exists()).toBe(true);
        expect(isLoading()).toBe(false);
      });
    });

    it('keeps a new round apart from the answer to the old one', async () => {
      confirm();
      await Vue.nextTick();
      settleFirst.reject(new Error('boom'));
      await waitForPromises();

      expect(disableResolver).toHaveBeenCalledTimes(2);
      expect(isLoading()).toBe(true);
      expect(findError().exists()).toBe(false);
    });
  });

  describe('with no member to disable', () => {
    beforeEach(() => {
      createComponent({ members: [] });
    });

    it('offers no confirmation', () => {
      expect(findModal().props('actionPrimary').attributes.disabled).toBe(true);
    });

    it('disables nobody if it is confirmed all the same', async () => {
      confirm();
      await Vue.nextTick();

      expect(disableResolver).not.toHaveBeenCalled();
    });
  });

  describe('for several members', () => {
    beforeEach(() => {
      createComponent({ members: [ADA, BOB] });
    });

    it('asks about them by number', () => {
      expect(findModal().props('title')).toBe('Disable Claude access for 2 members?');
    });

    it('says what disabling does for them', () => {
      expect(findModal().text()).toBe(
        'These members can no longer use Claude in this group. They stay connected and can still use Claude in other groups. You can enable access again at any time.',
      );
    });

    it('disables all of them in one request once confirmed', async () => {
      confirm();
      await Vue.nextTick();

      expect(disableResolver).toHaveBeenCalledTimes(1);
      expect(disableResolver.mock.calls[0][1]).toEqual({
        groupPath: GROUP_PATH,
        userIds: [ADA.user.id, BOB.user.id],
      });
    });
  });
});
