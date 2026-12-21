import { GlModal, GlSprintf } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { createMockClient } from 'helpers/mock_apollo_helper';
import { markLocalStorageForQueuedAlert } from '~/invite_members/utils/trigger_successful_invite_alert';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import axios from '~/lib/utils/axios_utils';
import { HTTP_STATUS_CREATED } from '~/lib/utils/http_status';
import InviteMembersModal from '~/invite_members/components/invite_members_modal.vue';
import EEInviteModalBase from 'ee/invite_members/components/invite_modal_base.vue';
import CEInviteModalBase from '~/invite_members/components/invite_modal_base.vue';
import MembersTokenSelect from '~/invite_members/components/members_token_select.vue';
import ContentTransition from '~/invite_members/components/content_transition.vue';
import SeatAssignmentHint from 'ee/invite_members/components/seat_assignment_hint.vue';

import { propsData, newProjectPath, user3 } from 'jest/invite_members/mock_data/member_modal';

import { GROUPS_INVITATIONS_PATH, invitationsApiResponse } from '../mock_data';

jest.mock('~/invite_members/utils/trigger_successful_invite_alert');

Vue.use(VueApollo);

describe('EEInviteMembersModal', () => {
  let wrapper;
  let mock;

  const createComponent = (props = {}, provide = {}) => {
    const mockClient = createMockClient();
    const apolloProvider = new VueApollo({
      defaultClient: mockClient,
      clients: {
        customersDotClient: mockClient,
        gitlabClient: mockClient,
      },
    });

    wrapper = shallowMountExtended(InviteMembersModal, {
      apolloProvider,
      provide: {
        newProjectPath,
        name: propsData.name,
        overageMembersModalAvailable: true,
        rootGroupPath: 'root-group',
        ...provide,
      },
      propsData: {
        usersLimitDataset: {},
        activeTrialDataset: {},
        fullPath: 'mygroup',
        ...propsData,
        ...props,
      },
      stubs: {
        InviteModalBase: EEInviteModalBase,
        CeInviteModalBase: CEInviteModalBase,
        ContentTransition,
        GlModal,
        GlSprintf,
      },
    });
  };

  const findBase = () => wrapper.findComponent(EEInviteModalBase);
  const findMembersSelect = () => wrapper.findComponent(MembersTokenSelect);
  const findSeatAssignmentHint = () => wrapper.findComponent(SeatAssignmentHint);
  const findActionButton = () => wrapper.findComponentByTestId('invite-modal-submit');
  const findMemberErrorAlert = () => wrapper.findByTestId('alert-member-error');

  const emitClickFromModal = (findButton) => () =>
    findButton().vm.$emit('click', { preventDefault: jest.fn() });

  const clickInviteButton = emitClickFromModal(findActionButton);

  const triggerMembersTokenSelect = async (val) => {
    findMembersSelect().vm.$emit('input', val);

    await nextTick();
  };

  const mockInvitationsApi = (code, data) => {
    mock.onPost(GROUPS_INVITATIONS_PATH).replyOnce(code, data);
  };

  beforeEach(() => {
    gon.api_version = 'v4';
    mock = new MockAdapter(axios);
  });

  afterEach(() => {
    mock.restore();
  });

  describe('when member invitation is pending approval', () => {
    describe('when there is on error', () => {
      beforeEach(() => {
        createComponent();
        triggerMembersTokenSelect([user3]);
        mockInvitationsApi(HTTP_STATUS_CREATED, invitationsApiResponse.MEMBER_PENDING_APPROVAL);
        clickInviteButton();
        return waitForPromises();
      });

      it('marks local storage for queued requests alert', () => {
        expect(markLocalStorageForQueuedAlert).toHaveBeenCalled();
      });
    });

    describe('when there is an error and a pending member in the invitation', () => {
      beforeEach(() => {
        createComponent();
        triggerMembersTokenSelect([user3]);
        mockInvitationsApi(HTTP_STATUS_CREATED, invitationsApiResponse.ERROR_AND_PENDING_APPROVAL);
        clickInviteButton();
        return waitForPromises();
      });

      it('shows error alert', () => {
        expect(findMemberErrorAlert().exists()).toBe(true);
      });

      describe('when member select is cleared', () => {
        beforeEach(async () => {
          findMembersSelect().vm.$emit('clear');
          await nextTick();
        });

        it('clears error alert', () => {
          expect(findMemberErrorAlert().exists()).toBe(false);
        });
      });

      it('does not mark local storage for queued requests alert', () => {
        expect(markLocalStorageForQueuedAlert).not.toHaveBeenCalled();
      });
    });
  });

  describe('passes correct props to InviteModalBase', () => {
    it('set isProject', async () => {
      createComponent();
      await waitForPromises();

      expect(findBase().props('isProject')).toBe(false);
    });

    describe('hasErrorDuringInvite prop', () => {
      describe('when there are invalid members', () => {
        beforeEach(async () => {
          createComponent();
          wrapper.vm.invalidMembers = { foo: 'error message' };
          await nextTick();
        });

        it('passes hasErrorDuringInvite as true', () => {
          expect(findBase().props('hasErrorDuringInvite')).toBe(true);
        });
      });

      describe('when there are no invalid members', () => {
        beforeEach(async () => {
          createComponent();
          wrapper.vm.invalidMembers = {};
          await nextTick();
        });

        it('passes hasErrorDuringInvite as false', () => {
          expect(findBase().props('hasErrorDuringInvite')).toBe(false);
        });
      });
    });
  });

  describe('describedById passed to MembersTokenSelect', () => {
    describe('when the hint is shown', () => {
      let describedById;

      beforeEach(() => {
        createComponent({}, { seatAssignmentModelEnabled: true });
        describedById = findMembersSelect().props('describedById');
      });

      it('is the seat assignment hint id', () => {
        expect(describedById).toMatch(/_intro_text_suffix$/);
        expect(findSeatAssignmentHint().attributes('id')).toBe(describedById);
      });
    });

    describe('when the hint is not shown', () => {
      beforeEach(() => {
        createComponent();
      });

      it('is empty', () => {
        expect(findMembersSelect().props('describedById')).toBe('');
      });
    });
  });
});
