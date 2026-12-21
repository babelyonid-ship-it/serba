import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlCollapsibleListbox, GlSkeletonLoader, GlLink } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import WorkItemDescriptionTemplateListbox from '~/work_items/components/work_item_description_template_listbox.vue';
import descriptionTemplatesListQuery from '~/work_items/graphql/work_item_description_templates_list.query.graphql';
import descriptionTemplatesSearchQuery from '~/work_items/graphql/work_item_description_templates_search.query.graphql';

Vue.use(VueApollo);

const mockTemplatesList = [
  {
    name: 'template 1',
    __typename: 'WorkItemDescriptionTemplate',
    category: 'GROUP A',
    projectId: '1',
  },
  {
    name: 'template 2',
    __typename: 'WorkItemDescriptionTemplate',
    category: 'GROUP A',
    projectId: '2',
  },
  {
    name: 'template 3',
    __typename: 'WorkItemDescriptionTemplate',
    category: 'GROUP B',
    projectId: '3',
  },
  {
    name: 'Bug',
    __typename: 'WorkItemDescriptionTemplate',
    category: 'GROUP C',
    projectId: '4',
  },
  {
    name: 'template 1',
    __typename: 'WorkItemDescriptionTemplate',
    category: 'GROUP C',
    projectId: '1',
  },
];

const mockTemplateBeyondFirstPage = {
  name: 'Bug report',
  __typename: 'WorkItemDescriptionTemplate',
  category: 'GROUP D',
  projectId: '5',
};

const createTemplatesResult = (nodes, { hasNextPage = false } = {}) => ({
  data: {
    namespace: {
      __typename: 'Namespace',
      id: 'gid://gitlab/Project/1',
      workItemDescriptionTemplates: nodes && {
        __typename: 'WorkItemDescriptionTemplateConnection',
        nodes,
        pageInfo: {
          __typename: 'PageInfo',
          hasNextPage,
        },
      },
    },
  },
});

const mockDescriptionTemplatesResult = createTemplatesResult(mockTemplatesList);
const mockEmptyDescriptionTemplatesResult = createTemplatesResult([]);
const mockFirstPageResult = createTemplatesResult(mockTemplatesList, { hasNextPage: true });
const mockSearchResult = createTemplatesResult([mockTemplatesList[3], mockTemplateBeyondFirstPage]);
const mockNoMatchResult = createTemplatesResult(null);

const fullPath = 'gitlab-org/gitlab';

describe('WorkItemDescriptionTemplateListbox', () => {
  let wrapper;
  let handler;
  let searchHandler;
  let resolveAll;
  let resolveQuery;
  let rejectQuery;

  const createComponent = ({
    template,
    templatesResult = mockDescriptionTemplatesResult,
    canReset = true,
  } = {}) => {
    handler = jest.fn().mockResolvedValue(templatesResult);
    searchHandler = jest.fn().mockResolvedValue(mockSearchResult);
    const mockApollo = createControlledMockApollo([
      [descriptionTemplatesListQuery, handler],
      [descriptionTemplatesSearchQuery, searchHandler],
    ]);
    ({ resolveAll, resolveQuery, rejectQuery } = mockApollo);

    wrapper = mountExtended(WorkItemDescriptionTemplateListbox, {
      apolloProvider: mockApollo.apolloProvider,
      propsData: {
        fullPath,
        template,
        canReset,
      },
    });
  };

  const findListbox = () => wrapper.findComponent(GlCollapsibleListbox);
  const findSkeletonLoader = () => wrapper.findComponent(GlSkeletonLoader);
  const findTemplateMessage = () => wrapper.findByTestId('template-message');
  const findTemplateMessageLink = () => wrapper.findComponent(GlLink);
  const findClearButton = () => wrapper.findComponentByTestId('clear-template');
  const findResetButton = () => wrapper.findComponentByTestId('reset-template');
  const findSearchHint = () => wrapper.findByTestId('template-search-hint');
  const findResultsLabel = () => wrapper.findByTestId('listbox-number-of-results');
  const findListedTemplateNames = () =>
    findListbox()
      .props('items')
      .flatMap((group) => group.options.map((option) => option.text));

  it('displays a skeleton loader', () => {
    createComponent();
    expect(findSkeletonLoader().exists()).toBe(true);
  });

  describe('when the templates have been fetched', () => {
    it('does not display a skeleton loader', async () => {
      createComponent();
      await resolveAll();
      expect(findSkeletonLoader().exists()).toBe(false);
    });

    describe('and there are templates to display', () => {
      describe('and there is no template already selected', () => {
        beforeEach(async () => {
          createComponent();
          await resolveAll();
        });

        it('renders a collapsible-listbox component', () => {
          expect(findListbox().exists()).toBe(true);
        });

        it('displays "Choose a template" by default', () => {
          expect(findListbox().text()).toContain('Choose a template');
        });

        it('displays a header in the listbox that says "Select template"', () => {
          expect(findListbox().text()).toContain('Select template');
        });
      });

      describe('when there is already a template selected', () => {
        beforeEach(async () => {
          createComponent({
            template: mockTemplatesList[0],
          });
          await resolveAll();
        });

        it('displays the template name in the listbox', () => {
          expect(findListbox().text()).toContain(mockTemplatesList[0].name);
        });
      });

      describe('when selecting template from project settings', () => {
        const projectSettingsTemplate = {
          name: 'Default (Project Settings)',
          __typename: 'WorkItemDescriptionTemplate',
          category: 'Project Templates',
          projectId: '1',
        };

        const templatesWithDefault = createTemplatesResult([
          projectSettingsTemplate,
          {
            name: 'Default',
            __typename: 'WorkItemDescriptionTemplate',
            category: 'Project Templates',
            projectId: '1',
          },
          ...mockTemplatesList,
        ]);

        describe('when "Default (Project Settings)" is first in the list of templates', () => {
          beforeEach(async () => {
            createComponent({
              template: { name: 'default', projectId: null },
              templatesResult: templatesWithDefault,
            });
            await resolveAll();
          });

          it('prioritizes "Default (Project Settings)"', () => {
            expect(findListbox().props('selected')).toBe(
              JSON.stringify({
                name: 'Default (Project Settings)',
                category: 'Project Templates',
                projectId: '1',
              }),
            );
          });
        });

        it('displays "Default" for "Default (Project Settings)" template', async () => {
          createComponent({
            template: projectSettingsTemplate,
            templatesResult: templatesWithDefault,
          });
          await resolveAll();

          expect(findListbox().props('toggleText')).toBe('Default');
        });

        describe('when "Default (Project Settings)" is not first', () => {
          beforeEach(async () => {
            createComponent({
              template: { name: 'template 1', projectId: null },
            });
            await resolveAll();
          });

          it('matches by name', () => {
            expect(findListbox().props('selected')).toBe(
              JSON.stringify({
                name: 'template 1',
                category: 'GROUP A',
                projectId: '1',
              }),
            );
          });
        });

        describe('when template name is not "default"', () => {
          beforeEach(async () => {
            createComponent({
              template: { name: 'Bug', projectId: null },
              templatesResult: templatesWithDefault,
            });
            await resolveAll();
          });

          it('matches template by name', () => {
            expect(findListbox().props('selected')).toBe(
              JSON.stringify({
                name: 'Bug',
                category: 'GROUP C',
                projectId: '4',
              }),
            );
          });
        });
      });

      describe('when only a template name is provided and more templates exist', () => {
        describe('and the template is not in the first page', () => {
          beforeEach(async () => {
            createComponent({
              template: { name: 'bug REPORT', projectId: null, category: null },
              templatesResult: mockFirstPageResult,
            });
            await resolveAll();
          });

          it('searches the templates by that name', () => {
            expect(searchHandler).toHaveBeenCalledTimes(1);
            expect(searchHandler).toHaveBeenCalledWith({ fullPath, nameSearch: 'bug REPORT' });
          });

          it('selects the template found by the search', () => {
            expect(wrapper.emitted('select-template')).toEqual([
              [{ name: 'Bug report', category: 'GROUP D', projectId: '5' }],
            ]);
          });
        });

        describe('and the template is in the first page', () => {
          beforeEach(async () => {
            createComponent({
              template: { name: 'Bug', projectId: null, category: null },
              templatesResult: mockFirstPageResult,
            });
            await resolveAll();
          });

          it('does not search the templates by that name', () => {
            expect(searchHandler).not.toHaveBeenCalled();
          });

          it('selects the template from the first page', () => {
            expect(wrapper.emitted('select-template')).toEqual([
              [{ name: 'Bug', category: 'GROUP C', projectId: '4' }],
            ]);
          });
        });
      });

      describe('when only a template name is provided and every template is loaded', () => {
        beforeEach(async () => {
          createComponent({ template: { name: 'Bug report', projectId: null, category: null } });
          await resolveAll();
        });

        it('does not search the templates by that name', () => {
          expect(searchHandler).not.toHaveBeenCalled();
        });

        it('does not select a template', () => {
          expect(wrapper.emitted('select-template')).toBeUndefined();
        });
      });

      describe('when the listbox is opened and every template is loaded', () => {
        beforeEach(async () => {
          createComponent();
          await resolveAll();
          findListbox().vm.$emit('shown');
          await nextTick();
        });

        it('displays a list of templates', () => {
          const text = findListbox().text();
          for (const template of mockTemplatesList) {
            expect(text).toContain(template.name);
          }
        });

        it('displays group names for the templates', () => {
          const text = findListbox().text();
          expect(text).toContain('GROUP A');
          expect(text).toContain('GROUP B');
          expect(text).toContain('GROUP C');
        });

        it('allows case insensitive searching to narrow down results', async () => {
          // only matches 'Bug'
          findListbox().vm.$emit('search', 'bug');
          await nextTick();
          expect(findListbox().props('items')).toHaveLength(1);
        });

        it('searches the loaded templates without a request', async () => {
          findListbox().vm.$emit('search', 'bug');
          await nextTick();

          expect(searchHandler).not.toHaveBeenCalled();
          expect(findListbox().props('searching')).toBe(false);
        });

        it('does not display the search hint', () => {
          expect(findSearchHint().exists()).toBe(false);
          expect(findResultsLabel().text()).toBe('5 results');
        });

        describe('clear selected template', () => {
          it('displays a "no template" button', () => {
            expect(findClearButton().text()).toBe('No template');
          });

          describe('when the "no template" button is clicked', () => {
            beforeEach(async () => {
              await findClearButton().vm.$emit('click');
            });

            it('emits a "clear" event', () => {
              expect(wrapper.emitted('clear')).toHaveLength(1);
            });
          });
        });

        describe('resetting selected template', () => {
          it('displays a "reset template" button', () => {
            expect(findResetButton().text()).toBe('Reset template');
          });

          describe('when the "reset template" button is clicked', () => {
            beforeEach(async () => {
              await findResetButton().vm.$emit('click');
            });

            it('emits a "reset" event', () => {
              expect(wrapper.emitted('reset')).toHaveLength(1);
            });
          });
        });
      });

      describe('when the listbox is opened and more templates exist', () => {
        beforeEach(async () => {
          createComponent({ templatesResult: mockFirstPageResult });
          await resolveAll();
          findListbox().vm.$emit('shown');
          await nextTick();
        });

        it('displays the search hint', () => {
          expect(findSearchHint().text()).toBe('Showing 5 templates. Search to find more.');
        });

        it('adds the search hint to the screen reader results label', () => {
          expect(findResultsLabel().text()).toBe(
            '5 results. Showing 5 templates. Search to find more.',
          );
        });

        describe('and a search term is entered', () => {
          beforeEach(async () => {
            findListbox().vm.$emit('search', 'bug');
            await waitForPromises();
          });

          it('sends the search term to the server', () => {
            expect(searchHandler).toHaveBeenCalledWith({ fullPath, nameSearch: 'bug' });
          });

          it('marks the listbox as searching while the request is pending', () => {
            expect(findListbox().props('searching')).toBe(true);
            expect(findSearchHint().exists()).toBe(false);
          });

          describe('when the server responds', () => {
            beforeEach(async () => {
              await resolveQuery(descriptionTemplatesSearchQuery);
            });

            it('displays the templates the server returns', () => {
              expect(findListedTemplateNames()).toEqual(['Bug', 'Bug report']);
              expect(findListbox().props('searching')).toBe(false);
            });

            it('does not display the search hint', () => {
              expect(findSearchHint().exists()).toBe(false);
            });

            describe('and the search term is cleared', () => {
              beforeEach(async () => {
                findListbox().vm.$emit('search', '');
                await nextTick();
              });

              it('displays the first page of templates again without a request', () => {
                expect(findListedTemplateNames()).toEqual([
                  'template 1',
                  'template 2',
                  'template 3',
                  'Bug',
                  'template 1',
                ]);
                expect(searchHandler).toHaveBeenCalledTimes(1);
                expect(findSearchHint().exists()).toBe(true);
              });
            });
          });

          describe('when the server does not support searching by name', () => {
            beforeEach(async () => {
              jest.spyOn(Sentry, 'captureException').mockImplementation();
              await resolveQuery(descriptionTemplatesSearchQuery, {
                errors: [
                  {
                    message:
                      "Field 'workItemDescriptionTemplates' doesn't accept argument 'nameSearch'",
                    extensions: { code: 'argumentNotAccepted', argumentName: 'nameSearch' },
                  },
                ],
              });
            });

            it('reports the error', () => {
              expect(Sentry.captureException).toHaveBeenCalledTimes(1);
            });

            it('searches the loaded templates instead', () => {
              expect(findListedTemplateNames()).toEqual(['Bug']);
              expect(findListbox().props('searching')).toBe(false);
            });

            it('does not display the search hint', () => {
              expect(findSearchHint().exists()).toBe(false);
            });

            describe('and another search term is entered', () => {
              beforeEach(async () => {
                findListbox().vm.$emit('search', 'template 2');
                await waitForPromises();
              });

              it('searches the loaded templates without a request', () => {
                expect(findListedTemplateNames()).toEqual(['template 2']);
                expect(searchHandler).toHaveBeenCalledTimes(1);
              });
            });
          });

          describe('when the search request fails', () => {
            const error = new Error('Network error');

            beforeEach(async () => {
              jest.spyOn(Sentry, 'captureException').mockImplementation();
              await rejectQuery(descriptionTemplatesSearchQuery, error);
            });

            it('reports the error', () => {
              expect(Sentry.captureException).toHaveBeenCalledWith(error);
            });

            it('searches the loaded templates for that search term', () => {
              expect(findListedTemplateNames()).toEqual(['Bug']);
              expect(findListbox().props('searching')).toBe(false);
            });

            describe('and the next search term is entered', () => {
              beforeEach(async () => {
                findListbox().vm.$emit('search', 'bug report');
                await waitForPromises();
                await resolveQuery(descriptionTemplatesSearchQuery);
              });

              it('sends the search term to the server again', () => {
                expect(searchHandler).toHaveBeenLastCalledWith({
                  fullPath,
                  nameSearch: 'bug report',
                });
              });

              it('displays the templates the server returns', () => {
                expect(findListedTemplateNames()).toEqual(['Bug', 'Bug report']);
              });
            });
          });
        });

        describe('and the search matches more templates than one page holds', () => {
          beforeEach(async () => {
            searchHandler.mockResolvedValue(
              createTemplatesResult([mockTemplateBeyondFirstPage], { hasNextPage: true }),
            );
            findListbox().vm.$emit('search', 'bug');
            await waitForPromises();
            await resolveQuery(descriptionTemplatesSearchQuery);
          });

          it('displays the search hint for the returned templates', () => {
            expect(findSearchHint().text()).toBe('Showing 1 template. Search to find more.');
          });
        });

        describe('and the search matches no template', () => {
          beforeEach(async () => {
            searchHandler.mockResolvedValue(mockNoMatchResult);
            findListbox().vm.$emit('search', 'missing');
            await waitForPromises();
            await resolveQuery(descriptionTemplatesSearchQuery);
          });

          it('keeps the listbox with an empty list', () => {
            expect(findListbox().props('items')).toEqual([]);
            expect(findTemplateMessage().exists()).toBe(false);
          });
        });
      });

      describe('when search terms are entered quickly', () => {
        beforeEach(async () => {
          global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = 500;
          createComponent({ templatesResult: mockFirstPageResult });
          await resolveAll();

          findListbox().vm.$emit('search', 'b');
          findListbox().vm.$emit('search', 'bu');
          findListbox().vm.$emit('search', 'bug');
        });

        afterEach(() => {
          global.JEST_DEBOUNCE_THROTTLE_TIMEOUT = undefined;
        });

        it('searches the server once, after typing pauses', async () => {
          await waitForPromises();
          expect(searchHandler).not.toHaveBeenCalled();

          jest.advanceTimersByTime(500);
          await waitForPromises();

          expect(searchHandler).toHaveBeenCalledTimes(1);
          expect(searchHandler).toHaveBeenCalledWith({ fullPath, nameSearch: 'bug' });
        });
      });

      describe('when a template is selected from the list', () => {
        const { name, category, projectId } = mockTemplatesList[0];

        beforeEach(async () => {
          createComponent();
          await resolveAll();
          findListbox().vm.$emit('shown');
          findListbox().vm.$emit('select', JSON.stringify({ name, category, projectId }));
        });

        it('emits the selected template', () => {
          expect(wrapper.emitted('select-template')).toEqual([[{ name, category, projectId }]]);
        });
      });
    });

    describe('but there are no templates to display', () => {
      beforeEach(async () => {
        createComponent({ templatesResult: mockEmptyDescriptionTemplatesResult });
        await resolveAll();
      });
      it('displays a message about adding description templates', () => {
        expect(findTemplateMessage().text()).toMatchInterpolatedText(
          'Add description templates to help your contributors communicate effectively!',
        );
      });
      it('displays a link to the docs', () => {
        expect(findTemplateMessageLink().attributes('href')).toBe(
          '/help/user/project/description_templates',
        );
      });
    });
  });
});
