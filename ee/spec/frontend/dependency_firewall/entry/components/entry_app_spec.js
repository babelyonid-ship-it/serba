import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import DetailLayout from '~/vue_shared/components/detail_layout.vue';
import EntryApp from 'ee/dependency_firewall/entry/components/entry_app.vue';
import CommonQuestions from 'ee/dependency_firewall/entry/components/common_questions.vue';

describe('DependencyFirewallEntryApp', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(EntryApp);
  };

  beforeEach(() => {
    createComponent();
  });

  it('shows the page title', () => {
    expect(wrapper.findComponent(DetailLayout).props('heading')).toBe('Dependency firewall');
  });

  it('shows the offer', () => {
    expect(
      wrapper
        .findByRole('heading', { level: 2, name: 'Keep risky packages out of your builds' })
        .exists(),
    ).toBe(true);
    expect(wrapper.findByTestId('entry-offer-body').text()).toBe(
      "The Dependency Firewall checks each package a build installs against your group's policies: malware, vulnerabilities, licenses, deny and allow lists, and more.",
    );
  });

  it('shows the illustration as a decorative image', () => {
    const illustration = wrapper.findByTestId('entry-offer-illustration');

    expect(illustration.element.src).toBe('file-mock-empty-secure-md.svg');
    expect(illustration.attributes('alt')).toBe('');
  });

  it('shows the Common questions panel', () => {
    expect(wrapper.findComponent(CommonQuestions).exists()).toBe(true);
  });
});
