import { GlAvatarLabeled, GlBadge, GlSkeletonLoader, GlIcon, GlPopover } from '@gitlab/ui';
import mrDiffCommentFixture from 'test_fixtures/merge_requests/diff_comment.html';
import { setHTMLFixture, resetHTMLFixture } from 'helpers/fixtures';
import { sprintf } from '~/locale';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import { AVAILABILITY_STATUS } from '~/set_status_modal/constants';
import UserPopover from '~/vue_shared/components/user_popover/user_popover.vue';
import UserStatusBubble from '~/vue_shared/components/user_status_bubble.vue';
import {
  I18N_USER_BLOCKED,
  I18N_USER_LEARN,
  I18N_USER_FOLLOW,
  I18N_ERROR_FOLLOW,
  I18N_USER_UNFOLLOW,
  I18N_ERROR_UNFOLLOW,
} from '~/vue_shared/components/user_popover/constants';
import axios from '~/lib/utils/axios_utils';
import { createAlert } from '~/alert';
import { followUser, unfollowUser } from '~/api/user_api';
import { mockTracking } from 'helpers/tracking_helper';

jest.mock('~/alert');
jest.mock('~/api/user_api', () => ({
  followUser: jest.fn(),
  unfollowUser: jest.fn(),
}));

const DEFAULT_PROPS = {
  user: {
    id: 1,
    username: 'root',
    name: 'Administrator',
    email: null,
    location: 'Vienna',
    localTime: '2:30 PM',
    webUrl: '/root',
    bot: false,
    bioHtml: null,
    workInformation: null,
    status: null,
    pronouns: 'they/them',
    isFollowed: false,
    loaded: true,
  },
};

describe('User Popover Component', () => {
  let wrapper;

  beforeEach(() => {
    setHTMLFixture(mrDiffCommentFixture);
    gon.features = {};
  });

  afterEach(() => {
    resetHTMLFixture();
  });

  const findLabeledAvatar = () => wrapper.findComponent(GlAvatarLabeled);
  const findUserStatus = () => wrapper.findByTestId('user-popover-status');
  const findTarget = () => document.querySelector('.js-user-link');
  const findSecurityBotDocsLink = () => wrapper.findByTestId('user-popover-bot-docs-link');
  const findUserLocalTime = () => wrapper.findByTestId('user-popover-local-time');
  const findToggleFollowButton = () => wrapper.findComponentByTestId('toggle-follow-button');

  const itTracksToggleFollowButtonClick = (expectedLabel) => {
    it('tracks click', async () => {
      const trackingSpy = mockTracking(undefined, wrapper.element, jest.spyOn);

      await findToggleFollowButton().trigger('click');

      expect(trackingSpy).toHaveBeenCalledWith(undefined, 'click_button', {
        label: expectedLabel,
      });
    });
  };

  const createWrapper = (props = {}, target = findTarget()) => {
    wrapper = mountExtended(UserPopover, {
      propsData: {
        ...DEFAULT_PROPS,
        target,
        ...props,
      },
    });
  };

  describe('when user is loading', () => {
    beforeEach(() => {
      createWrapper({
        user: {
          name: null,
          username: null,
          location: null,
          bioHtml: null,
          workInformation: null,
          status: null,
          loaded: false,
        },
      });
    });

    it('displays skeleton loader', () => {
      expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(true);
    });
  });

  describe('basic data', () => {
    it('should show basic fields', () => {
      createWrapper();

      expect(wrapper.text()).toContain(DEFAULT_PROPS.user.name);
      expect(wrapper.text()).toContain(DEFAULT_PROPS.user.username);
    });

    it('shows icon for location', () => {
      createWrapper();
      const iconEl = wrapper.findComponent(GlIcon);

      expect(iconEl.props('name')).toEqual('location');
    });

    it("should not show a link to bot's documentation", () => {
      createWrapper();
      const securityBotDocsLink = findSecurityBotDocsLink();
      expect(securityBotDocsLink.exists()).toBe(false);
    });
  });

  describe('job data', () => {
    const findWorkInformation = () => wrapper.findComponent({ ref: 'workInformation' });
    const findBio = () => wrapper.findComponent({ ref: 'bio' });
    const findEmail = () => wrapper.findComponent({ ref: 'email' });
    const bioHtml = 'My <em>super</em> interesting bio';
    const email = 'my@email.com';

    it('should show email', () => {
      const user = { ...DEFAULT_PROPS.user, email };

      createWrapper({ user });

      expect(findEmail().text()).toBe(email);
    });

    it('should show only bio if work information is not available', () => {
      const user = { ...DEFAULT_PROPS.user, bioHtml };

      createWrapper({ user });

      expect(findBio().text()).toBe('My super interesting bio');
      expect(findWorkInformation().exists()).toBe(false);
    });

    describe('when work information is available', () => {
      beforeEach(() => {
        const user = {
          ...DEFAULT_PROPS.user,
          workInformation: 'Frontend Engineer at GitLab',
        };

        createWrapper({ user });
      });

      it('should show work information', () => {
        expect(findWorkInformation().text()).toBe('Frontend Engineer at GitLab');
      });
    });

    it('should display bio and work information in separate lines', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        bioHtml,
        workInformation: 'Frontend Engineer at GitLab',
      };

      createWrapper({ user });

      expect(findBio().text()).toBe('My super interesting bio');
      expect(findWorkInformation().text()).toBe('Frontend Engineer at GitLab');
    });

    it('should render the bio HTML', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        bioHtml: '<strong>bold</strong> bio',
      };

      createWrapper({ user });

      expect(findBio().find('strong').text()).toBe('bold');
      expect(findBio().text()).toBe('bold bio');
    });

    it('should sanitize the bio HTML #security', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        bioHtml: 'hello <script>alert(1)</script>',
      };

      createWrapper({ user });

      expect(findBio().find('script').exists()).toBe(false);
      expect(findBio().text()).toBe('hello');
    });

    it('does not show an icon for bio', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        bioHtml,
      };

      createWrapper({ user });

      expect(
        wrapper.findAllComponents(GlIcon).filter((icon) => icon.props('name') === 'profile'),
      ).toHaveLength(0);
    });

    it('shows icon for work information', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        workInformation: 'GitLab',
      };

      createWrapper({ user });

      expect(
        wrapper.findAllComponents(GlIcon).filter((icon) => icon.props('name') === 'work'),
      ).toHaveLength(1);
    });
  });

  describe('local time', () => {
    describe('when the local time is available', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('should show local time', () => {
        expect(findUserLocalTime().exists()).toBe(true);
      });
    });

    describe('when the local time is not available', () => {
      beforeEach(() => {
        const user = {
          ...DEFAULT_PROPS.user,
          localTime: null,
        };

        createWrapper({ user });
      });

      it('should not show local time', () => {
        expect(findUserLocalTime().exists()).toBe(false);
      });
    });
  });

  describe('status data', () => {
    it('should show only message', () => {
      const user = { ...DEFAULT_PROPS.user, status: { message_html: 'Hello World' } };

      createWrapper({ user });

      expect(findUserStatus().exists()).toBe(true);
      expect(findUserStatus().text()).toBe('Hello World');
      expect(findUserStatus().find('gl-emoji').exists()).toBe(false);
    });

    it('renders the status in a status bubble', () => {
      const user = { ...DEFAULT_PROPS.user, status: { message_html: 'Hello World' } };

      createWrapper({ user });

      expect(wrapper.findComponent(UserStatusBubble).element).toBe(findUserStatus().element);
    });

    it('renders a short status next to the avatar', () => {
      const user = { ...DEFAULT_PROPS.user, status: { message_html: 'Back at 2' } };

      createWrapper({ user });

      expect(findLabeledAvatar().findComponent(UserStatusBubble).exists()).toBe(true);
    });

    it('renders a long status below the avatar', () => {
      const message = 'Travelling to the team offsite until Thursday, replies will be slow';
      const user = { ...DEFAULT_PROPS.user, status: { message_html: `<p>${message}</p>` } };

      createWrapper({ user });

      expect(findUserStatus().text()).toBe(message);
      expect(findLabeledAvatar().findComponent(UserStatusBubble).exists()).toBe(false);
    });

    describe.each`
      language      | message
      ${'Japanese'} | ${'木曜日までオフサイトで出張中です。返信が遅れます'}
      ${'Chinese'}  | ${'周四前在外地参加团队活动，回复会比较慢。如有急事请在团队频道联系我'}
      ${'Korean'}   | ${'오늘은 외부 워크숍에 참석 중이라 답장이 늦을 수 있습니다'}
    `('when the status is in $language', ({ message }) => {
      beforeEach(() => {
        const user = { ...DEFAULT_PROPS.user, status: { message_html: message } };

        createWrapper({ user });
      });

      it('renders the status below the avatar, counting wide characters twice', () => {
        expect(findLabeledAvatar().findComponent(UserStatusBubble).exists()).toBe(false);
      });
    });

    it('should show message and emoji', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        status: { emoji: 'basketball_player', message_html: 'Hello World' },
      };

      createWrapper({ user });

      expect(findUserStatus().exists()).toBe(true);
      expect(findUserStatus().text()).toContain('Hello World');
      expect(findUserStatus().html()).toContain('<gl-emoji data-name="basketball_player"');
    });

    it('should show only emoji', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        status: { emoji: 'basketball_player' },
      };

      createWrapper({ user });

      expect(findUserStatus().exists()).toBe(true);
      expect(findUserStatus().html()).toContain('<gl-emoji data-name="basketball_player"');
    });

    describe('when status is null', () => {
      beforeEach(() => {
        const user = { ...DEFAULT_PROPS.user, status: null };

        createWrapper({ user });
      });

      it('hides the div', () => {
        expect(findUserStatus().exists()).toBe(false);
      });
    });

    describe('when status is empty', () => {
      beforeEach(() => {
        const user = { ...DEFAULT_PROPS.user, status: { emoji: '', message_html: '' } };

        createWrapper({ user });
      });

      it('hides the div', () => {
        expect(findUserStatus().exists()).toBe(false);
      });
    });

    it('should show the busy status if user set to busy', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        status: { availability: AVAILABILITY_STATUS.BUSY },
      };

      createWrapper({ user });

      const busyBadge = wrapper.findComponent(GlBadge);

      expect(busyBadge.text()).toBe('Busy');
      expect(busyBadge.props('variant')).toBe('warning');
    });

    it('shows the busy badge over the avatar instead of inline with the name', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        status: { availability: AVAILABILITY_STATUS.BUSY },
      };

      createWrapper({ user });

      expect(wrapper.findByTestId('user-popover-busy-badge').exists()).toBe(true);
      // The badge overlays the avatar as a sibling of the avatar block; it no
      // longer renders inside the name row (matches the profile page header).
      expect(findLabeledAvatar().findComponent(GlBadge).exists()).toBe(false);
    });

    it('should hide the busy status for any other status', () => {
      const user = {
        ...DEFAULT_PROPS.user,
        status: { availability: AVAILABILITY_STATUS.NOT_SET },
      };

      createWrapper({ user });

      expect(wrapper.findByText('Busy').exists()).toBe(false);
    });

    describe('when the user has pronouns', () => {
      beforeEach(() => {
        createWrapper();
      });

      it('shows pronouns', () => {
        expect(wrapper.findByText('(they/them)').exists()).toBe(true);
      });
    });

    describe.each`
      pronouns
      ${undefined}
      ${null}
      ${''}
      ${'   '}
    `('when pronouns are set to $pronouns', ({ pronouns }) => {
      beforeEach(() => {
        const user = {
          ...DEFAULT_PROPS.user,
          pronouns,
        };

        createWrapper({ user });
      });

      it('does not render pronouns', () => {
        expect(wrapper.findByTestId('user-popover-pronouns').exists()).toBe(false);
      });
    });
  });

  describe('bot user', () => {
    const SECURITY_BOT_USER = {
      ...DEFAULT_PROPS.user,
      name: 'GitLab Security Bot',
      username: 'GitLab-Security-Bot',
      websiteUrl: '/security/bot/docs',
      bot: true,
    };

    it("shows a link to the bot's documentation", () => {
      createWrapper({ user: SECURITY_BOT_USER });
      const securityBotDocsLink = findSecurityBotDocsLink();
      expect(securityBotDocsLink.exists()).toBe(true);
      expect(securityBotDocsLink.attributes('href')).toBe(SECURITY_BOT_USER.websiteUrl);
      expect(securityBotDocsLink.text()).toBe(
        sprintf(I18N_USER_LEARN, { name: SECURITY_BOT_USER.name }),
      );
    });

    it("does not show a link to the bot's documentation if there is no website_url", () => {
      createWrapper({ user: { ...SECURITY_BOT_USER, websiteUrl: null } });
      const securityBotDocsLink = findSecurityBotDocsLink();
      expect(securityBotDocsLink.exists()).toBe(false);
    });

    it("doesn't escape user's name", () => {
      const name = '%<>\';"';
      createWrapper({ user: { ...SECURITY_BOT_USER, name } });
      const securityBotDocsLink = findSecurityBotDocsLink();
      expect(securityBotDocsLink.text()).toBe(sprintf(I18N_USER_LEARN, { name }, false));
    });

    it('does not display local time', () => {
      createWrapper({ user: SECURITY_BOT_USER });

      expect(findUserLocalTime().exists()).toBe(false);
    });
  });

  describe("when current user doesn't follow the user", () => {
    beforeEach(() => createWrapper());

    it('renders the Follow button with the correct variant', () => {
      expect(findToggleFollowButton().text()).toBe(I18N_USER_FOLLOW);
      expect(findToggleFollowButton().props('variant')).toBe('confirm');
    });

    describe('clicking the follow button', () => {
      it('follows the user', async () => {
        followUser.mockResolvedValue({});

        await findToggleFollowButton().trigger('click');

        expect(findToggleFollowButton().props('loading')).toBe(true);

        await axios.waitForAll();

        expect(wrapper.emitted().follow).toHaveLength(1);
        expect(wrapper.emitted().unfollow).toBeUndefined();
      });

      itTracksToggleFollowButtonClick('follow_from_user_popover');

      describe('on a failed request', () => {
        describe('api send error message', () => {
          const mockedMessage = sprintf(I18N_ERROR_UNFOLLOW, { limit: 300 });
          const apiResponse = { response: { data: { message: mockedMessage } } };

          beforeEach(() => {
            followUser.mockRejectedValue(apiResponse);
            findToggleFollowButton().trigger('click');
          });

          it('show an error message from api response', async () => {
            await axios.waitForAll();

            expect(createAlert).toHaveBeenCalledWith({
              message: mockedMessage,
              error: apiResponse,
              captureError: true,
            });
          });
        });

        describe('api did not send error message', () => {
          beforeEach(() => {
            followUser.mockRejectedValue({});

            findToggleFollowButton().trigger('click');
          });

          it('shows an error message', async () => {
            await axios.waitForAll();

            expect(createAlert).toHaveBeenCalledWith({
              message: I18N_ERROR_FOLLOW,
              error: {},
              captureError: true,
            });
          });

          it('emits no events', async () => {
            await axios.waitForAll();

            expect(wrapper.emitted().follow).toBeUndefined();
            expect(wrapper.emitted().unfollow).toBeUndefined();
          });
        });
      });
    });
  });

  describe('when current user follows the user', () => {
    beforeEach(() => createWrapper({ user: { ...DEFAULT_PROPS.user, isFollowed: true } }));

    it('renders the Unfollow button with the correct variant', () => {
      expect(findToggleFollowButton().text()).toBe(I18N_USER_UNFOLLOW);
      expect(findToggleFollowButton().props('variant')).toBe('default');
    });

    describe('clicking the unfollow button', () => {
      it('unfollows the user', async () => {
        unfollowUser.mockResolvedValue({});

        findToggleFollowButton().trigger('click');

        await axios.waitForAll();

        expect(wrapper.emitted().follow).toBe(undefined);
        expect(wrapper.emitted().unfollow).toHaveLength(1);
      });

      itTracksToggleFollowButtonClick('unfollow_from_user_popover');

      describe('when an error occurs', () => {
        beforeEach(async () => {
          unfollowUser.mockRejectedValue({});

          findToggleFollowButton().trigger('click');

          await axios.waitForAll();
        });

        it('shows an error message', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: I18N_ERROR_UNFOLLOW,
            error: {},
            captureError: true,
          });
        });

        it('emits no events', () => {
          expect(wrapper.emitted().follow).toBeUndefined();
          expect(wrapper.emitted().unfollow).toBeUndefined();
        });
      });
    });
  });

  describe('when the current user is the user', () => {
    beforeEach(() => {
      gon.current_username = DEFAULT_PROPS.user.username;
      createWrapper();
    });

    it("doesn't render the toggle follow button", () => {
      expect(findToggleFollowButton().exists()).toBe(false);
    });
  });

  describe('when the user is blocked', () => {
    const bioHtml = 'My <em>super</em> interesting bio';
    const status = 'My status';
    beforeEach(() =>
      createWrapper({
        user: {
          ...DEFAULT_PROPS.user,
          state: 'blocked',
          bioHtml,
          status: { message_html: status },
        },
      }),
    );

    it('renders warning', () => {
      expect(wrapper.text()).toContain(I18N_USER_BLOCKED);
    });

    it("doesn't show other information", () => {
      expect(wrapper.text()).not.toContain('My super interesting bio');
      expect(wrapper.text()).not.toContain(status);
    });

    it("doesn't show a long status", () => {
      const longStatus = 'Travelling to the team offsite until Thursday, replies will be slow';

      createWrapper({
        user: { ...DEFAULT_PROPS.user, state: 'blocked', status: { message_html: longStatus } },
      });

      expect(findUserStatus().exists()).toBe(false);
    });
  });

  describe('when API does not support `isFollowed`', () => {
    beforeEach(() => {
      const user = {
        ...DEFAULT_PROPS.user,
        isFollowed: undefined,
      };

      createWrapper({ user });
    });

    it('does not render the toggle follow button', () => {
      expect(findToggleFollowButton().exists()).toBe(false);
    });
  });

  describe('when current user is assignee/reviewer in a Merge Request', () => {
    const { id, username, webUrl } = DEFAULT_PROPS.user;
    let target;

    beforeEach(() => {
      target = document.createElement('a');
      target.setAttribute('href', webUrl);
      target.classList.add('js-user-link');
      target.dataset.currentUserId = id;
      target.dataset.currentUsername = username;
    });

    describe('when user unable to merge', () => {
      beforeEach(() => {
        target.dataset.cannotMerge = 'true';

        createWrapper({}, target);
      });

      it('renders popover with warning', () => {
        const cannotMergeWarning = wrapper.findByTestId('cannot-merge');

        expect(cannotMergeWarning.exists()).toBe(true);
        expect(cannotMergeWarning.text()).toContain('Cannot merge');
        expect(cannotMergeWarning.findComponent(GlIcon).props('name')).toBe('warning-solid');
      });
    });

    describe('when user is able to merge', () => {
      beforeEach(() => {
        createWrapper({}, target);
      });

      it('renders popover without any warning', () => {
        const cannotMergeWarning = wrapper.findByTestId('cannot-merge');

        expect(cannotMergeWarning.exists()).toBe(false);
      });
    });
  });

  describe('when the target has a recommendation reason', () => {
    let target;

    beforeEach(() => {
      target = document.createElement('a');
      target.classList.add('js-user-link');
      target.dataset.recommendationReason = 'Owns the changed files.';
    });

    const findRecommendationReason = () =>
      wrapper.findByTestId('user-popover-recommendation-reason');

    const findReasonIcon = () => findRecommendationReason().findComponent(GlIcon);

    it('renders the reason with the status-active icon', () => {
      createWrapper({}, target);

      expect(findRecommendationReason().exists()).toBe(true);
      expect(findRecommendationReason().text()).toBe('Owns the changed files.');
      expect(findReasonIcon().props('name')).toBe('status-active');
    });

    describe('when the user is available', () => {
      beforeEach(() => {
        createWrapper(
          {
            user: { ...DEFAULT_PROPS.user, status: { availability: AVAILABILITY_STATUS.NOT_SET } },
          },
          target,
        );
      });

      it('applies the info accent class', () => {
        expect(wrapper.findComponent(GlPopover).props('cssClasses')).toContain(
          'user-popover-recommendation',
        );
      });
    });

    describe('when the user is busy', () => {
      beforeEach(() => {
        createWrapper(
          { user: { ...DEFAULT_PROPS.user, status: { availability: AVAILABILITY_STATUS.BUSY } } },
          target,
        );
      });

      it('applies the subtle accent class', () => {
        expect(wrapper.findComponent(GlPopover).props('cssClasses')).toContain(
          'user-popover-recommendation-busy',
        );
      });
    });

    it('uses the status-active icon in info variant for an available user', () => {
      createWrapper(
        { user: { ...DEFAULT_PROPS.user, status: { availability: AVAILABILITY_STATUS.NOT_SET } } },
        target,
      );

      expect(findReasonIcon().props('name')).toBe('status-active');
      expect(findReasonIcon().props('variant')).toBe('info');
    });

    it('uses the status-waiting icon in subtle variant for a busy user', () => {
      createWrapper(
        { user: { ...DEFAULT_PROPS.user, status: { availability: AVAILABILITY_STATUS.BUSY } } },
        target,
      );

      expect(findReasonIcon().props('name')).toBe('status-waiting');
      expect(findReasonIcon().props('variant')).toBe('subtle');
    });

    describe('when the user cannot merge', () => {
      beforeEach(() => {
        target.dataset.cannotMerge = 'true';

        createWrapper({}, target);
      });

      it('does not apply the recommendation accent', () => {
        const cssClasses = wrapper.findComponent(GlPopover).props('cssClasses');
        expect(cssClasses).toContain('user-popover-cannot-merge');
        expect(cssClasses).not.toContain('user-popover-recommendation');
        expect(cssClasses).not.toContain('user-popover-recommendation-busy');
      });
    });
  });

  describe('when the target has no recommendation reason', () => {
    beforeEach(() => {
      const target = document.createElement('a');
      target.classList.add('js-user-link');

      createWrapper({}, target);
    });

    it('does not render the reason', () => {
      expect(wrapper.findByTestId('user-popover-recommendation-reason').exists()).toBe(false);
    });
  });
});
