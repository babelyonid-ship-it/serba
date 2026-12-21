import { GlEmptyState, GlSprintf, GlButton } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';

import { nextTick } from 'vue';
import ExternalIssuesListEmptyState from 'ee/external_issues_list/components/external_issues_list_empty_state.vue';
import { externalIssuesListEmptyStateI18n } from 'ee/external_issues_list/constants';
import { STATUS_ALL, STATUS_CLOSED, STATUS_OPEN } from '~/issues/constants';

import { mockProvide } from '../mock_data';

const createComponent = (props = {}) =>
  shallowMount(ExternalIssuesListEmptyState, {
    provide: mockProvide,
    propsData: {
      currentState: 'opened',
      issuesCount: {
        [STATUS_OPEN]: 0,
        [STATUS_CLOSED]: 0,
        [STATUS_ALL]: 0,
      },
      hasFiltersApplied: false,
      ...props,
    },
    stubs: { GlEmptyState },
  });

describe('ExternalIssuesListEmptyState', () => {
  let wrapper;

  const findEmptyState = () => wrapper.findComponent(GlEmptyState);

  beforeEach(() => {
    wrapper = createComponent();
  });

  describe('computed', () => {
    describe('hasIssues', () => {
      describe('when total of opened and closed issues within `issuesCount` is 0', () => {
        it('returns false', () => {
          expect(wrapper.vm.hasIssues).toBe(false);
        });
      });

      describe('when total of opened and closed issues within `issuesCount` is more than 0', () => {
        beforeEach(async () => {
          wrapper.setProps({
            issuesCount: {
              [STATUS_OPEN]: 1,
              [STATUS_CLOSED]: 1,
            },
          });
          await nextTick();
        });

        it('returns true', () => {
          expect(wrapper.vm.hasIssues).toBe(true);
        });
      });
    });

    describe('emptyStateTitle', () => {
      describe('when hasFiltersApplied prop is true', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: true,
          });

          await nextTick();
        });

        it('returns correct string', () => {
          expect(findEmptyState().props('title')).toBe(
            externalIssuesListEmptyStateI18n.titleWhenFilters,
          );
        });
      });

      describe('when hasFiltersApplied prop is false and hasIssues is true', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: false,
            issuesCount: {
              [STATUS_OPEN]: 1,
              [STATUS_CLOSED]: 1,
            },
          });

          await nextTick();
        });

        it('returns correct string', () => {
          expect(findEmptyState().props('title')).toBe(
            externalIssuesListEmptyStateI18n.filterStateEmptyMessage[STATUS_OPEN],
          );
        });
      });

      describe('when both hasFiltersApplied and hasIssues props are false', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: false,
          });
          await nextTick();
        });

        it('returns default title string', () => {
          expect(findEmptyState().props('title')).toBe(mockProvide.emptyStateNoIssueText);
        });
      });
    });

    describe('emptyStateDescription', () => {
      describe('when hasFiltersApplied prop is true', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: true,
          });

          await nextTick();
        });

        it('returns correct string', () => {
          expect(wrapper.vm.emptyStateDescription).toBe(
            externalIssuesListEmptyStateI18n.descriptionWhenFilters,
          );
        });
      });

      describe('when both hasFiltersApplied and hasIssues props are false', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: false,
          });

          await nextTick();
        });

        it('returns correct string', () => {
          expect(wrapper.vm.emptyStateDescription).toBe(
            externalIssuesListEmptyStateI18n.descriptionWhenNoIssues,
          );
        });
      });

      describe('when hasFiltersApplied is false and hasIssues is true', () => {
        beforeEach(async () => {
          wrapper.setProps({
            hasFiltersApplied: false,
            issuesCount: {
              [STATUS_OPEN]: 1,
              [STATUS_CLOSED]: 1,
            },
          });

          await nextTick();
        });

        it('returns empty string', () => {
          expect(wrapper.vm.emptyStateDescription).toBe('');
        });
      });
    });
  });

  describe('template', () => {
    it('renders gl-empty-state component', () => {
      expect(wrapper.findComponent(GlEmptyState).exists()).toBe(true);
    });

    it('renders empty state title', async () => {
      const emptyStateEl = wrapper.findComponent(GlEmptyState);

      expect(emptyStateEl.props()).toMatchObject({
        svgPath: mockProvide.emptyStatePath,
        title: mockProvide.emptyStateNoIssueText,
      });

      wrapper.setProps({
        hasFiltersApplied: true,
      });

      await nextTick();

      expect(emptyStateEl.props('title')).toBe(externalIssuesListEmptyStateI18n.titleWhenFilters);

      wrapper.setProps({
        hasFiltersApplied: false,
        issuesCount: {
          [STATUS_OPEN]: 1,
          [STATUS_CLOSED]: 1,
        },
      });

      await nextTick();

      expect(emptyStateEl.props('title')).toBe(
        externalIssuesListEmptyStateI18n.filterStateEmptyMessage[STATUS_OPEN],
      );
    });

    it('renders empty state description', () => {
      const descriptionEl = wrapper.findComponent(GlSprintf);

      expect(descriptionEl.exists()).toBe(true);
      expect(descriptionEl.attributes('message')).toBe(
        'To keep this project going, create a new issue.',
      );
    });

    describe('when issues are present', () => {
      let descriptionEl;

      beforeEach(async () => {
        wrapper.setProps({
          issuesCount: {
            [STATUS_OPEN]: 1,
            [STATUS_CLOSED]: 1,
          },
        });
        await nextTick();
        descriptionEl = wrapper.findComponent(GlSprintf);
      });

      it('does not render empty state description', () => {
        expect(descriptionEl.exists()).toBe(false);
      });
    });

    it('renders "create issue button', () => {
      const buttonEl = wrapper.findComponent(GlButton);

      expect(buttonEl.exists()).toBe(true);
      expect(buttonEl.attributes('href')).toBe(mockProvide.issueCreateUrl);
      expect(buttonEl.text()).toBe(mockProvide.createNewIssueText);
    });
  });
});
