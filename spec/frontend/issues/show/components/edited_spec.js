import { GlLink } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { removeWhitespace } from 'helpers/text_helper';
import { getTimeago } from '~/lib/utils/datetime_utility';
import Edited from '~/issues/show/components/edited.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';

describe('Edited component', () => {
  let wrapper;

  const timeago = getTimeago();
  const updatedAt = '2017-05-15T12:31:04.428Z';

  const findAuthorLink = () => wrapper.findComponent(GlLink);
  const findTimeAgoTooltip = () => wrapper.findComponent(TimeAgoTooltip);
  const formatText = (text) => removeWhitespace(text.trim());

  const mountComponent = (propsData) => mount(Edited, { propsData });

  describe('task status section', () => {
    describe('task status text', () => {
      describe('when there is completion_count', () => {
        describe('when there is a task status', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completed_count: 1, count: 3 } });
          });

          it('renders', () => {
            expect(wrapper.text()).toContain('1 of 3 checklist items completed');
          });
        });

        describe('when task count is 0', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completed_count: 0, count: 0 } });
          });

          it('does not render', () => {
            expect(wrapper.text()).not.toContain('0 of 0 checklist items completed');
          });
        });

        describe('when there is a task status and no items were checked yet', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completed_count: 0, count: 3 } });
          });

          it('renders "0 of x"', () => {
            expect(wrapper.text()).toContain('0 of 3 checklist items completed');
          });
        });
      });

      describe('when there is completionCount', () => {
        describe('when there is a task status', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completedCount: 1, count: 3 } });
          });

          it('renders', () => {
            expect(wrapper.text()).toContain('1 of 3 checklist items completed');
          });
        });

        describe('when task count is 0', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completedCount: 0, count: 0 } });
          });

          it('does not render', () => {
            expect(wrapper.text()).not.toContain('0 of 0 checklist items completed');
          });
        });

        describe('when there is a task status and no items were checked yet', () => {
          beforeEach(() => {
            wrapper = mountComponent({ taskCompletionStatus: { completedCount: 0, count: 3 } });
          });

          it('renders "0 of x"', () => {
            expect(wrapper.text()).toContain('0 of 3 checklist items completed');
          });
        });
      });
    });

    describe('checkmark', () => {
      describe('when all tasks are completed', () => {
        beforeEach(() => {
          wrapper = mountComponent({ taskCompletionStatus: { completed_count: 3, count: 3 } });
        });

        it('renders', () => {
          expect(wrapper.text()).toContain('✓');
        });
      });

      describe('when tasks are incomplete', () => {
        beforeEach(() => {
          wrapper = mountComponent({ taskCompletionStatus: { completed_count: 2, count: 3 } });
        });

        it('does not render', () => {
          expect(wrapper.text()).not.toContain('✓');
        });
      });

      describe('when task count is 0', () => {
        beforeEach(() => {
          wrapper = mountComponent({ taskCompletionStatus: { completed_count: 0, count: 0 } });
        });

        it('does not render', () => {
          expect(wrapper.text()).not.toContain('✓');
        });
      });
    });

    describe('middot', () => {
      describe('when there is also "Edited by" text', () => {
        beforeEach(() => {
          wrapper = mountComponent({
            taskCompletionStatus: { completed_count: 3, count: 3 },
            updatedAt,
          });
        });

        it('renders', () => {
          expect(wrapper.text()).toContain('·');
        });
      });

      describe('when there is no "Edited by" text', () => {
        beforeEach(() => {
          wrapper = mountComponent({ taskCompletionStatus: { completed_count: 3, count: 3 } });
        });

        it('does not render', () => {
          expect(wrapper.text()).not.toContain('·');
        });
      });
    });
  });

  it('renders an edited at+by string', () => {
    wrapper = mountComponent({
      updatedAt,
      updatedByName: 'Some User',
      updatedByPath: '/some_user',
    });

    expect(formatText(wrapper.text())).toBe(`Edited ${timeago.format(updatedAt)} by Some User`);
    expect(findAuthorLink().attributes('href')).toBe('/some_user');
    expect(findTimeAgoTooltip().exists()).toBe(true);
  });

  it('if no updatedByName and updatedByPath is provided, no user element will be rendered', () => {
    wrapper = mountComponent({
      updatedAt,
    });

    expect(formatText(wrapper.text())).toBe(`Edited ${timeago.format(updatedAt)}`);
    expect(findAuthorLink().exists()).toBe(false);
    expect(findTimeAgoTooltip().exists()).toBe(true);
  });
});
