import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import * as urlUtils from '~/lib/utils/url_utility';
import * as utils from 'ee/security_orchestration/components/policy_editor/scan_result/lib/from_yaml';
import App from 'ee/security_orchestration/components/policy_editor/app.vue';
import { DEFAULT_ASSIGNED_POLICY_PROJECT, GROUP_TYPE } from 'ee/security_orchestration/constants';
import GroupSelect from 'ee/security_orchestration/components/policy_editor/scan_result/action/group_select.vue';
import { APPROVAL_POLICY_TYPE } from 'ee/security_orchestration/components/constants';
import EditorLayout from 'ee/security_orchestration/components/policy_editor/editor_layout.vue';
import { createMockApolloProvider } from '../apollo_util';
import { mockPolicySchemaRequest } from '../utils';
import { DEFAULT_PROVIDE } from '../mocks/mocks';
import { GROUP, mockRoleApproversApprovalManifest } from './mocks';

describe('Split View', () => {
  let wrapper;
  let mockAxios;

  const createWrapper = async ({ provide = {} } = {}) => {
    wrapper = mountExtended(App, {
      apolloProvider: createMockApolloProvider(),
      propsData: {
        assignedPolicyProject: DEFAULT_ASSIGNED_POLICY_PROJECT,
      },
      provide: {
        ...DEFAULT_PROVIDE,
        ...provide,
      },
      stubs: {
        SettingPopover: true,
      },
    });
    await waitForPromises();
  };

  const findAvailableTypeListBox = () => wrapper.findComponentByTestId('available-types');
  const findGroupSelect = () => wrapper.findComponent(GroupSelect);
  const findPolicyEditorLayout = () => wrapper.findComponent(EditorLayout);

  beforeEach(() => {
    mockAxios = mockPolicySchemaRequest();
    jest.spyOn(urlUtils, 'getParameterByName').mockReturnValue(APPROVAL_POLICY_TYPE);
  });

  afterEach(() => {
    mockAxios.restore();
  });

  describe('rendering', () => {
    let createPolicyObjectMock;
    beforeEach(async () => {
      await createWrapper({
        provide: {
          policyEditorEnabled: true,
          namespaceType: 'group',
        },
      });

      createPolicyObjectMock = jest
        .spyOn(utils, 'createPolicyObject')
        .mockImplementation(() => ({ policy: {}, parsingError: {} }));
    });

    describe('when update via rule mode', () => {
      beforeEach(async () => {
        await findAvailableTypeListBox().vm.$emit('select', GROUP_TYPE);
        await findGroupSelect().vm.$emit('select-items', { group_approvers_ids: [GROUP.id] });
      });

      it('updates policy only once', () => {
        expect(createPolicyObjectMock).toHaveBeenCalledTimes(0);
      });
    });

    describe('when yaml is updated', () => {
      beforeEach(async () => {
        await findPolicyEditorLayout().vm.$emit('update-yaml', mockRoleApproversApprovalManifest);
      });

      it('updated policy', () => {
        expect(createPolicyObjectMock).toHaveBeenCalledTimes(2);
      });
    });
  });
});
