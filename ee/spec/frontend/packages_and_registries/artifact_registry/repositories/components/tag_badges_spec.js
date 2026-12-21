import { GlBadge, GlPopover, GlTruncate } from '@gitlab/ui';
import { queryByRole, within } from '@testing-library/dom';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import TagBadges from 'ee/packages_and_registries/artifact_registry/repositories/components/tag_badges.vue';

describe('ArtifactRegistryTagBadges', () => {
  let wrapper;
  let container;

  const createComponent = (tags) => {
    container = document.createElement('div');
    container.appendChild(document.createElement('div'));

    wrapper = mountExtended(TagBadges, {
      propsData: { tags },
      attachTo: container.firstChild,
    });
  };

  // GlTruncate wraps the second half of a name in direction marks, which a text comparison
  // would otherwise read as characters of the name.
  const stripDirectionMarks = (text) => text.replace(/\u200e/g, '');

  const findTagList = () => queryByRole(container, 'list', { name: 'Tags' });
  const findTags = () => wrapper.findAllByTestId('tag-badge');
  const findTagNames = () => findTags().wrappers.map((tag) => stripDirectionMarks(tag.text()));
  const findMoreTags = () => wrapper.findByTestId('tag-badges-more');
  const findCollapsedTags = () => wrapper.findAllByTestId('tag-badges-collapsed');
  const findTruncationsIn = (testId) =>
    wrapper
      .findAllComponents(GlTruncate)
      .wrappers.filter((truncate) => truncate.element.closest(`[data-testid="${testId}"]`));

  it('renders the tags in the order given, without sorting them itself', () => {
    createComponent(['v2', 'latest', 'alpha']);

    expect(findTagNames()).toEqual(['v2', 'latest', 'alpha']);
  });

  it('renders each tag with the info variant', () => {
    createComponent(['latest']);

    expect(wrapper.findComponent(GlBadge).props('variant')).toBe('info');
  });

  it('exposes the tags to a screen reader as a named list of items', () => {
    createComponent(['latest', 'next']);

    const items = within(findTagList()).getAllByRole('listitem');

    expect(items.map((item) => stripDirectionMarks(item.textContent.trim()))).toEqual([
      'latest',
      'next',
    ]);
  });

  it.each`
    case               | tags
    ${'an empty list'} | ${[]}
    ${'no list'}       | ${undefined}
  `('renders no row at all for $case', ({ tags }) => {
    createComponent(tags);

    expect(findTags()).toHaveLength(0);
    expect(findTagList()).toBeNull();
  });

  describe('a cosign signature tag, longer than a badge can carry', () => {
    const SIGNATURE_TAG = `sha256-${'a'.repeat(64)}.sig`;

    beforeEach(() => {
      createComponent([SIGNATURE_TAG]);
    });

    it('caps the badge width rather than letting it overflow the row', () => {
      expect(findTags().at(0).classes()).toContain('gl-max-w-15');
    });

    it('truncates it in the middle, so the start and the .sig suffix both stay visible', () => {
      const [truncate] = findTruncationsIn('tag-badge');

      expect(truncate.props('position')).toBe('middle');
    });

    it('keeps the whole name in the page and in a tooltip', () => {
      const [truncate] = findTruncationsIn('tag-badge');

      expect(findTagNames()).toEqual([SIGNATURE_TAG]);
      expect(truncate.props('text')).toBe(SIGNATURE_TAG);
      expect(truncate.props('withTooltip')).toBe(true);
    });
  });

  it('leaves a short name untouched', () => {
    createComponent(['latest']);

    expect(findTagNames()).toEqual(['latest']);
  });

  describe('when there are more tags than the row shows', () => {
    const MANY = Array.from({ length: 12 }, (_, index) => `v${index}`);

    beforeEach(() => {
      createComponent(MANY);
    });

    it('renders only the first five in the row', () => {
      expect(findTagNames()).toEqual(['v0', 'v1', 'v2', 'v3', 'v4']);
    });

    it('counts the rest rather than dropping them silently', () => {
      expect(findMoreTags().text()).toBe('+7 more');
    });

    it('exposes the count as a real button', () => {
      expect(queryByRole(container, 'button', { name: '+7 more' })).not.toBeNull();
      expect(findMoreTags().attributes('role')).toBeUndefined();
    });

    it('keeps every remaining tag reachable in the popover', () => {
      const popover = wrapper.findComponent(GlPopover);

      expect(popover.props('target')).toBe(findMoreTags().attributes('id'));
      expect(popover.props('title')).toBe('All tags');
      expect(findCollapsedTags().wrappers.map((tag) => stripDirectionMarks(tag.text()))).toEqual([
        'v5',
        'v6',
        'v7',
        'v8',
        'v9',
        'v10',
        'v11',
      ]);
    });

    it('truncates the popover tags in the middle too, inside a capped badge', () => {
      expect(findCollapsedTags().at(0).classes()).toContain('gl-max-w-15');
      expect(
        findTruncationsIn('tag-badges-collapsed').map((truncate) => truncate.props('position')),
      ).toEqual(Array(7).fill('middle'));
    });
  });

  describe('when every tag fits', () => {
    beforeEach(() => {
      createComponent(['a', 'b']);
    });

    it('renders no overflow affordance', () => {
      expect(findMoreTags().exists()).toBe(false);
    });
  });
});
