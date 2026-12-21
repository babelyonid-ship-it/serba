import { GlAlert } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { nextTick } from 'vue';
import { getDraft, updateDraft, clearDraft, getLockVersion } from '~/lib/utils/autosave';
import DescriptionTemplate from '~/issues/show/components/fields/description_template.vue';
import IssuableTitleField from '~/issues/show/components/fields/title.vue';
import DescriptionField from '~/issues/show/components/fields/description.vue';
import IssueTypeField from '~/issues/show/components/fields/type.vue';
import formComponent from '~/issues/show/components/form.vue';
import LockedWarning from '~/issues/show/components/locked_warning.vue';
import eventHub from '~/issues/show/event_hub';

jest.mock('~/lib/utils/autosave');

describe('Inline edit form component', () => {
  let wrapper;
  const defaultProps = {
    canDestroy: true,
    endpoint: 'gitlab-org/gitlab-test/-/issues/1',
    formState: {
      title: 'b',
      description: 'a',
      lockedWarningVisible: false,
    },
    issuableType: 'issue',
    markdownPreviewPath: '/',
    markdownDocsPath: '/',
    projectPath: '/',
    projectId: 1,
    projectNamespace: '/',
  };

  const createComponent = (props) => {
    wrapper = shallowMount(formComponent, {
      propsData: {
        ...defaultProps,
        ...props,
      },
      stubs: {
        DescriptionField,
      },
    });
  };

  const findTitleField = () => wrapper.findComponent(IssuableTitleField);
  const findDescriptionField = () => wrapper.findComponent(DescriptionField);
  const findDescriptionTemplate = () => wrapper.findComponent(DescriptionTemplate);
  const findIssuableTypeField = () => wrapper.findComponent(IssueTypeField);
  const findLockedWarning = () => wrapper.findComponent(LockedWarning);
  const findAlert = () => wrapper.findComponent(GlAlert);

  it('does not render template selector if no templates exist', () => {
    createComponent();

    expect(findDescriptionTemplate().exists()).toBe(false);
  });

  describe('when templates as array exists', () => {
    beforeEach(() => {
      createComponent({
        issuableTemplates: [
          { name: 'test', id: 'test', project_path: 'test', namespace_path: 'test' },
        ],
      });
    });

    it('renders template selector', () => {
      expect(findDescriptionTemplate().exists()).toBe(true);
    });
  });

  describe('when templates as hash exists', () => {
    beforeEach(() => {
      createComponent({
        issuableTemplates: {
          test: [{ name: 'test', id: 'test', project_path: 'test', namespace_path: 'test' }],
        },
      });
    });

    it('renders template selector', () => {
      expect(findDescriptionTemplate().exists()).toBe(true);
    });
  });

  describe.each`
    issuableType | value
    ${'issue'}   | ${true}
    ${'epic'}    | ${false}
  `('when `issue_type` is set to "$issuableType"', ({ issuableType, value }) => {
    beforeEach(() => {
      createComponent({
        issuableType,
      });
    });

    it(`renders the type select: ${value}`, () => {
      expect(findIssuableTypeField().exists()).toBe(value);
    });
  });

  it('hides locked warning by default', () => {
    createComponent();

    expect(findLockedWarning().exists()).toBe(false);
  });

  it('shows locked warning if formState is different', () => {
    createComponent({ formState: { ...defaultProps.formState, lockedWarningVisible: true } });

    expect(findLockedWarning().exists()).toBe(true);
  });

  describe('when currently saving', () => {
    beforeEach(() => {
      createComponent({
        formState: { ...defaultProps.formState, updateLoading: true, lockedWarningVisible: true },
      });
    });

    it('hides locked warning', () => {
      expect(findLockedWarning().exists()).toBe(false);
    });
  });

  describe('autosave', () => {
    beforeEach(() => {
      getDraft.mockImplementation((autosaveKey) => {
        return autosaveKey[autosaveKey.length - 1];
      });
    });

    it('initializes title and description fields with saved drafts', () => {
      createComponent();

      expect(findTitleField().props().value).toBe('title');
      expect(findDescriptionField().props().value).toBe('description');
    });

    describe('when title and description change', () => {
      let updatedTitle;
      let updatedDescription;

      beforeEach(() => {
        updatedTitle = 'updated title';
        updatedDescription = 'updated description';

        createComponent();

        findTitleField().vm.$emit('input', updatedTitle);
        findDescriptionField().vm.$emit('input', updatedDescription);
      });

      it('updates local storage drafts', () => {
        expect(updateDraft).toHaveBeenCalledWith(expect.any(Array), updatedTitle);
        expect(updateDraft).toHaveBeenCalledWith(
          expect.any(Array),
          updatedDescription,
          defaultProps.formState.lock_version,
        );
      });
    });

    describe('when eventHub emits appropriate events', () => {
      beforeEach(() => {
        createComponent();

        eventHub.$emit('close-form');
      });

      it('calls reset on autosave', () => {
        expect(clearDraft).toHaveBeenCalledTimes(2);

        eventHub.$emit('update-issuable');

        expect(clearDraft).toHaveBeenCalledTimes(4);
      });
    });

    describe('outdated description', () => {
      const clientSideMockVersion = 'lock version from local storage';
      const serverSideMockVersion = 'lock version from server';

      const mockGetLockVersion = () => getLockVersion.mockResolvedValue(clientSideMockVersion);

      it('does not show warning if lock version from server is the same as the local lock version', () => {
        createComponent();
        expect(findAlert().exists()).toBe(false);
      });

      it('shows warning if lock version from server differs than the local lock version', async () => {
        mockGetLockVersion();

        createComponent({
          formState: { ...defaultProps.formState, lock_version: serverSideMockVersion },
        });

        await nextTick();
        expect(findAlert().exists()).toBe(true);
      });

      describe('when saved draft is discarded', () => {
        beforeEach(async () => {
          mockGetLockVersion();

          createComponent({
            formState: { ...defaultProps.formState, lock_version: serverSideMockVersion },
          });

          await nextTick();

          findAlert().vm.$emit('secondary-action');
        });

        it('hides the warning alert', () => {
          expect(findAlert().exists()).toBe(false);
        });

        it('clears the description draft', () => {
          expect(clearDraft).toHaveBeenCalledWith(expect.any(Array));
        });
      });
    });
  });
});
