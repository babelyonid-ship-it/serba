import { GlLink } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import CommonQuestions from 'ee/dependency_firewall/entry/components/common_questions.vue';

const DOCS_PAGE = '/help/user/application_security/dependency_firewall/_index';
const HEADING_ID = 'dependency-firewall-common-questions-heading';

describe('CommonQuestions', () => {
  let wrapper;

  const createComponent = () => {
    wrapper = shallowMountExtended(CommonQuestions, { stubs: { GlLink } });
  };

  const findHeading = () => wrapper.findByRole('heading', { level: 3, name: 'Common questions' });

  beforeEach(() => {
    createComponent();
  });

  it('labels the panel with its heading', () => {
    expect(findHeading().attributes('id')).toBe(HEADING_ID);
    expect(wrapper.attributes('aria-labelledby')).toBe(HEADING_ID);
  });

  it('lists four questions', () => {
    expect(wrapper.findAllByRole('link')).toHaveLength(4);
  });

  it.each`
    name                                           | href
    ${'How does Dependency Firewall work?'}        | ${DOCS_PAGE}
    ${'How is Dependency Firewall billed?'}        | ${DOCS_PAGE}
    ${'What happens when GitLab Credits run out?'} | ${DOCS_PAGE}
    ${'Which package managers does it check?'}     | ${`${DOCS_PAGE}#supported-ecosystems`}
  `('links "$name" to the docs in a new tab', ({ name, href }) => {
    expect(wrapper.findByRole('link', { name }).attributes()).toMatchObject({
      href,
      target: '_blank',
    });
  });

  it('shows the GitLab Credits note', () => {
    expect(wrapper.findByTestId('common-questions-note').text()).toBe(
      'Dependency Firewall uses GitLab Credits for each unique artifact it checks in a month. Each package version counts once a month, however often builds install it.',
    );
  });
});
