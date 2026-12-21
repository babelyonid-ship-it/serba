import { mountExtended } from 'helpers/vue_test_utils_helper';
import jobNameComponent from '~/ci/common/private/job_name_component.vue';
import CiIcon from '~/vue_shared/components/ci_icon/ci_icon.vue';

describe('job name component', () => {
  let wrapper;

  const status = {
    icon: 'status_success',
    group: 'success',
  };

  const createComponent = ({ name = 'foo' } = {}) => {
    wrapper = mountExtended(jobNameComponent, {
      propsData: { name, status },
    });
  };

  const findName = () => wrapper.findByTestId('job-name-text');
  const findBreakOpportunities = () => findName().findAll('wbr');

  describe('with a simple name', () => {
    beforeEach(() => {
      createComponent();
    });

    it('should render the provided name', () => {
      expect(wrapper.text()).toContain('foo');
    });

    it('should render an icon with the provided status', () => {
      expect(wrapper.findComponent(CiIcon).exists()).toBe(true);
      expect(wrapper.find('[data-testid="status_success_borderless-icon"]').exists()).toBe(true);
    });

    it('does not add line break opportunities', () => {
      expect(findBreakOpportunities()).toHaveLength(0);
    });
  });

  describe.each`
    name                 | description
    ${'rspec unit 1/20'} | ${'a parallel job name'}
    ${'deploy:2024-eu'}  | ${'a separator followed by a digit'}
    ${'build/1-api'}     | ${'a separator followed by a digit and a dash'}
  `('with $description ("$name")', ({ name }) => {
    beforeEach(() => {
      createComponent({ name });
    });

    it('does not break before a digit so parallel job names stay together', () => {
      expect(findBreakOpportunities()).toHaveLength(0);
    });
  });

  describe.each`
    name                                  | expectedHtml
    ${'deploy:backend:integration'}       | ${'deploy:<wbr>backend:<wbr>integration'}
    ${'deploy/backend_tests.integration'} | ${'deploy/<wbr>backend_<wbr>tests.integration'}
    ${'deploy:create-users:integration'}  | ${'deploy:<wbr>create-users:<wbr>integration'}
    ${'rspec unit 1/20'}                  | ${'rspec unit 1/20'}
    ${'release:v1.2.3'}                   | ${'release:<wbr>v1.2.3'}
    ${'deploy::backend'}                  | ${'deploy::<wbr>backend'}
    ${'deploy:'}                          | ${'deploy:'}
    ${'_foo'}                             | ${'_<wbr>foo'}
    ${'build: app'}                       | ${'build: app'}
    ${'lint:node.js'}                     | ${'lint:<wbr>node.js'}
    ${''}                                 | ${''}
  `('with the name "$name"', ({ name, expectedHtml }) => {
    beforeEach(() => {
      createComponent({ name });
    });

    it('renders the expected line break opportunities', () => {
      expect(findName().element.innerHTML.replace(/<!--.*?-->/g, '')).toBe(expectedHtml);
    });

    it('keeps the name unchanged in the text and the title', () => {
      expect(findName().text()).toBe(name);
      expect(findName().attributes('title')).toBe(name);
    });
  });
});
