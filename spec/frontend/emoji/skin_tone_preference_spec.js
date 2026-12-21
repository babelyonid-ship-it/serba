import { createAlert } from '~/alert';
import createApolloClient from '~/lib/graphql';
import { clearPageSingleton } from '~/lib/utils/page_singleton';
import { getEmojiCategories } from '~/emoji/components/utils';
import updateEmojiSkinToneMutation from '~/emoji/queries/update_emoji_skin_tone.mutation.graphql';
import { updateSkinTonePreference } from '~/emoji/skin_tone_preference';

jest.mock('~/alert');
jest.mock('~/lib/graphql');

describe('updateSkinTonePreference', () => {
  const mutate = jest.fn();

  const successResponse = {
    data: { userPreferencesUpdate: { errors: [], userPreferences: { emojiSkinTone: 'MEDIUM' } } },
  };

  beforeEach(() => {
    window.gon = { emoji_skin_tone: 'light' };
    clearPageSingleton('emoji-skin-tone-requests');
    createApolloClient.mockReturnValue({ mutate });
    jest.spyOn(getEmojiCategories.cache, 'clear');
  });

  it('applies the tone to gon, drops the picker cache and saves the preference', async () => {
    mutate.mockResolvedValue(successResponse);

    const promise = updateSkinTonePreference('medium');

    expect(window.gon.emoji_skin_tone).toBe('medium');
    expect(getEmojiCategories.cache.clear).toHaveBeenCalled();

    await expect(promise).resolves.toBe('medium');
    expect(mutate).toHaveBeenCalledWith({
      mutation: updateEmojiSkinToneMutation,
      variables: { emojiSkinTone: 'MEDIUM' },
    });
    expect(createAlert).not.toHaveBeenCalled();
  });

  describe('when the request fails', () => {
    let error;

    beforeEach(() => {
      error = new Error('network');
      mutate.mockRejectedValue(error);
    });

    it('restores the previous tone and shows an alert', async () => {
      await expect(updateSkinTonePreference('medium')).resolves.toBe('light');

      expect(window.gon.emoji_skin_tone).toBe('light');
      expect(createAlert).toHaveBeenCalledWith({
        message: 'Failed to save your default skin tone. Please try again.',
        error,
        captureError: true,
      });
    });
  });

  describe('when the mutation returns errors', () => {
    beforeEach(() => {
      mutate.mockResolvedValue({
        data: { userPreferencesUpdate: { errors: ['nope'], userPreferences: null } },
      });
    });

    it('restores the previous tone', async () => {
      await expect(updateSkinTonePreference('medium')).resolves.toBe('light');

      expect(window.gon.emoji_skin_tone).toBe('light');
      expect(createAlert).toHaveBeenCalledWith(
        expect.objectContaining({ error: new Error('nope') }),
      );
    });
  });

  describe('when a newer request overtakes one still in flight', () => {
    const darkResponse = {
      data: { userPreferencesUpdate: { errors: [], userPreferences: { emojiSkinTone: 'DARK' } } },
    };
    const deferred = () => {
      const result = {};
      result.promise = new Promise((resolve, reject) => {
        Object.assign(result, { resolve, reject });
      });
      return result;
    };
    let first;
    let second;

    beforeEach(() => {
      first = deferred();
      second = deferred();
      mutate.mockReturnValueOnce(first.promise).mockReturnValueOnce(second.promise);
    });

    describe('when the earlier request succeeds last', () => {
      let earlier;
      let later;

      beforeEach(async () => {
        earlier = updateSkinTonePreference('medium');
        later = updateSkinTonePreference('dark');
        second.resolve(darkResponse);
        await later;
        first.resolve(successResponse);
      });

      it('keeps the newer tone', async () => {
        await expect(later).resolves.toBe('dark');
        await expect(earlier).resolves.toBe('dark');
        expect(window.gon.emoji_skin_tone).toBe('dark');
      });
    });

    describe('when the earlier request fails last', () => {
      let earlier;
      let later;

      beforeEach(async () => {
        earlier = updateSkinTonePreference('medium');
        later = updateSkinTonePreference('dark');
        second.resolve(darkResponse);
        await later;
        first.reject(new Error('network'));
      });

      it('keeps the newer tone', async () => {
        await expect(later).resolves.toBe('dark');
        await expect(earlier).resolves.toBe('dark');
        expect(window.gon.emoji_skin_tone).toBe('dark');
        expect(createAlert).not.toHaveBeenCalled();
      });
    });

    describe('when only the newer request fails', () => {
      let earlier;
      let later;

      beforeEach(async () => {
        earlier = updateSkinTonePreference('medium');
        later = updateSkinTonePreference('dark');
        second.reject(new Error('network'));
        await later;
        first.resolve(successResponse);
      });

      it('restores the tone the newer request replaced', async () => {
        await expect(later).resolves.toBe('medium');
        await expect(earlier).resolves.toBe('medium');
        expect(window.gon.emoji_skin_tone).toBe('medium');
      });
    });

    describe('when both requests fail', () => {
      let earlier;
      let later;

      beforeEach(async () => {
        earlier = updateSkinTonePreference('medium');
        later = updateSkinTonePreference('dark');
        second.reject(new Error('network'));
        await later;
        first.reject(new Error('network'));
      });

      it('restores the tone the server holds', async () => {
        await expect(later).resolves.toBe('medium');
        await expect(earlier).resolves.toBe('light');
        expect(window.gon.emoji_skin_tone).toBe('light');
        expect(createAlert).toHaveBeenCalledTimes(1);
      });
    });
  });
});
