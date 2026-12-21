import { GlIntersectionObserver } from '@gitlab/ui';
import { mount } from '@vue/test-utils';
import { nextTick } from 'vue';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { getEmojiMap } from '~/emoji';
import EmojiSuggestions from '~/emoji/components/emoji_suggestions.vue';
import * as emojiUtils from '~/emoji/components/utils';
import { initEmojiMock, clearEmojiMock } from 'helpers/emoji';
import waitForPromises from 'helpers/wait_for_promises';

jest.mock('~/sentry/sentry_browser_wrapper');

const emojiData = [
  { n: 'smile', c: 'Smileys & Emotion', e: '😄', d: 'smiling face', u: '6.0' },
  { n: 'smiley', c: 'Smileys & Emotion', e: '😃', d: 'smiley face', u: '6.0' },
  { n: 'heart', c: 'Symbols', e: '❤️', d: 'red heart', u: '6.0' },
];

describe('EmojiSuggestions', () => {
  let wrapper;
  let inputElement;
  let command;
  let originalIntersectionObserver;

  const createComponent = async (query = '') => {
    wrapper = mount(EmojiSuggestions, {
      propsData: { query, inputElement, command },
    });
    await waitForPromises();
    await nextTick();
  };
  const findListbox = () => wrapper.find('[role="listbox"]');
  const findCategoryHeadings = () =>
    wrapper.findAll('[data-testid="category-wrapper"] b').wrappers.map((el) => el.text());
  const findEmojiOption = (name) => wrapper.find(`[role="option"][aria-label="${name}"]`);
  const findScrollContainer = () => wrapper.find('[data-testid="virtual-list-container"]');
  const press = (key, extra = {}) =>
    wrapper.vm.onKeyDown({ event: new KeyboardEvent('keydown', { key, ...extra }) });

  beforeEach(async () => {
    originalIntersectionObserver = global.IntersectionObserver;
    global.IntersectionObserver = jest.fn((callback) => ({
      observe: (target) => callback([{ target, isIntersecting: true }]),
      unobserve: () => {},
      disconnect: () => {},
    }));
    GlIntersectionObserver.getObserver.cache.clear();

    await initEmojiMock(emojiData);
    inputElement = document.createElement('textarea');
    command = jest.fn();
  });

  afterEach(() => {
    clearEmojiMock();
    emojiUtils.getEmojiCategories.cache.clear();
    global.IntersectionObserver = originalIntersectionObserver;
    GlIntersectionObserver.getObserver.cache.clear();
  });

  describe('when opened without a query', () => {
    beforeEach(async () => {
      await createComponent();
    });

    it('renders categorized emoji groups without setting aria-expanded on the editor', () => {
      expect(findListbox().exists()).toBe(true);
      expect(findCategoryHeadings()).toEqual(['Smileys & Emotion', 'Symbols']);
      expect(inputElement.hasAttribute('aria-expanded')).toBe(false);
    });

    it('prevents a mouse press on an emoji from moving focus', () => {
      const event = new MouseEvent('mousedown', { bubbles: true, cancelable: true });
      findEmojiOption('smile').element.dispatchEvent(event);

      expect(event.defaultPrevented).toBe(true);
    });

    describe('when no emoji is selected', () => {
      it.each(['Enter', 'Tab'])('leaves %s alone', (key) => {
        expect(press(key)).toBe(false);
        expect(command).not.toHaveBeenCalled();
      });
    });

    describe('when navigating with arrow keys', () => {
      it('moves across rows and columns and inserts the chosen emoji', async () => {
        expect(press('ArrowDown')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-smile$/);

        expect(press('ArrowRight')).toBe(true);
        await nextTick();
        expect(findEmojiOption('smiley').attributes('aria-selected')).toBe('true');
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-smiley$/);

        expect(press('ArrowDown')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-heart$/);

        expect(press('ArrowUp')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-smile$/);

        expect(press('ArrowRight')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-smiley$/);

        expect(press('ArrowLeft')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-smile$/);

        expect(press('Enter')).toBe(true);
        expect(command).toHaveBeenCalledWith(
          expect.objectContaining({ name: 'smile', text: '😄' }),
        );
      });
    });

    describe('when an emoji is clicked', () => {
      beforeEach(async () => {
        await findEmojiOption('heart').trigger('click');
      });

      it('inserts the clicked emoji', () => {
        expect(command).toHaveBeenCalledWith(
          expect.objectContaining({ name: 'heart', text: '❤️' }),
        );
      });
    });
  });

  describe('when a query matches emojis', () => {
    beforeEach(async () => {
      await createComponent('heart');
    });

    it('selects the first filtered match and keeps its heading', () => {
      expect(findCategoryHeadings()).toEqual(['Symbols']);
      expect(findEmojiOption('heart').attributes('aria-selected')).toBe('true');
      expect(inputElement.getAttribute('aria-activedescendant')).toMatch(/-heart$/);
    });

    describe('when Enter is pressed', () => {
      it('inserts the selected emoji', () => {
        expect(press('Enter')).toBe(true);
        expect(command).toHaveBeenCalledWith(expect.objectContaining({ name: 'heart' }));
      });
    });

    describe('during IME composition', () => {
      it.each([{ isComposing: true }, { keyCode: 229 }])(
        'does not select an emoji for %o',
        (eventProps) => {
          expect(press('Enter', eventProps)).toBe(false);
          expect(command).not.toHaveBeenCalled();
        },
      );
    });

    describe('when destroyed', () => {
      beforeEach(() => {
        wrapper.destroy();
      });

      it('clears accessible attributes', () => {
        expect(inputElement.hasAttribute('aria-activedescendant')).toBe(false);
      });
    });
  });

  describe('when typing a query and navigating with arrows', () => {
    beforeEach(async () => {
      await createComponent('smi');
    });

    it('leaves Left and Right to the text cursor before vertical navigation', () => {
      expect(press('ArrowRight')).toBe(false);
      expect(press('ArrowLeft')).toBe(false);
    });

    describe('when ArrowDown moves into the grid', () => {
      let arrowDownHandled;
      let firstActiveDescendant;

      beforeEach(async () => {
        arrowDownHandled = press('ArrowDown');
        await nextTick();
        firstActiveDescendant = inputElement.getAttribute('aria-activedescendant');
      });

      it('handles ArrowDown and ArrowRight to move across the grid', async () => {
        expect(arrowDownHandled).toBe(true);
        expect(press('ArrowRight')).toBe(true);
        await nextTick();
        expect(inputElement.getAttribute('aria-activedescendant')).not.toBe(firstActiveDescendant);
      });

      describe('when the query changes', () => {
        beforeEach(async () => {
          await wrapper.setProps({ query: 'heart' });
          await waitForPromises();
          await nextTick();
        });

        it('resets horizontal navigation and inserts the new match on Enter', () => {
          expect(press('ArrowRight')).toBe(false);
          expect(press('Enter')).toBe(true);
          expect(command).toHaveBeenCalledWith(expect.objectContaining({ name: 'heart' }));
        });
      });
    });
  });

  it('shows a custom emoji under Custom and inserts its shortcode on Enter', async () => {
    // Custom emoji are added after the Unicode emoji have been validated.
    getEmojiMap().party_parrot = {
      name: 'party_parrot',
      c: 'custom',
      d: 'party_parrot',
      u: 'custom',
      src: '/uploads/party_parrot.gif',
    };
    await createComponent('party');

    expect(findCategoryHeadings()).toEqual(['Custom']);
    expect(findEmojiOption('party_parrot').attributes('aria-selected')).toBe('true');
    expect(press('Enter')).toBe(true);
    expect(command).toHaveBeenCalledWith(
      expect.objectContaining({
        name: 'party_parrot',
        text: ':party_parrot:',
        unicodeVersion: 'custom',
      }),
    );
  });

  describe('with a default skin tone', () => {
    beforeEach(async () => {
      window.gon.emoji_skin_tone = 'medium';
      const category = 'People & Body';
      await initEmojiMock([
        { n: 'thumbsup', c: category, e: '👍', d: 'thumbs up', u: '6.0' },
        { n: 'thumbsup_tone1', c: category, e: '👍🏻', d: 'thumbs up: light skin tone', u: '8.0' },
        { n: 'thumbsup_tone3', c: category, e: '👍🏽', d: 'thumbs up: medium skin tone', u: '8.0' },
      ]);
    });

    afterEach(() => {
      delete window.gon.emoji_skin_tone;
    });

    it.each([
      ['thumbsup', 'thumbsup_tone3', '👍🏽'],
      ['thumbsup_tone1', 'thumbsup_tone1', '👍🏻'],
    ])('inserts the selected tone for %s on Enter', async (query, name, text) => {
      await createComponent(query);

      expect(press('Enter')).toBe(true);
      expect(command).toHaveBeenCalledWith(expect.objectContaining({ name, text }));
    });
  });

  describe('when the best match is in a later category', () => {
    beforeEach(async () => {
      await initEmojiMock([
        { n: 'heart_on_fire', c: 'Smileys & Emotion', e: '❤️‍🔥', d: 'heart on fire', u: '13.1' },
        { n: 'fire', c: 'Travel & Places', e: '🔥', d: 'fire', u: '6.0' },
      ]);
      await createComponent('fire');
    });

    it('lists the best match category first and inserts the best match on Enter', () => {
      expect(findCategoryHeadings()).toEqual(['Travel & Places', 'Smileys & Emotion']);
      expect(press('Enter')).toBe(true);
      expect(command).toHaveBeenCalledWith(expect.objectContaining({ name: 'fire', text: '🔥' }));
    });
  });

  describe('when no results match the query', () => {
    beforeEach(async () => {
      await createComponent('unknown_emoji');
    });

    it('hides the listbox, clears ARIA links, and leaves Enter alone', () => {
      expect(findListbox().exists()).toBe(false);
      expect(inputElement.hasAttribute('aria-activedescendant')).toBe(false);
      expect(press('Enter')).toBe(false);
    });
  });

  describe('when emoji data fails to load', () => {
    const loadError = new Error('Failed to load emoji data');
    let getEmojiCategoriesSpy;

    beforeEach(async () => {
      getEmojiCategoriesSpy = jest
        .spyOn(emojiUtils, 'getEmojiCategories')
        .mockRejectedValueOnce(loadError);
      await createComponent();
    });

    afterEach(() => {
      getEmojiCategoriesSpy.mockRestore();
    });

    it('reports the error to Sentry and leaves the listbox hidden', () => {
      expect(Sentry.captureException).toHaveBeenCalledWith(loadError);
      expect(findListbox().exists()).toBe(false);
    });
  });

  describe('when navigating past the first visible screen', () => {
    beforeEach(async () => {
      const manyEmojis = Array.from({ length: 160 }, (_, index) => ({
        n: `heart_${index}`,
        c: 'Symbols',
        e: '❤️',
        d: `red heart ${index}`,
        u: '6.0',
      }));
      await initEmojiMock(manyEmojis);
      emojiUtils.getEmojiCategories.cache.clear();
      await createComponent('heart');
    });

    it('scrolls the container to keep the active option in view', async () => {
      for (let i = 0; i < 15; i += 1) press('ArrowDown');
      await nextTick();
      await nextTick();
      expect(findScrollContainer().element.scrollTop).toBeGreaterThan(0);
    });
  });
});
