import { GlBadge, GlButton, GlIcon, GlLink, GlPopover, GlSprintf } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import { useFakeDate } from 'helpers/fake_date';
import { resetHTMLFixture, setHTMLFixture } from 'helpers/fixtures';
import { TEST_HOST } from 'helpers/test_constants';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import HiddenBadge from '~/issuable/components/hidden_badge.vue';
import LockedBadge from '~/issuable/components/locked_badge.vue';
import {
  STATUS_CLOSED,
  STATUS_OPEN,
  STATUS_REOPENED,
  TYPE_ISSUE,
  TYPE_TICKET,
} from '~/issues/constants';
import ConfidentialityBadge from '~/vue_shared/components/confidentiality_badge.vue';
import ImportedBadge from '~/vue_shared/components/imported_badge.vue';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import IssuableHeader from '~/vue_shared/issuable/show/components/issuable_header.vue';
import WorkItemTypeIcon from '~/work_items/components/work_item_type_icon.vue';
import { TICKET_CALLOUT_DISMISSED_KEY } from '~/work_items/constants';
import { mockIssuable, mockIssuableShowProps } from '../mock_data';

describe('IssuableHeader component', () => {
  let wrapper;

  const findConfidentialityBadge = () => wrapper.findComponent(ConfidentialityBadge);
  const findStatusBadge = () => wrapper.findComponent(GlBadge);
  const findToggleButton = () => wrapper.findComponent(GlButton);
  const findAuthorLink = () => wrapper.findComponent(GlLink);
  const findPopover = () => wrapper.findComponent(GlPopover);
  const findTimeAgoTooltip = () => wrapper.findComponent(TimeAgoTooltip);
  const findWorkItemTypeIcon = () => wrapper.findComponent(WorkItemTypeIcon);
  const findIcon = (name) =>
    wrapper
      .findAllComponents(GlIcon)
      .wrappers.find((component) => component.props('name') === name);
  const findBlockedBadge = () => wrapper.findComponent(LockedBadge);
  const findHiddenBadge = () => wrapper.findComponent(HiddenBadge);
  const findImportedBadge = () => wrapper.findComponent(ImportedBadge);
  const findExternalLinkIcon = () => findIcon('external-link');
  const findFirstContributionIcon = () => findIcon('first-contribution');
  const findComponentTooltip = (component) => getBinding(component.element, 'gl-tooltip');

  const createComponent = (props = {}, { stubs } = {}) => {
    wrapper = shallowMount(IssuableHeader, {
      directives: {
        GlTooltip: createMockDirective('gl-tooltip'),
      },
      propsData: {
        ...mockIssuable,
        ...mockIssuableShowProps,
        issuableState: STATUS_OPEN,
        issuableType: TYPE_ISSUE,
        ...props,
      },
      slots: {
        'header-actions': `Header actions slot`,
      },
      stubs: {
        GlSprintf,
        ...stubs,
      },
    });
  };

  describe('status badge', () => {
    describe('variant', () => {
      describe('when status is open', () => {
        beforeEach(() => {
          createComponent({ issuableState: STATUS_OPEN });
        });

        it('is `success`', () => {
          expect(findStatusBadge().props('variant')).toBe('success');
        });
      });

      describe('when status is reopened', () => {
        beforeEach(() => {
          createComponent({ issuableState: STATUS_REOPENED });
        });

        it('is `success`', () => {
          expect(findStatusBadge().props('variant')).toBe('success');
        });
      });

      describe('when status is closed', () => {
        beforeEach(() => {
          createComponent({ issuableState: STATUS_CLOSED });
        });

        it('is `info`', () => {
          expect(findStatusBadge().props('variant')).toBe('info');
        });
      });
    });

    describe('icon', () => {
      describe('when statusIcon prop exists', () => {
        beforeEach(() => {
          createComponent({ statusIcon: 'issues' });
        });

        it('renders', () => {
          expect(findStatusBadge().props('icon')).toBe('issues');
        });
      });

      describe('when statusIcon prop does not exist', () => {
        beforeEach(() => {
          createComponent({ statusIcon: '' });
        });

        it('does not render', () => {
          expect(findStatusBadge().findComponent(GlIcon).exists()).toBe(false);
        });
      });
    });

    it('renders status text', () => {
      createComponent();

      expect(findStatusBadge().text()).toBe('Open');
    });
  });

  describe('confidential badge', () => {
    describe('when issuable is confidential', () => {
      beforeEach(() => {
        createComponent({ confidential: true });
      });

      it('renders', () => {
        expect(findConfidentialityBadge().props()).toEqual({
          issuableType: 'issue',
          workspaceType: 'project',
          hideTextInSmallScreens: false,
        });
      });
    });

    describe('when issuable is not confidential', () => {
      beforeEach(() => {
        createComponent({ confidential: false });
      });

      it('does not render', () => {
        expect(findConfidentialityBadge().exists()).toBe(false);
      });
    });
  });

  describe('blocked badge', () => {
    describe('when issuable is blocked', () => {
      beforeEach(() => {
        createComponent({ blocked: true });
      });

      it('renders', () => {
        expect(findBlockedBadge().props('issuableType')).toBe('issue');
      });
    });

    describe('when issuable is not blocked', () => {
      beforeEach(() => {
        createComponent({ blocked: false });
      });

      it('does not render', () => {
        expect(findBlockedBadge().exists()).toBe(false);
      });
    });
  });

  describe('hidden badge', () => {
    describe('when issuable is hidden', () => {
      beforeEach(() => {
        createComponent({ isHidden: true });
      });

      it('renders', () => {
        expect(findHiddenBadge().exists()).toBe(true);
      });
    });

    describe('when issuable is not hidden', () => {
      beforeEach(() => {
        createComponent({ isHidden: false });
      });

      it('does not render', () => {
        expect(findHiddenBadge().exists()).toBe(false);
      });
    });
  });

  describe('imported badge', () => {
    describe('when issuable is imported', () => {
      beforeEach(() => {
        createComponent({ isImported: true });
      });

      it('renders', () => {
        expect(findImportedBadge().exists()).toBe(true);
      });
    });

    describe('when issuable is not imported', () => {
      beforeEach(() => {
        createComponent({ isImported: false });
      });

      it('does not render', () => {
        expect(findImportedBadge().exists()).toBe(false);
      });
    });
  });

  describe('work item type icon', () => {
    describe('when showWorkItemTypeIcon=true and work item type exists', () => {
      beforeEach(() => {
        createComponent({ showWorkItemTypeIcon: true, issuableType: 'issue' });
      });

      it('renders', () => {
        expect(findWorkItemTypeIcon().props()).toMatchObject({
          showText: true,
          workItemType: 'issue',
        });
      });
    });

    describe('when showWorkItemTypeIcon=false', () => {
      beforeEach(() => {
        createComponent({ showWorkItemTypeIcon: false });
      });

      it('does not render', () => {
        expect(findWorkItemTypeIcon().exists()).toBe(false);
      });
    });
  });

  describe('timeago tooltip', () => {
    it('renders', () => {
      createComponent();

      expect(findTimeAgoTooltip().props('time')).toBe('2020-06-29T13:52:56Z');
    });
  });

  describe('author', () => {
    it('renders link', () => {
      createComponent({ author: { ...mockIssuable.author, webUrl: `${TEST_HOST}/root` } });

      expect(findAuthorLink().text()).toContain('Administrator');
      expect(findAuthorLink().attributes()).toMatchObject({
        href: `${TEST_HOST}/root`,
        'data-user-id': '1',
      });
      expect(findAuthorLink().classes()).toContain('js-user-link');
    });

    describe('when author exists outside of GitLab', () => {
      it('renders external link icon', () => {
        createComponent({ author: { webUrl: 'https://example.com/test-user' } });

        expect(findExternalLinkIcon().props('ariaLabel')).toBe('external link');
      });

      it('does not set js-user-link class or data-user-id attribute', () => {
        createComponent({ author: { webUrl: 'https://example.com/test-user' } });

        expect(findAuthorLink().classes()).not.toContain('js-user-link');
        expect(findAuthorLink().attributes('data-user-id')).toBeUndefined();
      });
    });
  });

  describe('first contribution icon', () => {
    describe('when isFirstContribution=true', () => {
      beforeEach(() => {
        createComponent({ isFirstContribution: true });
      });

      it('renders', () => {
        expect(findFirstContributionIcon().props('ariaLabel')).toBe('1st contribution!');
      });
    });

    it('has tooltip', () => {
      createComponent({ isFirstContribution: true });

      expect(findComponentTooltip(findFirstContributionIcon())).toBeDefined();
      expect(findFirstContributionIcon().attributes('title')).toBe('1st contribution!');
    });

    describe('when isFirstContribution=false', () => {
      beforeEach(() => {
        createComponent({ isFirstContribution: false });
      });

      it('does not render', () => {
        expect(findFirstContributionIcon()).toBeUndefined();
      });
    });
  });

  describe('task status', () => {
    describe('when `taskCompletionStatus` prop is defined', () => {
      beforeEach(() => {
        createComponent();
      });

      it('renders task status text', () => {
        expect(wrapper.text()).toContain('0 of 5 checklist items completed');
      });
    });

    describe('when tasks count is 0', () => {
      beforeEach(() => {
        createComponent({ taskCompletionStatus: { count: 0, completedCount: 0 } });
      });

      it('does not render task status text', () => {
        expect(wrapper.text()).not.toContain('checklist item');
      });
    });
  });

  describe('sidebar toggle button', () => {
    beforeEach(() => {
      setHTMLFixture('<button class="js-toggle-right-sidebar-button">Collapse sidebar</button>');
      createComponent();
    });

    afterEach(() => {
      resetHTMLFixture();
    });

    it('renders', () => {
      expect(findToggleButton().props('icon')).toBe('chevron-double-lg-left');
      expect(findToggleButton().attributes('aria-label')).toBe('Expand sidebar');
    });

    describe('when clicked', () => {
      it('emits a "toggle" event', () => {
        findToggleButton().vm.$emit('click');

        expect(wrapper.emitted('toggle')).toEqual([[]]);
      });

      it('dispatches `click` event on sidebar toggle button', () => {
        const toggleSidebarButton = document.querySelector('.js-toggle-right-sidebar-button');
        const dispatchEvent = jest
          .spyOn(toggleSidebarButton, 'dispatchEvent')
          .mockImplementation(jest.fn);

        findToggleButton().vm.$emit('click');

        expect(dispatchEvent).toHaveBeenCalledWith(expect.objectContaining({ type: 'click' }));
      });
    });

    describe('when showSidebarToggle is false', () => {
      beforeEach(() => {
        createComponent({ showSidebarToggle: false });
      });

      it('does not render', () => {
        expect(findToggleButton().exists()).toBe(false);
      });
    });
  });

  describe('header actions', () => {
    it('renders slot', () => {
      createComponent();

      expect(wrapper.text()).toContain('Header actions slot');
    });
  });

  describe('ticket callout', () => {
    useFakeDate(2026, 0, 14); // 2026-01-14

    describe('when ticket type && logged in && before end date', () => {
      beforeEach(() => {
        window.gon = { ...window.gon, current_user_id: 1 };
        createComponent({ issuableType: TYPE_TICKET, showWorkItemTypeIcon: true });
      });

      it('renders', () => {
        expect(findPopover().text()).toBe(
          'Issues created from Service Desk are now Tickets. Filter by type "Ticket" to see only these items.',
        );
      });
    });

    describe('when another type', () => {
      beforeEach(() => {
        window.gon = { ...window.gon, current_user_id: 1 };
        createComponent({ issuableType: TYPE_ISSUE, showWorkItemTypeIcon: true });
      });

      it('does not render', () => {
        expect(findPopover().exists()).toBe(false);
      });
    });

    describe('when dismissal has been persisted in local storage', () => {
      beforeEach(() => {
        localStorage.setItem(TICKET_CALLOUT_DISMISSED_KEY, 'true');
        window.gon = { ...window.gon, current_user_id: 1 };
        createComponent({ issuableType: TYPE_TICKET, showWorkItemTypeIcon: true });
      });

      it('does not render', () => {
        expect(findPopover().exists()).toBe(false);
      });
    });

    describe('when not logged in', () => {
      beforeEach(() => {
        window.gon = { ...window.gon, current_user_id: undefined };
        createComponent({ issuableType: TYPE_TICKET, showWorkItemTypeIcon: true });
      });

      it('does not render', () => {
        expect(findPopover().exists()).toBe(false);
      });
    });

    describe('when date falls after end date', () => {
      useFakeDate(2026, 1, 19); // 2026-02-19

      it('does not render', () => {
        window.gon = { ...window.gon, current_user_id: 1 };
        createComponent({ issuableType: TYPE_TICKET, showWorkItemTypeIcon: true });

        expect(findPopover().exists()).toBe(false);
      });
    });
  });
});
