import Vue, { nextTick } from 'vue';
import { GlAlert } from '@gitlab/ui';
import VueApollo from 'vue-apollo';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import Form from '~/custom_emoji/components/form.vue';
import createCustomEmojiMutation from '~/custom_emoji/queries/create_custom_emoji.mutation.graphql';
import { CREATED_CUSTOM_EMOJI, CREATED_CUSTOM_EMOJI_WITH_ERROR } from '../mock_data';

let wrapper;
let createCustomEmojiResponseSpy;

function createMockApolloProvider(response) {
  Vue.use(VueApollo);

  createCustomEmojiResponseSpy = jest.fn().mockResolvedValue(response);

  const requestHandlers = [[createCustomEmojiMutation, createCustomEmojiResponseSpy]];

  return createMockApollo(requestHandlers);
}

function createComponent(response = CREATED_CUSTOM_EMOJI) {
  const mockApollo = createMockApolloProvider(response);

  return mountExtended(Form, {
    provide: {
      groupPath: 'gitlab-org',
    },
    apolloProvider: mockApollo,
  });
}

const findCustomEmojiNameInput = () => wrapper.findByTestId('custom-emoji-name-input');
const findCustomEmojiNameFormGroup = () => wrapper.findByTestId('custom-emoji-name-form-group');
const findCustomEmojiUrlInput = () => wrapper.findByTestId('custom-emoji-url-input');
const findCustomEmojiUrlFormGroup = () => wrapper.findByTestId('custom-emoji-url-form-group');
const findCustomEmojiFrom = () => wrapper.findByTestId('custom-emoji-form');
const findAlerts = () => wrapper.findAllComponents(GlAlert);
const findSubmitBtn = () => wrapper.findComponentByTestId('custom-emoji-form-submit-btn');

function completeForm() {
  findCustomEmojiNameInput().setValue('Test');
  findCustomEmojiUrlInput().setValue('https://example.com');
  findCustomEmojiFrom().trigger('submit');
}

describe('Custom emoji form component', () => {
  describe('creates custom emoji', () => {
    it('calls apollo mutation', async () => {
      wrapper = createComponent();

      completeForm();

      await waitForPromises();

      expect(createCustomEmojiResponseSpy).toHaveBeenCalledWith({
        groupPath: 'gitlab-org',
        url: 'https://example.com',
        name: 'Test',
      });
    });

    describe('when form validation fails', () => {
      beforeEach(async () => {
        wrapper = createComponent();
        findCustomEmojiFrom().trigger('submit');
        await waitForPromises();
      });

      it('does not submit', () => {
        expect(createCustomEmojiResponseSpy).not.toHaveBeenCalled();
      });
    });

    it.each`
      findFormGroup                   | findInput                   | fieldName
      ${findCustomEmojiNameFormGroup} | ${findCustomEmojiUrlInput}  | ${'name'}
      ${findCustomEmojiUrlFormGroup}  | ${findCustomEmojiNameInput} | ${'URL'}
    `('shows errors for empty $fieldName input', async ({ findFormGroup, findInput }) => {
      wrapper = createComponent(CREATED_CUSTOM_EMOJI_WITH_ERROR);

      findInput().setValue('Test');
      findCustomEmojiFrom().trigger('submit');

      await waitForPromises();

      expect(findFormGroup().classes('is-invalid')).toBe(true);
    });

    describe('when the URL is empty', () => {
      beforeEach(async () => {
        wrapper = createComponent();
        findCustomEmojiNameInput().setValue('Test');
        findCustomEmojiFrom().trigger('submit');
        await waitForPromises();
      });

      it('asks for a URL', () => {
        expect(findCustomEmojiUrlFormGroup().text()).toContain(
          'Please enter a URL for the custom emoji.',
        );
      });
    });

    describe.each`
      url                                 | message
      ${'example.com/emoji.png'}          | ${'The URL should start with http:// or https://'}
      ${'/uploads/emoji.png'}             | ${'The URL should start with http:// or https://'}
      ${'ftp://example.com/emoji.png'}    | ${'The URL should start with http:// or https://'}
      ${'mailto:emoji@example.com'}       | ${'The URL should start with http:// or https://'}
      ${'https://exa mple.com/emoji.png'} | ${'Please enter a URL for the custom emoji.'}
    `('when the URL is $url', ({ url, message }) => {
      beforeEach(async () => {
        wrapper = createComponent();

        findCustomEmojiNameInput().setValue('Test');
        findCustomEmojiUrlInput().setValue(url);
        findCustomEmojiFrom().trigger('submit');

        await waitForPromises();
      });

      it(`shows "${message}"`, () => {
        expect(findCustomEmojiUrlFormGroup().classes('is-invalid')).toBe(true);
        expect(findCustomEmojiUrlFormGroup().text()).toContain(message);
      });

      it('does not submit the form', () => {
        expect(createCustomEmojiResponseSpy).not.toHaveBeenCalled();
      });
    });

    describe('when the URL has spaces around it', () => {
      beforeEach(async () => {
        wrapper = createComponent();

        findCustomEmojiNameInput().setValue('Test');
        findCustomEmojiUrlInput().setValue('  https://example.com/emoji.png  ');
        findCustomEmojiFrom().trigger('submit');

        await waitForPromises();
      });

      it('submits the form', () => {
        expect(createCustomEmojiResponseSpy).toHaveBeenCalled();
      });
    });

    describe('when the URL is only spaces', () => {
      beforeEach(async () => {
        wrapper = createComponent();

        findCustomEmojiNameInput().setValue('Test');
        findCustomEmojiUrlInput().setValue('   ');
        findCustomEmojiFrom().trigger('submit');

        await waitForPromises();
      });

      it('asks for a URL', () => {
        expect(findCustomEmojiUrlFormGroup().text()).toContain(
          'Please enter a URL for the custom emoji.',
        );
      });

      it('does not submit the form', () => {
        expect(createCustomEmojiResponseSpy).not.toHaveBeenCalled();
      });
    });

    describe('when mutation fails', () => {
      let alertMessages;

      beforeEach(async () => {
        wrapper = createComponent(CREATED_CUSTOM_EMOJI_WITH_ERROR);
        completeForm();
        await waitForPromises();
        alertMessages = findAlerts().wrappers.map((x) => x.text());
      });

      it('displays errors', () => {
        expect(alertMessages).toEqual(
          CREATED_CUSTOM_EMOJI_WITH_ERROR.data.createCustomEmoji.errors,
        );
      });
    });

    describe('when saving', () => {
      beforeEach(async () => {
        wrapper = createComponent();
        completeForm();
        await nextTick();
      });

      it('shows loading state', async () => {
        expect(findSubmitBtn().props('loading')).toBe(true);

        await waitForPromises();

        expect(findSubmitBtn().props('loading')).toBe(false);
      });
    });
  });
});
