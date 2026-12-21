import { GlFormGroup, GlLink, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DuoTemplateProjectSelector from 'ee/ai/settings/components/duo_template_project_selector.vue';
import { helpPagePath } from '~/helpers/help_page_helper';
import ProjectSelect from '~/vue_shared/components/entity_select/project_select.vue';

describe('DuoTemplateProjectSelector', () => {
  let wrapper;

  const GROUP_ID = '42';

  const createWrapper = ({
    selectedProject = null,
    isGroupSettings = true,
    templateProjectGroupId = GROUP_ID,
    props = {},
  } = {}) => {
    wrapper = shallowMountExtended(DuoTemplateProjectSelector, {
      propsData: { selectedProject, ...props },
      provide: { templateProjectGroupId, isGroupSettings },
      stubs: { GlSprintf, GlLink },
    });
  };

  const findProjectSelect = () => wrapper.findComponent(ProjectSelect);
  const findFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findSectionTitle = () => wrapper.findByTestId('template-project-section-title');
  const findSectionDescription = () => wrapper.find('p');
  const findDocsLink = () => wrapper.findComponent(GlLink);

  describe('rendering', () => {
    it('renders a ProjectSelect component', () => {
      createWrapper();
      expect(findProjectSelect().exists()).toBe(true);
    });

    it('renders a GlFormGroup', () => {
      createWrapper();
      expect(findFormGroup().exists()).toBe(true);
    });

    it('renders the section title', () => {
      createWrapper();
      expect(findSectionTitle().text()).toBe('Customize code review');
      expect(findSectionTitle().element.tagName).toBe('H2');
    });

    describe('when sectioned with a heading tag', () => {
      beforeEach(() => {
        createWrapper({ props: { sectioned: true, sectionedHeadingTag: 'h4' } });
      });

      it('renders the title at the sectioned heading level', () => {
        expect(findSectionTitle().element.tagName).toBe('H4');
        expect(findSectionTitle().classes()).toContain('gl-heading-4');
      });
    });

    it('shows the Source project label', () => {
      createWrapper();
      expect(findProjectSelect().props()).toMatchObject({
        label: 'Source project',
        labelSrOnly: false,
      });
    });

    describe('when sectioned', () => {
      beforeEach(() => {
        createWrapper({ props: { sectioned: true } });
      });

      it('keeps the Source project label for screen readers only', () => {
        expect(findProjectSelect().props()).toMatchObject({
          label: 'Source project',
          labelSrOnly: true,
        });
      });
    });

    it('renders the group section description mentioning group scope', () => {
      createWrapper({ isGroupSettings: true });
      expect(findSectionDescription().text()).toContain('code reviews across the group');
    });

    it('renders the instance section description mentioning instance scope', () => {
      createWrapper({ isGroupSettings: false });
      expect(findSectionDescription().text()).toContain('code reviews across the instance');
    });

    it('describes both exclusion rules and custom instructions in the description', () => {
      createWrapper();
      expect(findSectionDescription().text()).toContain(
        'reads exclusion rules and custom instructions from the source project',
      );
    });

    it('passes the empty text to ProjectSelect', () => {
      createWrapper();
      expect(findProjectSelect().props('emptyText')).toBe('Select a project');
    });

    it('renders a docs link in the description', () => {
      createWrapper();
      expect(findDocsLink().exists()).toBe(true);
      expect(findDocsLink().text()).toBe('custom review instructions');
      expect(findDocsLink().attributes('href')).toBe(
        helpPagePath('user/duo_agent_platform/customize/review_instructions'),
      );
    });

    it('passes templateProjectGroupId as groupId to ProjectSelect', () => {
      createWrapper();
      expect(findProjectSelect().props('groupId')).toBe(GROUP_ID);
    });

    it('passes includeSubgroups as true to ProjectSelect', () => {
      createWrapper();
      expect(findProjectSelect().props('includeSubgroups')).toBe(true);
    });

    describe('when templateProjectGroupId is not provided', () => {
      beforeEach(() => {
        createWrapper({ templateProjectGroupId: null });
      });

      it('passes null groupId to ProjectSelect', () => {
        expect(findProjectSelect().props('groupId')).toBeNull();
      });
    });

    describe('when no project is selected', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('passes null initialSelection', () => {
        expect(findProjectSelect().props('initialSelection')).toBeNull();
      });
    });

    describe('when a project is selected', () => {
      let selectedProject;

      beforeEach(() => {
        selectedProject = {
          id: 10,
          name: 'My Project',
          nameWithNamespace: 'Group / My Project',
        };
        createWrapper({ selectedProject });
      });

      it('passes initialSelection based on selectedProject', () => {
        expect(findProjectSelect().props('initialSelection')).toEqual({
          value: '10',
          text: 'Group / My Project',
        });
      });
    });

    describe('when nameWithNamespace is absent', () => {
      beforeEach(() => {
        createWrapper({ selectedProject: { id: 5, name: 'Only Name' } });
      });

      it('falls back to name', () => {
        expect(findProjectSelect().props('initialSelection')).toEqual({
          value: '5',
          text: 'Only Name',
        });
      });
    });
  });

  describe('project-changed event', () => {
    describe('when item has no value (reset)', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('emits project-changed with null', async () => {
        await findProjectSelect().vm.$emit('input', {});

        expect(wrapper.emitted('project-changed')).toEqual([[null]]);
      });
    });

    describe('when input fires with undefined', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('emits project-changed with null', async () => {
        await findProjectSelect().vm.$emit('input', undefined);

        expect(wrapper.emitted('project-changed')).toEqual([[null]]);
      });
    });

    it('ignores incomplete items that have value/text but no API fields (initialSelectedItem side-effect)', async () => {
      createWrapper();
      await findProjectSelect().vm.$emit('input', { value: '99', text: 'Some Project' });

      expect(wrapper.emitted('project-changed')).toBeUndefined();
    });

    describe('when a full API item is selected', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('emits project-changed with mapped project', async () => {
        await findProjectSelect().vm.$emit('input', {
          value: '7',
          text: 'Namespace / Project',
          name: 'Project',
          name_with_namespace: 'Namespace / Project',
          full_path: 'namespace/project',
          avatar_url: 'https://example.com/avatar.png',
        });

        expect(wrapper.emitted('project-changed')).toEqual([
          [
            {
              id: 7,
              name: 'Project',
              nameWithNamespace: 'Namespace / Project',
              fullPath: 'namespace/project',
              avatarUrl: 'https://example.com/avatar.png',
            },
          ],
        ]);
      });
    });

    describe('with incomplete items', () => {
      it('does not ignore items that have name but no name_with_namespace', async () => {
        createWrapper();
        await findProjectSelect().vm.$emit('input', {
          value: '99',
          name: 'Project',
          full_path: 'namespace/project',
        });

        expect(wrapper.emitted('project-changed')).toBeDefined();
      });

      it('does not ignore items that have name_with_namespace but no name', async () => {
        createWrapper();
        await findProjectSelect().vm.$emit('input', {
          value: '99',
          name_with_namespace: 'Namespace / Project',
          full_path: 'namespace/project',
        });

        expect(wrapper.emitted('project-changed')).toBeDefined();
      });
    });
  });
});
