import { mountExtended } from 'helpers/vue_test_utils_helper';
import TimeAgoTooltip from '~/vue_shared/components/time_ago_tooltip.vue';
import WikiHistoryList from '~/wikis/components/wiki_history_list.vue';

const versions = [
  {
    sha: 'abc123',
    authorName: 'Ada Lovelace',
    message: 'Update setup steps',
    authoredDate: '2026-11-30T10:00:00Z',
  },
  {
    sha: 'def456',
    authorName: 'Grace Hopper',
    message: 'Create setup page',
    authoredDate: '2026-11-29T10:00:00Z',
  },
];

describe('WikiHistoryList', () => {
  let wrapper;

  const createComponent = ({ offset = 0, attachTo, viewedVersionId } = {}) => {
    wrapper = mountExtended(WikiHistoryList, {
      attachTo,
      propsData: { versions, totalCount: 25, offset },
      provide: {
        pagePath: '/group/project/-/wikis/docs/setup',
        diffPath: '/group/project/-/wikis/docs/setup/diff',
        viewedVersionId,
      },
    });
  };

  const findList = () => wrapper.findByTestId('wiki-history-list');
  const findItems = () => wrapper.findAllByTestId('wiki-history-list-item');
  const findVersionLinks = () => wrapper.findAllByTestId('wiki-history-version-link');
  const findOverlays = () => wrapper.findAllByTestId('wiki-history-list-item-overlay');
  const findMeta = () => wrapper.findAllByTestId('wiki-history-version-meta');
  const findDiffLinks = () => wrapper.findAllComponentsByTestId('wiki-history-diff-link');
  const findCurrentBadges = () => wrapper.findAllComponentsByTestId('wiki-history-current-badge');

  describe('on the first page', () => {
    beforeEach(() => {
      createComponent();
    });

    it('names the list for assistive technology', () => {
      expect(findList().element.tagName).toBe('UL');
      expect(findList().attributes()).toMatchObject({ 'aria-label': 'Versions', tabindex: '-1' });
    });

    it('renders a row for each version', () => {
      expect(findItems()).toHaveLength(2);
    });

    it('links each commit message to the page at that version', () => {
      expect(findVersionLinks().at(0).text()).toBe('Update setup steps');
      expect(findVersionLinks().at(0).attributes('href')).toBe(
        '/group/project/-/wikis/docs/setup?version_id=abc123&version_number=25',
      );
    });

    it('makes the whole row open the version without a second tab stop', () => {
      expect(findOverlays().at(0).attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup?version_id=abc123&version_number=25',
        tabindex: '-1',
        'aria-hidden': 'true',
      });
    });

    it('numbers the versions down from the total count and shows the author', () => {
      expect(findMeta().at(0).text()).toContain('v25 · Ada Lovelace authored');
      expect(findMeta().at(1).text()).toContain('v24 · Grace Hopper authored');
    });

    it('renders the time each version was authored', () => {
      expect(
        wrapper.findAllComponents(TimeAgoTooltip).wrappers.map((time) => time.props('time')),
      ).toEqual(['2026-11-30T10:00:00Z', '2026-11-29T10:00:00Z']);
    });

    it('marks only the latest version as current', () => {
      expect(findCurrentBadges()).toHaveLength(1);
      expect(findCurrentBadges().at(0).props('variant')).toBe('info');
      expect(findItems().at(0).text()).toContain('Current');
    });

    it('does not mark a version as viewed', () => {
      expect(wrapper.find('[aria-current]').exists()).toBe(false);
      expect(findItems().at(0).classes()).toContain('hover:gl-bg-subtle');
    });

    it('links each version to the server-rendered diff with an icon-only button', () => {
      expect(findDiffLinks().at(0).props('icon')).toBe('comparison');
      expect(findDiffLinks().at(0).text()).toBe('');
      expect(findDiffLinks().at(0).attributes()).toMatchObject({
        href: '/group/project/-/wikis/docs/setup/diff?version_id=abc123',
        title: 'View changes',
        'aria-label': 'View changes in v25',
      });
    });
  });

  describe('focus', () => {
    beforeEach(() => {
      createComponent({ attachTo: document.body });
      wrapper.vm.focus();
    });

    it('moves focus to the list', () => {
      expect(document.activeElement).toBe(findList().element);
    });
  });

  describe('on a later page', () => {
    beforeEach(() => {
      createComponent({ offset: 20 });
    });

    it('numbers the versions from the offset', () => {
      expect(findMeta().at(0).text()).toContain('v5');
      expect(findMeta().at(1).text()).toContain('v4');
    });

    it('does not mark a version as current', () => {
      expect(findCurrentBadges()).toHaveLength(0);
    });
  });

  describe('when viewing an older version', () => {
    beforeEach(() => {
      createComponent({ viewedVersionId: 'def456' });
    });

    it('marks the viewed version as the current page', () => {
      expect(findVersionLinks().at(1).attributes('aria-current')).toBe('page');
      expect(findVersionLinks().at(0).attributes('aria-current')).toBeUndefined();
    });

    it('highlights the viewed row instead of a hover background', () => {
      expect(findItems().at(1).classes()).toContain('!gl-bg-strong');
      expect(findItems().at(1).classes()).not.toContain('hover:gl-bg-subtle');
    });
  });
});
