import { GlDisclosureDropdown } from '@gitlab/ui';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import WorkItemListActions from '~/work_items/list/components/work_item_list_actions.vue';
import WorkItemCsvExportModal from '~/work_items/list/components/work_items_csv_export_modal.vue';
import WorkItemsCsvImportModal from '~/work_items/list/components/work_items_csv_import_modal.vue';
import WorkItemByEmail from '~/work_items/list/components/work_item_by_email.vue';
import * as urlUtility from '~/lib/utils/url_utility';

describe('WorkItemsListActions component', () => {
  let wrapper;
  let glModalDirective;

  const projectImportJiraPath = 'gitlab-org/gitlab-test/-/import/jira';
  const rssPath = '/rss/path';
  const calendarPath = '/calendar/path';
  const fullPath = 'gitlab-org/gitlab-test';
  const canExport = true;

  const workItemCount = 10;

  function createComponent(injectedProperties = {}, props = {}) {
    glModalDirective = jest.fn();
    return mountExtended(WorkItemListActions, {
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
        glModal: {
          bind(_, { value }) {
            glModalDirective(value);
          },
        },
      },
      provide: {
        projectImportJiraPath: null,
        rssPath: null,
        calendarPath: null,
        canImportWorkItems: false,
        canAdminProject: false,
        ...injectedProperties,
      },
      propsData: {
        workItemCount,
        canExport,
        fullPath,
        ...props,
      },
    });
  }

  const findDropdown = () => wrapper.findComponent(GlDisclosureDropdown);
  const findExportButton = () => wrapper.findComponentByTestId('export-as-csv-button');
  const findExportModal = () => wrapper.findComponent(WorkItemCsvExportModal);
  const findImportButton = () => wrapper.findComponentByTestId('import-csv-button');
  const findImportModal = () => wrapper.findComponent(WorkItemsCsvImportModal);
  const findImportFromJiraLink = () => wrapper.findComponentByTestId('import-from-jira-link');
  const findRssLink = () => wrapper.findByTestId('subscribe-rss');
  const findCalendarLink = () => wrapper.findByTestId('subscribe-calendar');
  const findWorkItemByEmail = () => wrapper.findComponent(WorkItemByEmail);

  it('renders a small horizontal ellipsis toggle labelled "More actions"', () => {
    wrapper = createComponent();

    expect(findDropdown().props()).toMatchObject({
      icon: 'ellipsis_h',
      size: 'small',
      toggleText: 'More actions',
    });
    expect(findDropdown().attributes('title')).toBe('More actions');
    expect(getBinding(findDropdown().element, 'gl-tooltip').modifiers.bottom).toBe(true);
  });

  describe('import/export options', () => {
    describe('when projectImportJiraPath is provided', () => {
      describe('and canAdminProject is true', () => {
        beforeEach(() => {
          wrapper = createComponent({ projectImportJiraPath, canAdminProject: true });
        });

        it('renders the dropdown', () => {
          expect(findDropdown().exists()).toBe(true);
        });

        it('renders the import from Jira dropdown item', () => {
          expect(findImportFromJiraLink().exists()).toBe(true);
          expect(findImportFromJiraLink().props('item').href).toBe(projectImportJiraPath);
        });
      });

      describe('and canAdminProject is false', () => {
        beforeEach(() => {
          wrapper = createComponent({ projectImportJiraPath, canAdminProject: false });
        });

        it('does not render the import from Jira dropdown item', () => {
          expect(findImportFromJiraLink().exists()).toBe(false);
        });
      });
    });

    describe('when canExport is true', () => {
      beforeEach(() => {
        wrapper = createComponent();
      });

      it('displays the export button and the dropdown', () => {
        expect(findExportButton().exists()).toBe(true);
        expect(findDropdown().exists()).toBe(true);
      });

      it('renders the export modal', () => {
        expect(findExportModal().props()).toMatchObject({
          modalId: 'work-item-export-modal',
          workItemCount,
        });
      });

      it('opens the export modal', () => {
        findExportButton().vm.$emit('click');

        expect(glModalDirective).toHaveBeenCalledWith('work-item-export-modal');
      });
    });

    describe('when canExport is false', () => {
      beforeEach(() => {
        wrapper = createComponent({}, { canExport: false });
      });

      it('does not display the export button and modal', () => {
        expect(findExportButton().exists()).toBe(false);
        expect(findExportModal().exists()).toBe(false);
      });
    });

    describe('when canImportWorkItems=true', () => {
      beforeEach(() => {
        wrapper = createComponent({ canImportWorkItems: true });
      });

      it('displays the import button and the dropdown', () => {
        expect(findImportButton().exists()).toBe(true);
        expect(findDropdown().exists()).toBe(true);
      });

      it('renders the import modal', () => {
        expect(findImportModal().props()).toMatchObject({
          modalId: 'work-item-import-modal',
          fullPath,
        });
      });

      it('opens the import modal', () => {
        findImportButton().vm.$emit('click');

        expect(glModalDirective).toHaveBeenCalledWith('work-item-import-modal');
      });
    });

    describe('when canImportWorkItems=false', () => {
      beforeEach(() => {
        wrapper = createComponent({ canImportWorkItems: false });
      });

      it('does not display the import button and modal', () => {
        expect(findImportButton().exists()).toBe(false);
        expect(findImportModal().exists()).toBe(false);
      });
    });
  });

  describe('subscribe dropdown options', () => {
    beforeEach(() => {
      wrapper = createComponent({ rssPath, calendarPath });
    });

    it('renders the dropdown if rssPath or calendarPath is provided', () => {
      expect(findDropdown().exists()).toBe(true);
    });

    it('renders the RSS link with the correct href', () => {
      expect(findRssLink().exists()).toBe(true);
      expect(findRssLink().attributes('href')).toBe(rssPath);
    });

    it('renders the Calendar link with the correct href', () => {
      expect(findCalendarLink().exists()).toBe(true);
      expect(findCalendarLink().attributes('href')).toBe(calendarPath);
    });
  });

  describe('RSS dynamic update', () => {
    const baseRssPath = '/gitlab-org/gitlab/-/work_items.atom?feed_token=abc123';

    it('uses filtered RSS path in subscription dropdown', () => {
      const urlParams = {
        assignee_username: 'john-doe',
        state: 'opened',
      };

      wrapper = createComponent({ rssPath: baseRssPath }, { urlParams });

      const rssLink = findRssLink();
      expect(rssLink.attributes('href')).toContain('assignee_username=john-doe');
      expect(rssLink.attributes('href')).toContain('state=opened');
      expect(rssLink.attributes('href')).toContain(
        '/gitlab-org/gitlab/-/work_items.atom?feed_token=abc123',
      );
    });

    describe('when urlParams is empty', () => {
      let rssLink;

      beforeEach(() => {
        wrapper = createComponent({ rssPath: baseRssPath }, { urlParams: {} });
        rssLink = findRssLink();
      });

      it('returns the original RSS path', () => {
        expect(rssLink.attributes('href')).toBe(baseRssPath);
      });
    });

    describe('when rssPath is not provided', () => {
      beforeEach(() => {
        wrapper = createComponent({ rssPath: null }, { urlParams: { state: 'opened' } });
      });

      it('returns null', () => {
        expect(findRssLink().exists()).toBe(false);
      });
    });

    describe('error handling', () => {
      describe('when URL construction fails', () => {
        let rssLink;

        beforeEach(() => {
          jest.spyOn(urlUtility, 'mergeUrlParams').mockImplementation(() => {
            throw new Error('Invalid URL');
          });
          const urlParams = {
            assignee_username: 'john-doe',
          };
          wrapper = createComponent({ rssPath: baseRssPath }, { urlParams });
          rssLink = findRssLink();
        });

        it('emits error event and falls back to original path', () => {
          expect(rssLink.exists()).toBe(true);
          expect(rssLink.attributes('href')).toBe(baseRssPath);

          expect(wrapper.emitted('error')).toBeDefined();
          expect(wrapper.emitted('error')[0]).toEqual([
            'An error occurred updating the RSS link. Please refresh the page to try again.',
          ]);
        });
      });
    });
  });

  describe('WorkItemByEmail component', () => {
    describe('when showWorkItemByEmailButton is false', () => {
      beforeEach(() => {
        wrapper = createComponent();
      });

      it('does not render', () => {
        expect(findWorkItemByEmail().exists()).toBe(false);
      });
    });

    describe('when showWorkItemByEmailButton is true', () => {
      beforeEach(() => {
        wrapper = createComponent({}, { showWorkItemByEmailButton: true });
      });

      it('renders with correct tracking attributes', () => {
        expect(findWorkItemByEmail().exists()).toBe(true);
        expect(findWorkItemByEmail().attributes()).toMatchObject({
          'data-track-action': 'click_email_work_item_project_work_items_empty_list_page',
          'data-track-label': 'email_work_item_project_work_items_empty_list',
        });
      });
    });
  });
});
