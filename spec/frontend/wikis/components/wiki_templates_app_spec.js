import { GlButton } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective } from 'helpers/vue_mock_directive';
import { stubComponent } from 'helpers/stub_component';
import WikiTemplatesApp from '~/wikis/components/wiki_templates_app.vue';
import WikiMoreDropdown from '~/wikis/components/wiki_more_dropdown.vue';
import WikiPagesList from '~/wikis/components/wiki_pages_list.vue';
import WikiTemplatesListEntry from '~/wikis/components/wiki_templates_list_entry.vue';
import PanelActionsPortal from '~/vue_shared/components/panel_actions_portal.vue';

describe('WikiTemplatesApp', () => {
  let wrapper;

  const entry = {
    slug: 'templates/bug',
    title: 'bug',
    path: '/group/project/-/wikis/templates/bug',
    children: [],
  };

  const createComponent = ({ canCreate = true, sortDirection = 'asc' } = {}) => {
    wrapper = shallowMountExtended(WikiTemplatesApp, {
      provide: {
        canCreate,
        newTemplateUrl: '/group/project/-/wikis/templates/new-template?view=create',
        templatesUrl: '/group/project/-/wikis/templates',
        sortDirection,
      },
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      stubs: {
        WikiPagesList: stubComponent(WikiPagesList, {
          data: () => ({ entry }),
          template: `<div>
            <div data-testid="list-actions"><slot name="actions"></slot></div>
            <div data-testid="list-card-actions"><slot name="card-actions"></slot></div>
            <ul data-testid="list-rows"><slot name="row" :entry="entry"></slot></ul>
            <div data-testid="list-empty"><slot name="empty"></slot></div>
          </div>`,
        }),
        PanelActionsPortal: { template: '<div><slot></slot></div>' },
      },
    });
  };

  const findSortButton = () => wrapper.findComponentByTestId('wiki-templates-sort-button');
  const findNewTemplateButton = () => wrapper.findComponentByTestId('wiki-new-template-button');
  const findPanelActions = () => wrapper.findComponent(PanelActionsPortal);
  const findList = () => wrapper.findComponent(WikiPagesList);

  describe('default', () => {
    beforeEach(() => {
      createComponent();
    });

    it('renders the templates list in a card', () => {
      expect(findList().props()).toEqual({
        heading: 'Wiki templates',
        filter: 'TEMPLATES',
        sortDirection: 'asc',
        cardTitle: 'Templates',
        cardIcon: 'template',
        errorMessage: 'Could not load the wiki templates.',
        listClass: 'wiki-templates-list content-list-items-padding',
      });
    });

    it('renders the sort button in the list actions to sort in descending order', () => {
      expect(wrapper.findByTestId('list-actions').findComponent(GlButton).exists()).toBe(true);
      expect(findSortButton().props('icon')).toBe('sort-lowest');
      expect(findSortButton().attributes()).toMatchObject({
        href: '/group/project/-/wikis/templates?direction=desc',
        title: 'Sort direction: Ascending',
        'aria-label': 'Sort direction: Ascending',
      });
    });

    it('renders the New template button in the card actions', () => {
      expect(wrapper.findByTestId('list-card-actions').findComponent(GlButton).exists()).toBe(true);
      expect(findNewTemplateButton().text()).toBe('New template');
      expect(findNewTemplateButton().props('size')).toBe('small');
      expect(findNewTemplateButton().attributes('href')).toBe(
        '/group/project/-/wikis/templates/new-template?view=create',
      );
    });

    it('renders only the more actions dropdown in the panel actions', () => {
      expect(findPanelActions().findComponent(WikiMoreDropdown).exists()).toBe(true);
      expect(findPanelActions().findComponent(GlButton).exists()).toBe(false);
    });

    it('renders each row as a template entry', () => {
      expect(
        wrapper.findByTestId('list-rows').findComponent(WikiTemplatesListEntry).props('page'),
      ).toEqual(entry);
    });

    it('renders the empty state', () => {
      expect(wrapper.findByTestId('wiki-templates-empty').text()).toBe('No templates found');
    });
  });

  describe('when sorted in descending order', () => {
    beforeEach(() => {
      createComponent({ sortDirection: 'desc' });
    });

    it('renders the sort button to sort in ascending order', () => {
      expect(findSortButton().props('icon')).toBe('sort-highest');
      expect(findSortButton().attributes()).toMatchObject({
        href: '/group/project/-/wikis/templates?direction=asc',
        title: 'Sort direction: Descending',
      });
    });

    it('passes the sort direction to the list', () => {
      expect(findList().props('sortDirection')).toBe('desc');
    });
  });

  describe('when the user cannot create pages', () => {
    beforeEach(() => {
      createComponent({ canCreate: false });
    });

    it('does not render the New template button', () => {
      expect(findNewTemplateButton().exists()).toBe(false);
    });
  });
});
