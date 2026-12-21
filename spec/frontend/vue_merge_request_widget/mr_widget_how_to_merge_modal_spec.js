import { GlModal } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import MrWidgetHowToMergeModal from '~/vue_merge_request_widget/components/mr_widget_how_to_merge_modal.vue';

describe('MRWidgetHowToMerge', () => {
  let wrapper;

  function mountComponent({ data = {}, props = {} } = {}) {
    wrapper = shallowMount(MrWidgetHowToMergeModal, {
      data() {
        return data;
      },
      propsData: props,
      stubs: {},
    });
  }

  beforeEach(() => {
    mountComponent();
  });

  const findModal = () => wrapper.findComponent(GlModal);
  const findInstructionsFields = () =>
    wrapper.findAll('[ data-testid="how-to-merge-instructions"]');
  const findTipLink = () => wrapper.find("[data-testid='docs-tip']");

  it('renders a modal', () => {
    expect(findModal().exists()).toBe(true);
  });

  it('renders a selection of markdown fields', () => {
    expect(findInstructionsFields()).toHaveLength(2);
  });

  describe('when a valid link is present', () => {
    beforeEach(() => {
      mountComponent({ props: { reviewingDocsPath: '/gitlab-org/help' } });
    });

    it('renders a tip including a link to docs', () => {
      expect(findTipLink().exists()).toBe(true);
    });
  });

  it('should not render a tip including a link to docs without a valid link', () => {
    expect(findTipLink().exists()).toBe(false);
  });

  it('should render instructions to push', () => {
    mountComponent({ props: { sourceBranch: 'branch-of-user' } });
    expect(findInstructionsFields().at(1).text()).toContain("git push origin 'branch-of-user'");
  });

  it('should render instructions to push to fork', () => {
    mountComponent({
      props: {
        sourceProjectDefaultUrl: 'git@gitlab.com:contributor/Underscore.git',
        sourceProjectPath: 'Underscore',
        sourceBranch: 'branch-of-user',
        isFork: true,
      },
    });
    expect(findInstructionsFields().at(1).text()).toContain(
      'git push "git@gitlab.com:contributor/Underscore.git" \'Underscore-branch-of-user:branch-of-user\'',
    );
  });

  it('renders HTTPS and SSH fetch instructions as alternatives for a fork', () => {
    mountComponent({
      props: {
        sourceProjectHttpUrl: 'https://gitlab.com/contributor/Underscore.git',
        sourceProjectSshUrl: 'git@gitlab.com:contributor/Underscore.git',
        sourceProjectPath: 'Underscore',
        sourceBranch: 'branch-of-user',
        isFork: true,
      },
    });

    const instructionFields = findInstructionsFields();
    const fetchInstructions = instructionFields.wrappers
      .slice(0, -1)
      .map((field) => field.text())
      .join('\n');

    expect(instructionFields).toHaveLength(3);
    expect(wrapper.text()).toContain('or');
    expect(wrapper.text()).toContain('HTTPS');
    expect(wrapper.text()).toContain('SSH');
    expect(fetchInstructions).toContain(
      'git fetch "https://gitlab.com/contributor/Underscore.git" \'branch-of-user\'',
    );
    expect(fetchInstructions).toContain(
      'git fetch "git@gitlab.com:contributor/Underscore.git" \'branch-of-user\'',
    );
    expect(instructionFields.at(0).text()).not.toContain('git@gitlab.com');
    expect(instructionFields.at(1).text()).not.toContain('https://gitlab.com');
  });

  describe('when only an HTTPS URL is provided', () => {
    let fetchInstructions;

    beforeEach(() => {
      mountComponent({
        props: {
          sourceProjectHttpUrl: 'https://gitlab.com/contributor/Underscore.git',
          sourceProjectPath: 'Underscore',
          sourceBranch: 'branch-of-user',
          isFork: true,
        },
      });

      fetchInstructions = findInstructionsFields().at(0).text();
    });

    it('omits SSH fetch instructions', () => {
      expect(findInstructionsFields()).toHaveLength(2);
      expect(wrapper.text()).not.toContain('using one of these protocols');
      expect(fetchInstructions).toContain(
        'git fetch "https://gitlab.com/contributor/Underscore.git" \'branch-of-user\'',
      );
      expect(fetchInstructions).not.toContain('git@gitlab.com');
    });
  });

  it('includes a Kerberos default URL as its own alternative', () => {
    mountComponent({
      props: {
        sourceProjectDefaultUrl: 'https://kerberos.gitlab.example/contributor/Underscore.git',
        sourceProjectHttpUrl: 'https://gitlab.com/contributor/Underscore.git',
        sourceProjectSshUrl: 'git@gitlab.com:contributor/Underscore.git',
        sourceProjectPath: 'Underscore',
        sourceBranch: 'branch-of-user',
        isFork: true,
      },
    });

    expect(wrapper.text()).toContain('Kerberos');
    expect(findInstructionsFields().at(0).text()).toContain(
      'git fetch "https://kerberos.gitlab.example/contributor/Underscore.git" \'branch-of-user\'',
    );
  });

  it('escapes the source branch name shell-secure', () => {
    mountComponent({ props: { sourceBranch: 'branch-of-$USER' } });
    expect(findInstructionsFields().at(0).text()).toContain("'branch-of-$USER'");
  });
});
