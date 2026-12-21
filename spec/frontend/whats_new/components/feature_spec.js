import timezoneMock from 'timezone-mock';
import { GlDrawer, GlButton } from '@gitlab/ui';
import { nextTick } from 'vue';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import Feature from '~/whats_new/components/feature.vue';
import { DOCS_URL } from '~/constants';
import { mockTracking, unmockTracking, triggerEvent } from 'helpers/tracking_helper';

describe("What's new single feature", () => {
  /** @type {import("@vue/test-utils").Wrapper} */
  let wrapper;
  let trackingSpy;

  const exampleFeature = {
    name: 'Compliance pipeline configurations',
    description:
      '<p data-testid="body-content">We are thrilled to announce that it is now possible to define enforceable pipelines that will run for any project assigned a corresponding <a href="https://en.wikipedia.org/wiki/Compliance_(psychology)" target="_blank" rel="noopener noreferrer" onload="alert(xss)">compliance</a> framework.</p>',
    stage: 'Manage',
    'self-managed': true,
    'gitlab-com': true,
    available_in: ['Ultimate'],
    documentation_link: `${DOCS_URL}/user/project/settings/#compliance-pipeline-configuration`,
    image_url: 'https://img.youtube.com/vi/upLJ_equomw/hqdefault.jpg',
    published_at: '2021-04-22',
    release: '13.11',
  };

  const findFeatureNameLink = () => wrapper.findByTestId('whats-new-item-link');
  const findReleaseHeading = () => wrapper.findByTestId('whats-new-release-heading');
  const findReleaseDate = () => wrapper.findByTestId('release-date');
  const findBodyAnchor = () => wrapper.findByTestId('body-content').find('a');
  const findImageLink = () => wrapper.findByTestId('whats-new-image-link');
  const findTruncatedDescription = () => wrapper.findByTestId('feature-description');
  const findDrawerToggle = () => wrapper.findByTestId('whats-new-article-toggle');
  const findDrawerBackButton = () => wrapper.findByTestId('whats-new-article-close');
  const findDrawerCloseButton = () => wrapper.find('[aria-label="Close drawer"]');
  const findUnreadArticleIcon = () => wrapper.findByTestId('unread-article-icon');
  const findMarkAllAsReadButton = () => wrapper.findByTestId('whats-new-mark-all-as-read');
  const findMarkAllAsReadGlButton = () =>
    wrapper
      .findAllComponents(GlButton)
      .wrappers.find((button) => button.attributes('data-testid') === 'whats-new-mark-all-as-read');

  const createWrapper = ({
    feature,
    showUnread = false,
    showMarkAllAsRead = false,
    markingAllAsRead = false,
  } = {}) => {
    wrapper = shallowMountExtended(Feature, {
      propsData: { feature, showUnread, showMarkAllAsRead, markingAllAsRead },
      stubs: { GlDrawer, GlButton },
    });
  };

  describe('with article drawer', () => {
    beforeEach(() => {
      createWrapper({ feature: exampleFeature });
      findDrawerToggle().trigger('click');
    });

    afterEach(() => {
      if (trackingSpy) {
        unmockTracking();
        trackingSpy = null;
      }
    });

    it('renders the date', () => {
      expect(findReleaseDate().text()).toBe('Apr 22, 2021');
    });

    it('renders image link', () => {
      expect(findImageLink().exists()).toBe(true);
      expect(findImageLink().find('div').attributes('style')).toBe(
        `background-image: url(${exampleFeature.image_url});`,
      );
    });

    describe('when published_at is null', () => {
      it('does not render the date', () => {
        createWrapper({ feature: { ...exampleFeature, published_at: null } });

        findDrawerToggle().trigger('click');

        expect(findReleaseDate().exists()).toBe(false);
      });
    });

    describe('when the user is in a time zone West of UTC', () => {
      beforeEach(() => {
        timezoneMock.register('US/Pacific');
      });

      afterEach(() => {
        timezoneMock.unregister();
      });

      it('renders the date', () => {
        expect(findReleaseDate().text()).toBe('Apr 22, 2021');
      });
    });

    describe('when image_url is null', () => {
      it('does not render image link', () => {
        createWrapper({ feature: { ...exampleFeature, image_url: null } });

        findDrawerToggle().trigger('click');

        expect(findImageLink().exists()).toBe(false);
      });
    });

    it('safe-html config allows target attribute on elements', () => {
      expect(findBodyAnchor().attributes()).toEqual({
        href: expect.any(String),
        rel: 'noopener noreferrer',
        target: '_blank',
      });
    });

    describe('when feature item is clicked', () => {
      beforeEach(() => {
        trackingSpy = mockTracking('_category_', wrapper.element, jest.spyOn);

        triggerEvent(findFeatureNameLink().element);
      });

      it('send an event', () => {
        expect(trackingSpy.mock.calls[0]).toMatchObject([
          '_category_',
          'click_whats_new_item',
          {
            label: 'Compliance pipeline configurations',
            property: `${DOCS_URL}/user/project/settings/#compliance-pipeline-configuration`,
          },
        ]);
      });
    });

    describe('when the back button in the header is clicked', () => {
      beforeEach(async () => {
        await nextTick();

        findDrawerBackButton().trigger('click');

        await nextTick();
      });

      it('closes the drawer', () => {
        expect(findImageLink().exists()).toBe(false);
      });
    });
  });

  describe('when the item to render is release heading', () => {
    it('renders the first major release correctly', () => {
      createWrapper({ feature: { releaseHeading: true, release: 18 } });

      expect(findReleaseHeading().text()).toBe('18.0 release');
      expect(findReleaseHeading().element.tagName).toBe('H4');
    });

    it('renders other release correctly', () => {
      createWrapper({ feature: { releaseHeading: true, release: 18.11 } });

      expect(findReleaseHeading().text()).toBe('18.11 release');
      expect(findReleaseHeading().element.tagName).toBe('H4');
    });

    describe('when no release is provided', () => {
      beforeEach(() => {
        createWrapper({ feature: { releaseHeading: true, release: undefined } });
      });

      it('renders "Other updates"', () => {
        expect(findReleaseHeading().text()).toBe('Other updates');
        expect(findReleaseHeading().element.tagName).toBe('H4');
      });
    });

    it('preserves trailing zeros in release number', () => {
      createWrapper({ feature: { releaseHeading: true, release: '17.10' } });
      expect(findReleaseHeading().text()).toBe('17.10 release');
      expect(findReleaseHeading().element.tagName).toBe('H4');
    });

    describe('when showMarkAllAsRead is false', () => {
      beforeEach(() => {
        createWrapper({ feature: { releaseHeading: true, release: 18 } });
      });

      it('does not render the mark all as read button', () => {
        expect(findMarkAllAsReadButton().exists()).toBe(false);
      });
    });

    describe('when showMarkAllAsRead is true', () => {
      beforeEach(() => {
        createWrapper({ feature: { releaseHeading: true, release: 18 }, showMarkAllAsRead: true });
      });

      it('renders the mark all as read button outside the heading', () => {
        expect(findMarkAllAsReadButton().text()).toBe('Mark all as read');
        expect(findMarkAllAsReadGlButton().props('loading')).toBe(false);
        expect(findReleaseHeading().text()).toBe('18.0 release');
      });

      describe('when clicked', () => {
        beforeEach(() => {
          findMarkAllAsReadButton().trigger('click');
        });

        it('emits mark-all-as-read', () => {
          expect(wrapper.emitted('mark-all-as-read')).toHaveLength(1);
        });
      });
    });

    describe('when marking all as read is in progress', () => {
      beforeEach(() => {
        createWrapper({
          feature: { releaseHeading: true, release: 18 },
          showMarkAllAsRead: true,
          markingAllAsRead: true,
        });
      });

      it('shows the mark all as read button as loading', () => {
        expect(findMarkAllAsReadGlButton().props('loading')).toBe(true);
      });
    });
  });

  describe('when the item is an article and showMarkAllAsRead is true', () => {
    beforeEach(() => {
      createWrapper({ feature: exampleFeature, showMarkAllAsRead: true });
    });

    it('does not render the mark all as read button', () => {
      expect(findMarkAllAsReadButton().exists()).toBe(false);
    });
  });

  it('renders the drawer toggle only initially', () => {
    createWrapper({ feature: exampleFeature });

    expect(findDrawerToggle().text()).toContain('Compliance pipeline configurations');
    expect(findTruncatedDescription().exists()).toBe(true);
    expect(findImageLink().exists()).toBe(false);
  });

  describe('with showUnread', () => {
    describe('when showUnread is false', () => {
      beforeEach(() => {
        createWrapper({ feature: exampleFeature });
      });

      it('does not render the unread icon', () => {
        expect(findUnreadArticleIcon().exists()).toBe(false);
      });

      describe('when the drawer toggle is clicked', () => {
        beforeEach(() => {
          findDrawerToggle().trigger('click');
        });

        it('does not emit mark-article-as-read event', () => {
          expect(wrapper.emitted('mark-article-as-read')).toBeUndefined();
        });
      });
    });

    describe('when showUnread is true', () => {
      beforeEach(() => {
        createWrapper({ feature: exampleFeature, showUnread: true });
      });

      it('renders the unread icon', () => {
        expect(findUnreadArticleIcon().exists()).toBe(true);
      });

      describe('when the drawer toggle is clicked', () => {
        beforeEach(() => {
          findDrawerToggle().trigger('click');
        });

        it('emits mark-article-as-read event', () => {
          expect(wrapper.emitted('mark-article-as-read')).toHaveLength(1);
        });
      });
    });
  });

  describe('when the drawer is closed', () => {
    beforeEach(async () => {
      createWrapper({ feature: exampleFeature });

      findDrawerToggle().trigger('click');

      await nextTick();

      findDrawerCloseButton().trigger('click');

      await nextTick();
    });

    it('emits close-drawer event', () => {
      expect(wrapper.emitted('close-drawer')).toHaveLength(1);
    });
  });
});
