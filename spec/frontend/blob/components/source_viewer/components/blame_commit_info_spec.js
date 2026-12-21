import { GlLink, GlPopover } from '@gitlab/ui';
import { useFakeDate } from 'helpers/fake_date';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import BlameCommitInfo from '~/blob/components/source_viewer/components/blame_commit_info.vue';
import CommitPopover from '~/vue_shared/components/commit_popover.vue';
import TimeagoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import UserAvatarImage from '~/vue_shared/components/user_avatar/user_avatar_image.vue';

describe('BlameCommitInfo component', () => {
  let wrapper;

  const defaultCommit = {
    title: 'Commit title',
    message: 'Commit message',
    authoredDate: '2024-01-01',
    authorGravatar: 'https://gravatar.com/avatar',
    authorName: 'Test Author',
    webPath: '/commit/abc123',
    sha: 'abc123',
  };

  const defaultAuthor = {
    id: 'gid://gitlab/User/1',
    username: 'testuser',
    webPath: '/testuser',
    avatarUrl: 'https://example.com/avatar.png',
  };

  // Stubbed by name: the real component is EE-only and resolves to an empty
  // component in FOSS.
  const AgentSessionLinkStub = {
    name: 'AgentSessionLink',
    props: ['href', 'trackingProperty'],
    template: '<a :href="href"><slot></slot></a>',
  };
  const AgentSessionPopoverStub = {
    name: 'AgentSessionPopover',
    props: ['sessionUrls'],
    template: '<div></div>',
  };
  const CommitPopoverContentStub = {
    name: 'CommitPopoverContent',
    props: ['commit', 'projectPath', 'trackingLabel'],
    template: '<div></div>',
  };

  const createComponent = (
    props = {},
    { blameAgentSessions = true, commitAgentSessions = false, stubs = {} } = {},
  ) => {
    wrapper = shallowMountExtended(BlameCommitInfo, {
      propsData: {
        commit: defaultCommit,
        ...props,
      },
      provide: { glFeatures: { blameAgentSessions, commitAgentSessions } },
      stubs: {
        AgentSessionLink: AgentSessionLinkStub,
        AgentSessionPopover: AgentSessionPopoverStub,
        CommitPopoverContent: CommitPopoverContentStub,
        ...stubs,
      },
    });
  };

  const findTimeagoTooltip = () => wrapper.findComponent(TimeagoTooltip);
  const findUserAvatar = () => wrapper.findComponent(UserAvatarImage);
  const findCommitLink = () => wrapper.findByTestId('commit-message-link');
  const findPreviousBlameButton = () => wrapper.findByTestId('view-previous-blame-button');
  const findAuthorLink = () => wrapper.findByTestId('commit-author-link');
  const findCommitPopover = () => wrapper.findComponent(CommitPopover);
  const findAgentSessionLink = () => wrapper.findComponent(AgentSessionLinkStub);
  const findAgentSessionPopover = () => wrapper.findComponent(AgentSessionPopoverStub);
  const findAgentSessionsPopover = () => wrapper.findComponent(GlPopover);
  const findCommitPopoverContent = () => wrapper.findComponent(CommitPopoverContentStub);

  describe('commit information display', () => {
    beforeEach(() => createComponent());

    it('renders commit time', () => {
      expect(findTimeagoTooltip().props('time')).toBe(defaultCommit.authoredDate);
    });

    it('renders author avatar', () => {
      expect(findUserAvatar().props('imgSrc')).toBe(defaultCommit.authorGravatar);
    });

    it('renders commit link with correct href', () => {
      expect(findCommitLink().attributes('href')).toBe(defaultCommit.webPath);
    });
  });

  describe('commit time format', () => {
    useFakeDate(2026, 4, 30);

    const authoredDate = '2026-05-20T14:43:00Z';

    afterEach(() => {
      window.gon = {};
    });

    describe.each`
      timeDisplayRelative | expected
      ${true}             | ${'1 week ago'}
      ${false}            | ${'2026-05-20'}
    `('when time_display_relative is $timeDisplayRelative', ({ timeDisplayRelative, expected }) => {
      beforeEach(() => {
        window.gon = { time_display_relative: timeDisplayRelative };
        createComponent(
          { commit: { ...defaultCommit, authoredDate } },
          { stubs: { TimeagoTooltip } },
        );
      });

      it(`renders ${expected}`, () => {
        expect(findTimeagoTooltip().text()).toBe(expected);
      });
    });

    it('renders the raw value of an unparsable date with absolute dates', () => {
      window.gon = { time_display_relative: false };
      createComponent(
        { commit: { ...defaultCommit, authoredDate: 'not-a-date' } },
        { stubs: { TimeagoTooltip } },
      );

      expect(findTimeagoTooltip().text()).toBe('not-a-date');
    });
  });

  describe('author avatar popover', () => {
    describe('when author data is available', () => {
      beforeEach(() => {
        createComponent({ commit: { ...defaultCommit, author: defaultAuthor } });
      });

      it('wraps avatar in a link with js-user-link class', () => {
        expect(findAuthorLink().exists()).toBe(true);
        expect(findAuthorLink().classes()).toContain('js-user-link');
        expect(findAuthorLink().attributes('href')).toBe(defaultAuthor.webPath);
      });

      it('sets data-user-id attribute from GraphQL ID', () => {
        expect(findAuthorLink().attributes('data-user-id')).toBe('1');
      });

      it('sets data-username attribute', () => {
        expect(findAuthorLink().attributes('data-username')).toBe(defaultAuthor.username);
      });
    });

    describe('when author data is not available', () => {
      beforeEach(() => createComponent());

      it('renders avatar without link wrapper', () => {
        expect(findUserAvatar().exists()).toBe(true);
        expect(findAuthorLink().exists()).toBe(false);
      });
    });
  });

  describe('commit popover', () => {
    beforeEach(() => createComponent());

    it('renders commit popover', () => {
      expect(findCommitPopover().exists()).toBe(true);
    });

    it('passes commit data to popover', () => {
      expect(findCommitPopover().props('commit')).toEqual(defaultCommit);
    });
  });

  describe('commit title link', () => {
    // jsdom has no PointerEvent, and a plain Event lets the test set pointerType and detail.
    const dispatch = (type, props) => {
      const event = Object.assign(new Event(type, { bubbles: true, cancelable: true }), props);
      findCommitLink().element.dispatchEvent(event);
      return event;
    };

    const tap = () => {
      dispatch('pointerdown', { pointerType: 'touch' });
      return dispatch('click', { detail: 1 });
    };

    describe.each`
      popover                     | commitAgentSessions
      ${'commit popover'}         | ${false}
      ${'agent sessions popover'} | ${true}
    `('with the $popover', ({ commitAgentSessions }) => {
      beforeEach(() => {
        createComponent({}, { commitAgentSessions, stubs: { GlLink, CommitPopover } });
      });

      it('stays on the page on a touch tap', () => {
        expect(tap().defaultPrevented).toBe(true);
      });

      describe('when a tap has opened the popover', () => {
        beforeEach(() => {
          tap();
          wrapper.findComponent(GlPopover).vm.$emit('shown');
        });

        it('stays on the page on the next touch tap', () => {
          expect(tap().defaultPrevented).toBe(true);
        });
      });
    });

    describe('with other inputs', () => {
      beforeEach(() => createComponent({}, { stubs: { GlLink } }));

      it.each`
        description                                                         | pointerType | detail
        ${'navigates on a mouse click'}                                     | ${'mouse'}  | ${1}
        ${'navigates on a pen tap'}                                         | ${'pen'}    | ${1}
        ${'navigates on Enter or a screen reader activation after a touch'} | ${'touch'}  | ${0}
      `('$description', ({ pointerType, detail }) => {
        dispatch('pointerdown', { pointerType });

        expect(dispatch('click', { detail }).defaultPrevented).toBe(false);
      });

      it('navigates on a later click that has no pointerdown', () => {
        tap();

        expect(dispatch('click', { detail: 1 }).defaultPrevented).toBe(false);
      });
    });
  });

  describe('when the commitAgentSessions feature flag is enabled', () => {
    beforeEach(() => {
      createComponent({ projectPath: 'group/project' }, { commitAgentSessions: true });
    });

    it('opens the popover from the commit title', () => {
      expect(findAgentSessionsPopover().props('target')).toBe(findCommitLink().attributes('id'));
    });

    it('renders the commit, project path and tracking label in the popover', () => {
      expect(findCommitPopoverContent().props()).toEqual({
        commit: defaultCommit,
        projectPath: 'group/project',
        trackingLabel: 'blame',
      });
    });

    it('does not render the previous commit popover', () => {
      expect(findCommitPopover().exists()).toBe(false);
    });
  });

  describe('agent session link', () => {
    const sessionUrl = `${window.location.origin}/group/project/-/automate/agent-sessions/42`;

    const agentCommit = {
      ...defaultCommit,
      hasAgentSession: true,
      message: `Commit message\n\nDuo-Session: ${sessionUrl}`,
    };

    describe('when the commit was authored in an agent session', () => {
      beforeEach(() => createComponent({ commit: agentCommit }));

      it('renders the session icon with its details popover', () => {
        expect(findAgentSessionPopover().props('sessionUrls')).toEqual([sessionUrl]);
      });

      it('links to the session from the commit popover', () => {
        expect(findAgentSessionLink().props('href')).toBe(sessionUrl);
        expect(findAgentSessionLink().text()).toBe('View session');
      });

      it('tracks clicks on the commit popover link', () => {
        expect(findAgentSessionLink().props('trackingProperty')).toBe('commit_popover');
      });
    });

    describe('when the commit was not authored in an agent session', () => {
      beforeEach(() => createComponent());

      it('does not render the link or the popover', () => {
        expect(findAgentSessionLink().exists()).toBe(false);
        expect(findAgentSessionPopover().exists()).toBe(false);
      });
    });

    describe('when the commitAgentSessions feature flag is enabled', () => {
      beforeEach(() => createComponent({ commit: agentCommit }, { commitAgentSessions: true }));

      it('does not render the link or the popover', () => {
        expect(findAgentSessionLink().exists()).toBe(false);
        expect(findAgentSessionPopover().exists()).toBe(false);
      });
    });

    describe('when the blameAgentSessions feature flag is disabled', () => {
      beforeEach(() => createComponent({ commit: agentCommit }, { blameAgentSessions: false }));

      it('does not render the link or the popover', () => {
        expect(findAgentSessionLink().exists()).toBe(false);
        expect(findAgentSessionPopover().exists()).toBe(false);
      });
    });
  });

  describe('avatar fallbacks', () => {
    describe.each([
      ['authorGravatar', { authorGravatar: 'gravatar-url' }, 'gravatar-url'],
      ['avatarUrl', { avatarUrl: 'avatar-url' }, 'avatar-url'],
    ])('when %s is available', (_, commitOverrides, expectedUrl) => {
      beforeEach(() => {
        createComponent({ commit: { ...defaultCommit, authorGravatar: null, ...commitOverrides } });
      });

      it('uses it for the avatar', () => {
        expect(findUserAvatar().props('imgSrc')).toContain(expectedUrl);
      });
    });
  });

  describe('commit URL fallbacks', () => {
    describe.each([
      ['webPath', { webPath: '/web/path' }, '/web/path'],
      ['commitUrl', { webPath: null, commitUrl: '/commit/url' }, '/commit/url'],
    ])('when %s is available', (_, commitOverrides, expectedUrl) => {
      beforeEach(() => createComponent({ commit: { ...defaultCommit, ...commitOverrides } }));

      it('uses it for the commit link', () => {
        expect(findCommitLink().attributes('href')).toBe(expectedUrl);
      });
    });
  });

  describe('empty commit message styling', () => {
    describe('when commit has no message or title', () => {
      beforeEach(() => {
        createComponent({ commit: { ...defaultCommit, message: null, title: null } });
      });

      it('applies italic class', () => {
        expect(findCommitLink().classes()).toContain('gl-italic');
      });
    });

    describe('when commit has message', () => {
      beforeEach(() => createComponent());

      it('does not apply italic class', () => {
        expect(findCommitLink().classes()).not.toContain('gl-italic');
      });
    });
  });

  describe('previous blame button', () => {
    const previousBlamePath = '/gitlab/gitlab-org/gitlab/-/blob/parent123/old/file.js?blame=1';

    describe('when previousBlamePath is provided', () => {
      beforeEach(() => createComponent({ previousBlamePath }));

      it('is visible and uses the server-built path', () => {
        expect(findPreviousBlameButton().classes()).not.toContain('gl-invisible');
        expect(findPreviousBlameButton().attributes('href')).toBe(previousBlamePath);
      });
    });

    describe('when previousBlamePath is missing', () => {
      beforeEach(() => createComponent());

      it('is hidden', () => {
        expect(findPreviousBlameButton().classes()).toContain('gl-invisible');
      });
    });
  });
});
