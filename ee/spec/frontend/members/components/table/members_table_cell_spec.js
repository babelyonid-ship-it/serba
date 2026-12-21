import { mount } from '@vue/test-utils';
import Vue from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';
import MembersTableCell from 'ee/members/components/table/members_table_cell.vue';
import {
  member as memberMock,
  directMember,
  bannedMember,
} from 'ee_else_ce_jest/members/mock_data';
import { MEMBERS_TAB_TYPES } from 'ee_else_ce/members/constants';

describe('MemberTableCell', () => {
  const WrappedComponent = {
    props: {
      memberType: {
        type: String,
        required: true,
      },
      isCurrentUser: {
        type: Boolean,
        required: true,
      },
      permissions: {
        type: Object,
        required: true,
      },
    },
    render(createElement) {
      return createElement('div', this.memberType);
    },
  };

  Vue.use(Vuex);
  Vue.component('WrappedComponent', WrappedComponent);

  const createStore = (state = {}) => {
    return new Vuex.Store({
      state,
    });
  };

  let wrapper;

  const createComponent = (propsData, provide = {}) => {
    wrapper = mount(MembersTableCell, {
      propsData,
      store: createStore(),
      provide: {
        sourceId: 1,
        currentUserId: 1,
        namespace: MEMBERS_TAB_TYPES.user,
        canManageMembers: true,
        ...provide,
      },
      scopedSlots: {
        default: `
          <wrapped-component
            :member-type="props.memberType"
            :is-current-user="props.isCurrentUser"
            :permissions="props.permissions"
          />
        `,
      },
    });
  };

  const findWrappedComponent = () => wrapper.findComponent(WrappedComponent);

  // Implementation of props are tested in `spec/frontend/vue_shared/components/members/table/members_table_spec.js`
  it('exposes CE scoped slot props', () => {
    createComponent({ member: memberMock });

    expect(findWrappedComponent().props()).toMatchSnapshot();
  });

  describe('permissions', () => {
    describe('canDisableTwoFactor', () => {
      describe('when `canDisableTwoFactor` is `true`', () => {
        beforeEach(() => {
          createComponent({
            member: { ...directMember, canDisableTwoFactor: true },
          });
        });

        it('returns `true`', () => {
          expect(findWrappedComponent().props('permissions').canDisableTwoFactor).toBe(true);
        });
      });

      describe('when `canDisableTwoFactor` is `false`', () => {
        beforeEach(() => {
          createComponent({
            member: { ...directMember, canDisableTwoFactor: false },
          });
        });

        it('returns `false`', () => {
          expect(findWrappedComponent().props('permissions').canDisableTwoFactor).toBe(false);
        });
      });
    });

    describe('canOverride', () => {
      describe('when `canOverride` is `true`', () => {
        beforeEach(() => {
          createComponent({
            member: { ...directMember, canOverride: true },
          });
        });

        it('returns `true`', () => {
          expect(findWrappedComponent().props('permissions').canOverride).toBe(true);
        });
      });

      describe('when `canOverride` is `false`', () => {
        beforeEach(() => {
          createComponent({
            member: { ...directMember, canOverride: false },
          });
        });

        it('returns `false`', () => {
          expect(findWrappedComponent().props('permissions').canOverride).toBe(false);
        });
      });
    });

    describe('canUnban', () => {
      describe('when member is banned and `canUnban` is `true`', () => {
        beforeEach(() => {
          createComponent({
            member: { ...bannedMember, canUnban: true },
          });
        });

        it('returns `true`', () => {
          expect(findWrappedComponent().props('permissions').canUnban).toBe(true);
        });
      });

      describe('when member is not banned', () => {
        beforeEach(() => {
          createComponent({
            member: { ...directMember, canUnban: true },
          });
        });

        it('returns `false`', () => {
          expect(findWrappedComponent().props('permissions').canUnban).toBe(false);
        });
      });

      describe('when `canUnban` is false', () => {
        beforeEach(() => {
          createComponent({
            member: { ...bannedMember, canUnban: false },
          });
        });

        it('returns `false`', () => {
          expect(findWrappedComponent().props('permissions').canUnban).toBe(false);
        });
      });
    });

    describe('canBan', () => {
      describe.each`
        banned   | canBan   | result
        ${true}  | ${true}  | ${false}
        ${true}  | ${false} | ${false}
        ${false} | ${true}  | ${true}
        ${false} | ${false} | ${false}
      `('when banned=$banned and canBan=$canBan', ({ banned, canBan, result }) => {
        beforeEach(() => {
          createComponent({
            member: { ...memberMock, banned, canBan },
          });
        });

        it('has the expected `canBan` permission', () => {
          expect(findWrappedComponent().props('permissions').canBan).toBe(result);
        });
      });
    });
  });

  describe('memberType', () => {
    describe('when user is not banned', () => {
      beforeEach(() => {
        createComponent({ member: directMember }, { namespace: MEMBERS_TAB_TYPES.banned });
      });

      it('has memberType value from CE', () => {
        expect(findWrappedComponent().props('memberType')).not.toEqual(MEMBERS_TAB_TYPES.banned);
      });
    });

    describe('when namespace is not banned', () => {
      beforeEach(() => {
        createComponent({ member: directMember });
      });

      it('has memberType value from CE', () => {
        expect(findWrappedComponent().props('memberType')).not.toEqual(MEMBERS_TAB_TYPES.banned);
      });
    });

    describe('when namespace is `MEMBERS_TAB_TYPES.banned` and user is banned', () => {
      beforeEach(() => {
        createComponent({ member: bannedMember }, { namespace: MEMBERS_TAB_TYPES.banned });
      });

      it('is `MEMBERS_TAB_TYPES.banned`', () => {
        expect(findWrappedComponent().props('memberType')).toEqual(MEMBERS_TAB_TYPES.banned);
      });
    });
  });
});
