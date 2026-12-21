import { GlLink } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import EnvironmentPresenter from '~/glql/components/presenters/environment.vue';
import { MOCK_ENVIRONMENT } from '../../mock_data';

describe('EnvironmentPresenter', () => {
  let wrapper;

  const createComponent = (data) => {
    wrapper = shallowMountExtended(EnvironmentPresenter, { propsData: { data } });
  };

  const findLink = () => wrapper.findComponent(GlLink);

  beforeEach(() => {
    gon.relative_url_root = '';
  });

  it('links to the environment, labelled with its name and project', () => {
    createComponent(MOCK_ENVIRONMENT);

    expect(findLink().attributes('href')).toBe(MOCK_ENVIRONMENT.path);
    expect(findLink().text()).toBe('production (gitlab-org/gitlab-test)');
  });

  describe('without a path', () => {
    beforeEach(() => {
      createComponent({ ...MOCK_ENVIRONMENT, path: null });
    });

    it('renders the name as plain text', () => {
      expect(findLink().exists()).toBe(false);
      expect(wrapper.text()).toBe('production');
    });
  });
});
