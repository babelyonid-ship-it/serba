import { GlButton, GlIcon } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import DuoLocalSetupSection from '~/ai/settings/readiness/components/duo_local_setup_section.vue';

describe('DuoLocalSetupSection', () => {
  let wrapper;

  const createComponent = (options = {}) => {
    wrapper = mountExtended(DuoLocalSetupSection, options);
  };

  const findCards = () => wrapper.findAllByTestId('local-setup-card');

  beforeEach(() => {
    createComponent();
  });

  it('renders the heading and subtitle', () => {
    expect(wrapper.text()).toContain('Local setup');
    expect(wrapper.text()).toContain('Tools you can install to use GitLab Duo.');
  });

  it('renders one card per tool', () => {
    expect(findCards()).toHaveLength(3);
  });

  it('renders the title as an inline label by default', () => {
    expect(wrapper.findByTestId('local-setup-heading').exists()).toBe(false);
  });

  it('renders the title as a section heading with the given level and class', () => {
    createComponent({ propsData: { headingTag: 'h2', headingClass: 'gl-heading-1' } });

    const heading = wrapper.findByTestId('local-setup-heading');
    const subtitle = heading.element.nextElementSibling;

    expect(heading.element.tagName).toBe('H2');
    expect(heading.classes()).toContain('gl-heading-1');
    expect(subtitle.tagName).toBe('P');
    expect(subtitle.textContent.trim()).toBe('Tools you can install to use GitLab Duo.');
  });

  it.each`
    index | icon           | title                  | description                                                                                      | linkText                    | href
    ${0}  | ${'monitor'}   | ${'IDE extensions'}    | ${'VS Code · JetBrains · Visual Studio'}                                                         | ${'Get the extension'}      | ${'/help/editor_extensions/_index.md'}
    ${1}  | ${'terminal'}  | ${'GitLab CLI (glab)'} | ${'Manage merge requests, issues, and pipelines, and run GitLab Orbit Local from the terminal.'} | ${'Install glab'}           | ${'https://docs.gitlab.com/cli/'}
    ${2}  | ${'tanuki-ai'} | ${'GitLab Duo CLI'}    | ${'Run flows and agentic chat from the terminal.'}                                               | ${'Install GitLab Duo CLI'} | ${'/help/user/gitlab_duo_cli/set_up.md'}
  `('renders the $title card', ({ index, icon, title, description, linkText, href }) => {
    const card = findCards().at(index);
    const button = card.findComponent(GlButton);

    expect(card.findComponent(GlIcon).props('name')).toBe(icon);
    expect(card.text()).toContain(title);
    expect(card.text()).toContain(description);
    expect(button.text()).toBe(linkText);
    expect(button.props('icon')).toBe('external-link');
    expect(button.attributes()).toMatchObject({ href, target: '_blank' });
  });
});
