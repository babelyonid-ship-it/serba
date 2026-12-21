import { GlIcon, GlLink, GlSprintf, GlTruncate } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SessionsScopeTagline from 'ee/ai/duo_agents_platform/components/common/sessions_scope_tagline.vue';

describe('SessionsScopeTagline', () => {
  let wrapper;

  const project = { projectName: 'my-group / my-project', projectWebPath: '/my-group/my-project' };

  const createWrapper = (props = {}) => {
    wrapper = shallowMountExtended(SessionsScopeTagline, {
      propsData: props,
      stubs: { GlSprintf },
    });
  };

  const findProjectTagline = () => wrapper.findByTestId('project-tagline');
  const findSearchWindowNotice = () => wrapper.findByTestId('search-window-notice');
  const findHint = () => wrapper.findByTestId('scope-hint');
  const findStatus = () => wrapper.findByRole('status');
  const findSeparator = () => wrapper.find('[aria-hidden="true"]');

  describe('with a project', () => {
    beforeEach(() => {
      createWrapper(project);
    });

    it('tells the user the list is scoped to that project', () => {
      expect(findProjectTagline().text()).toBe('Showing sessions in');
      expect(findProjectTagline().findComponent(GlTruncate).props()).toMatchObject({
        text: 'my-group / my-project',
        position: 'middle',
        withTooltip: true,
      });
    });

    it('shows the project icon before the project name', () => {
      expect(findProjectTagline().findComponent(GlIcon).props('name')).toBe('project');
    });

    it('links the project name to the project', () => {
      const link = findProjectTagline().findComponent(GlLink);

      expect(link.attributes('href')).toBe('/my-group/my-project');
      expect(link.findComponent(GlTruncate).exists()).toBe(true);
    });

    it('does not show the search window notice', () => {
      expect(findSearchWindowNotice().exists()).toBe(false);
    });
  });

  describe('with a project and the search window notice', () => {
    beforeEach(() => {
      createWrapper({ ...project, showSearchWindowNotice: true });
    });

    it('shows both on the same paragraph, separated by a hidden dot', () => {
      expect(findProjectTagline().element.closest('p')).toBe(
        findSearchWindowNotice().element.closest('p'),
      );
      expect(findSeparator().text()).toBe('·');
    });

    it('tells the user search only covers the last 30 days', () => {
      expect(findSearchWindowNotice().text()).toBe(
        'Search only finds sessions created in the last 30 days.',
      );
    });
  });

  describe('with only the search window notice', () => {
    beforeEach(() => {
      createWrapper({ showSearchWindowNotice: true });
    });

    it('shows the notice without the project', () => {
      expect(findSearchWindowNotice().exists()).toBe(true);
      expect(findProjectTagline().exists()).toBe(false);
    });
  });

  describe('with a hint', () => {
    beforeEach(() => {
      createWrapper({ ...project, hint: 'Enter a number for a merge request, like 123.' });
    });

    it('shows the hint after the project', () => {
      expect(findHint().text()).toBe('Enter a number for a merge request, like 123.');
      expect(findHint().element.closest('p')).toBe(findProjectTagline().element.closest('p'));
    });

    it('announces the hint to screen readers', () => {
      expect(findStatus().element.contains(findHint().element)).toBe(true);
    });
  });

  describe('when a hint appears after mount', () => {
    let statusBeforeHint;

    beforeEach(async () => {
      createWrapper(project);
      statusBeforeHint = findStatus().element;
      await wrapper.setProps({ hint: 'Enter a number for a merge request, like 123.' });
    });

    it('adds the hint to the live region that was already on the page', () => {
      expect(findStatus().element).toBe(statusBeforeHint);
      expect(findStatus().element.contains(findHint().element)).toBe(true);
    });
  });

  describe('without a hint', () => {
    beforeEach(() => {
      createWrapper(project);
    });

    it('does not show a hint', () => {
      expect(findHint().exists()).toBe(false);
    });

    it('keeps an empty live region for a later hint', () => {
      expect(findStatus().text()).toBe('');
    });
  });
});
