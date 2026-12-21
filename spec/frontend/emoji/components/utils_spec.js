import { initEmojiMock, clearEmojiMock } from 'helpers/emoji';
import {
  getFrequentlyUsedEmojis,
  addToFrequentlyUsed,
  getEmojiCategories,
  searchEmojiByCategory,
} from '~/emoji/components/utils';
import { EMOJI_THUMBS_UP, EMOJI_THUMBS_DOWN } from '~/emoji/constants';

const PEOPLE = 'People & Body';
const TRAVEL = 'Travel & Places';
const MIXED = 'couple_with_heart_man_man_dark_skin_tone_light_skin_tone';
const UNMAPPED = 'man_in_tuxedo_dark_skin_tone';
const tonedEmojiData = [
  { n: 'thumbsup', e: '👍', c: PEOPLE, d: 'thumbs up', u: '6.0' },
  { n: 'thumbsup_tone1', e: '👍🏻', c: PEOPLE, d: 'thumbs up: light skin tone', u: '8.0' },
  { n: 'thumbsup_tone3', e: '👍🏽', c: PEOPLE, d: 'thumbs up: medium skin tone', u: '8.0' },
  { n: 'thumbsdown', e: '👎', c: PEOPLE, d: 'thumbs down', u: '6.0' },
  { n: 'thumbsdown_tone3', e: '👎🏽', c: PEOPLE, d: 'thumbs down: medium skin tone', u: '8.0' },
  { n: UNMAPPED, e: '🤵🏿‍♂️', c: PEOPLE, d: 'man in tuxedo: dark skin tone', u: '13.0' },
  { n: MIXED, e: '👨🏿‍❤️‍👨🏻', c: PEOPLE, d: 'couple with heart', u: '13.1' },
  { n: 'rocket', e: '🚀', c: TRAVEL, d: 'rocket', u: '6.0' },
  // Duplicated to verify getEmojiCategories deduplicates repeated emoji names.
  { n: 'rocket', e: '🚀', c: TRAVEL, d: 'rocket', u: '6.0' },
];

const { getItem, setItem } = Storage.prototype;
const restoreStorage = () => {
  Storage.prototype.getItem = getItem;
  Storage.prototype.setItem = setItem;
};

describe('getFrequentlyUsedEmojis', () => {
  beforeAll(async () => {
    await initEmojiMock();
  });

  describe('when no saved emojis set', () => {
    beforeEach(() => {
      Storage.prototype.setItem = jest.fn();
    });

    it('returns null', async () => {
      expect(await getFrequentlyUsedEmojis()).toBe(null);
    });
  });

  it('returns frequently used emojis object', async () => {
    Storage.prototype.getItem = jest.fn(() => `${EMOJI_THUMBS_UP},${EMOJI_THUMBS_DOWN}`);

    const frequentlyUsed = await getFrequentlyUsedEmojis();

    expect(frequentlyUsed).toEqual({
      frequently_used: {
        emojis: [[EMOJI_THUMBS_UP, EMOJI_THUMBS_DOWN]],
        top: 0,
        height: 73,
      },
    });
  });

  it('only returns frequently used emojis that are in the possible emoji set', async () => {
    Storage.prototype.getItem = jest.fn(() => `${EMOJI_THUMBS_UP},${EMOJI_THUMBS_DOWN},ack`);

    const frequentlyUsed = await getFrequentlyUsedEmojis();

    expect(frequentlyUsed).toEqual({
      frequently_used: {
        emojis: [[EMOJI_THUMBS_UP, EMOJI_THUMBS_DOWN]],
        top: 0,
        height: 73,
      },
    });
  });
});

describe('addToFrequentlyUsed', () => {
  it('sets cookie value', () => {
    Storage.prototype.getItem = jest.fn(() => null);

    addToFrequentlyUsed(EMOJI_THUMBS_UP);

    expect(localStorage.setItem).toHaveBeenCalledWith('frequently_used_emojis', EMOJI_THUMBS_UP);
  });

  it('sets cookie value to include previously set cookie value', () => {
    Storage.prototype.getItem = jest.fn(() => EMOJI_THUMBS_DOWN);

    addToFrequentlyUsed(EMOJI_THUMBS_UP);

    expect(localStorage.setItem).toHaveBeenCalledWith(
      'frequently_used_emojis',
      `${EMOJI_THUMBS_DOWN},${EMOJI_THUMBS_UP}`,
    );
  });

  it('sets cookie value with uniq values', () => {
    Storage.prototype.getItem = jest.fn(() => EMOJI_THUMBS_UP);

    addToFrequentlyUsed(EMOJI_THUMBS_UP);

    expect(localStorage.setItem).toHaveBeenCalledWith('frequently_used_emojis', EMOJI_THUMBS_UP);
  });
});

// The tests above replace the Storage prototype; these need the real one to load the emoji mock.
describe('getFrequentlyUsedEmojis with the skin tone preference', () => {
  beforeAll(async () => {
    restoreStorage();
    await initEmojiMock(tonedEmojiData);
  });

  it('remaps the saved names to the current tone and folds duplicates', async () => {
    window.gon = { emoji_skin_tone: 'medium' };
    localStorage.setItem('frequently_used_emojis', 'thumbsup_tone1,rocket,thumbsup,thumbsdown');

    const frequentlyUsed = await getFrequentlyUsedEmojis();

    expect(frequentlyUsed.frequently_used.emojis).toEqual([
      ['thumbsup_tone3', 'rocket', 'thumbsdown_tone3'],
    ]);
  });
});

describe('getEmojiCategories', () => {
  beforeAll(async () => {
    restoreStorage();
    await initEmojiMock(tonedEmojiData);
  });

  beforeEach(() => {
    localStorage.clear();
    getEmojiCategories.cache.clear();
  });

  it('shows one tile per plain emoji without a preference', async () => {
    const categories = await getEmojiCategories();

    expect(categories[PEOPLE].emojis).toEqual([['thumbsup', 'thumbsdown']]);
  });

  it('shows one tile for a repeated emoji name', async () => {
    const categories = await getEmojiCategories();

    expect(categories[TRAVEL].emojis).toEqual([['rocket']]);
  });

  it('shows one tile per emoji in the preferred tone and leaves two-tone and unmapped names to search', async () => {
    window.gon = { emoji_skin_tone: 'medium' };

    const categories = await getEmojiCategories();

    expect(categories[PEOPLE].emojis).toEqual([['thumbsup_tone3', 'thumbsdown_tone3']]);
    expect(categories[TRAVEL].emojis).toEqual([['rocket']]);
  });

  it('is memoised per tone', async () => {
    window.gon = { emoji_skin_tone: 'medium' };
    const medium = await getEmojiCategories();

    window.gon = { emoji_skin_tone: 'dark' };
    const dark = await getEmojiCategories();

    window.gon = { emoji_skin_tone: 'medium' };

    expect(dark).not.toBe(medium);
    expect(dark[PEOPLE].emojis).toEqual([['thumbsup_tone5', 'thumbsdown_tone5']]);
    expect(await getEmojiCategories()).toBe(medium);
  });
});

describe('searchEmojiByCategory', () => {
  beforeEach(async () => {
    await initEmojiMock([
      { n: 'heart_on_fire', c: 'Smileys & Emotion', e: '❤️‍🔥', d: 'heart on fire', u: '13.1' },
      { n: 'fire', c: TRAVEL, e: '🔥', d: 'fire', u: '6.0' },
      { n: 'fire_engine', c: TRAVEL, e: '🚒', d: 'fire engine', u: '6.0' },
      { n: 'thumbsup', c: PEOPLE, e: '👍', d: 'thumbs up', u: '6.0' },
      { n: 'thumbsup_tone1', c: PEOPLE, e: '👍🏻', d: 'thumbs up: light skin tone', u: '8.0' },
      { n: 'thumbsup_tone3', c: PEOPLE, e: '👍🏽', d: 'thumbs up: medium skin tone', u: '8.0' },
      { n: 'firecracker', c: 'Activities', e: '🧨', d: 'firecracker', u: '11.0' },
    ]);
  });

  afterEach(() => {
    window.gon = {};
    clearEmojiMock();
  });

  it('orders categories by best match and calculates vertical offsets', () => {
    const categories = searchEmojiByCategory('fire');

    expect(Object.keys(categories)).toEqual([TRAVEL, 'Activities', 'Smileys & Emotion']);
    expect(categories[TRAVEL].emojis).toEqual([['fire', 'fire_engine']]);
    expect(categories[TRAVEL].top).toBe(0);
    expect(categories.Activities.top).toBe(categories[TRAVEL].height);
    expect(categories['Smileys & Emotion'].top).toBe(
      categories[TRAVEL].height + categories.Activities.height,
    );
  });

  it('collapses skin-tone variants to the preferred tone', () => {
    window.gon = { emoji_skin_tone: 'medium' };

    const categories = searchEmojiByCategory('thumbsup');

    expect(categories[PEOPLE].emojis).toEqual([['thumbsup_tone3']]);
  });

  it.each(['thumbsup_tone1', 'THUMBSUP_TONE1', '👍🏻'])(
    'keeps the requested tone for %s',
    (query) => {
      window.gon = { emoji_skin_tone: 'medium' };

      expect(searchEmojiByCategory(query)[PEOPLE].emojis).toEqual([['thumbsup_tone1']]);
    },
  );

  describe('when no emoji matches', () => {
    it('returns an empty object', () => {
      expect(searchEmojiByCategory('no_such_emoji_xyz')).toEqual({});
    });
  });
});
