import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import WikiTemplatesListEntry from '~/wikis/components/wiki_templates_list_entry.vue';

describe('WikiTemplatesListEntry', () => {
  let wrapper;

  const createPage = ({ slug, title = slug, children = [] }) => ({
    slug,
    title,
    path: `/group/project/-/wikis/${slug}`,
    children,
  });

  const createComponent = ({ page, canCreate = true }) => {
    wrapper = mountExtended(WikiTemplatesListEntry, {
      propsData: { page },
      provide: {
        canCreate,
        newFromTemplateUrl:
          '/group/project/-/wikis/new?back_url=%2Fgroup%2Fproject%2F-%2Fwikis%2Ftemplates',
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
    });
  };

  const findPageLinks = () => wrapper.findAllByTestId('wiki-page-link');
  const findEditButtons = () => wrapper.findAllByTestId('wiki-template-edit-button');
  const findCreateButtons = () => wrapper.findAllByTestId('wiki-template-create-button');

  describe('for a template', () => {
    beforeEach(() => {
      createComponent({ page: createPage({ slug: 'templates/bug', title: 'bug' }) });
    });

    it('renders a link to the template with its title', () => {
      const link = wrapper.findByTestId('wiki-page-link');

      expect(link.text()).toBe('bug');
      expect(link.attributes()).toMatchObject({
        href: '/group/project/-/wikis/templates/bug',
        'data-qa-page-name': 'templates/bug',
      });
    });

    it('renders an edit button', () => {
      expect(findEditButtons().at(0).attributes()).toMatchObject({
        href: '/group/project/-/wikis/templates/bug/edit',
        title: 'Edit template',
        'aria-label': 'Edit template',
      });
    });

    it('renders a Create from template button', () => {
      const button = findCreateButtons().at(0);

      expect(button.text()).toBe('Create from template');
      expect(button.attributes()).toMatchObject({
        href: '/group/project/-/wikis/new?back_url=%2Fgroup%2Fproject%2F-%2Fwikis%2Ftemplates&selected_template_slug=templates%2Fbug',
        title: 'Create a new wiki page using this template',
      });
    });
  });

  describe('for the home template', () => {
    beforeEach(() => {
      createComponent({ page: createPage({ slug: 'templates/home', title: 'home' }) });
    });

    it('renders the human title', () => {
      expect(wrapper.findByTestId('wiki-page-link').text()).toBe('Home');
    });
  });

  describe('when the user cannot create pages', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({ slug: 'templates/bug', title: 'bug' }),
        canCreate: false,
      });
    });

    it('renders the link without the buttons', () => {
      expect(findPageLinks()).toHaveLength(1);
      expect(findEditButtons()).toHaveLength(0);
      expect(findCreateButtons()).toHaveLength(0);
    });
  });

  describe('for a directory', () => {
    beforeEach(() => {
      createComponent({
        page: createPage({
          slug: 'templates/issues',
          title: 'issues',
          children: [
            createPage({ slug: 'templates/issues/bug', title: 'bug' }),
            createPage({ slug: 'templates/issues/feature', title: 'feature' }),
          ],
        }),
      });
    });

    it('renders a link to the directory', () => {
      const link = wrapper.findByTestId('wiki-dir-page-link');

      expect(link.text()).toBe('issues');
      expect(link.attributes()).toMatchObject({
        href: '/group/project/-/wikis/templates/issues',
        'data-qa-page-name': 'issues',
      });
    });

    it('renders its templates with their buttons', () => {
      expect(findPageLinks().wrappers.map((link) => link.text())).toEqual(['bug', 'feature']);
      expect(findEditButtons()).toHaveLength(2);
      expect(findCreateButtons()).toHaveLength(2);
    });
  });
});
