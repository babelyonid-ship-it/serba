import { mount, shallowMount } from '@vue/test-utils';
import Vue from 'vue';
// eslint-disable-next-line no-restricted-imports
import Vuex from 'vuex';
import originalRelease from 'test_fixtures/api/releases/release.json';
import * as commonUtils from '~/lib/utils/common_utils';
import { ENTER_KEY } from '~/lib/utils/keys';
import AssetLinksForm from '~/releases/components/asset_links_form.vue';
import { ASSET_LINK_TYPE, DEFAULT_ASSET_LINK_TYPE } from '~/releases/constants';

Vue.use(Vuex);

describe('Release edit component', () => {
  let wrapper;
  let release;
  let actions;
  let getters;
  let state;

  const factory = ({ mountFn = mount, release: overriddenRelease, linkErrors } = {}) => {
    state = {
      release: overriddenRelease || release,
      releaseAssetsDocsPath: 'path/to/release/assets/docs',
    };

    actions = {
      addEmptyAssetLink: jest.fn(),
      updateAssetLinkUrl: jest.fn(),
      updateAssetLinkName: jest.fn(),
      updateAssetLinkType: jest.fn(),
      removeAssetLink: jest.fn().mockImplementation((_context, linkId) => {
        state.release.assets.links = state.release.assets.links.filter((l) => l.id !== linkId);
      }),
    };

    getters = {
      validationErrors: () => ({
        assets: {
          links: linkErrors || {},
        },
      }),
    };

    const store = new Vuex.Store({
      modules: {
        editNew: {
          namespaced: true,
          actions,
          state,
          getters,
        },
      },
    });

    wrapper = mountFn(AssetLinksForm, {
      store,
    });
  };

  beforeEach(() => {
    release = commonUtils.convertObjectPropsToCamelCase(originalRelease, { deep: true });
  });

  describe('with a basic store state', () => {
    beforeEach(() => {
      factory();
    });

    it('does not call the "addEmptyAssetLink" store method before the "Add another link" button is clicked', () => {
      expect(actions.addEmptyAssetLink).not.toHaveBeenCalled();
    });

    describe('when the "Add another link" button is clicked', () => {
      beforeEach(() => {
        wrapper.findComponent({ ref: 'addAnotherLinkButton' }).vm.$emit('click');
      });

      it('calls the "addEmptyAssetLink" store method', () => {
        expect(actions.addEmptyAssetLink).toHaveBeenCalledTimes(1);
      });
    });

    it('does not call the "removeAssetLink" store method before the remove button is clicked', () => {
      expect(actions.removeAssetLink).not.toHaveBeenCalled();
    });

    describe('when the remove button is clicked', () => {
      beforeEach(() => {
        wrapper.findComponent('.remove-button').vm.$emit('click');
      });

      it('calls the "removeAssetLink" store method', () => {
        expect(actions.removeAssetLink).toHaveBeenCalledTimes(1);
      });
    });

    describe('URL input field', () => {
      let input;
      let linkIdToUpdate;
      let newUrl;

      beforeEach(() => {
        input = wrapper.findComponent({ ref: 'urlInput' }).element;
        linkIdToUpdate = release.assets.links[0].id;
        newUrl = 'updated url';
      });

      const expectStoreMethodNotToBeCalled = () => {
        expect(actions.updateAssetLinkUrl).not.toHaveBeenCalled();
      };

      const dispatchKeydowEvent = (eventParams) => {
        const event = new KeyboardEvent('keydown', eventParams);

        input.dispatchEvent(event);
      };

      const expectStoreMethodToBeCalled = () => {
        expect(actions.updateAssetLinkUrl).toHaveBeenCalledTimes(1);
        expect(actions.updateAssetLinkUrl).toHaveBeenCalledWith(expect.anything(), {
          linkIdToUpdate,
          newUrl,
        });
      };

      it('does not call the "updateAssetLinkUrl" store method before the field is changed', () => {
        expectStoreMethodNotToBeCalled();
      });

      describe('when text is entered into the "URL" input field', () => {
        beforeEach(() => {
          wrapper.findComponent({ ref: 'urlInput' }).vm.$emit('change', newUrl);
        });

        it('calls the "updateAssetLinkUrl" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });

      describe('when Ctrl+Enter is pressed inside the "URL" input field', () => {
        beforeEach(() => {
          input.value = newUrl;

          dispatchKeydowEvent({ key: ENTER_KEY, ctrlKey: true });
        });

        it('calls the "updateAssetLinkUrl" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });

      describe('when Cmd+Enter is pressed inside the "URL" input field', () => {
        beforeEach(() => {
          input.value = newUrl;

          dispatchKeydowEvent({ key: ENTER_KEY, metaKey: true });
        });

        it('calls the "updateAssetLinkUrl" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });
    });

    describe('Link title field', () => {
      let input;
      let linkIdToUpdate;
      let newName;

      beforeEach(() => {
        input = wrapper.findComponent({ ref: 'nameInput' }).element;
        linkIdToUpdate = release.assets.links[0].id;
        newName = 'updated name';
      });

      const expectStoreMethodNotToBeCalled = () => {
        expect(actions.updateAssetLinkName).not.toHaveBeenCalled();
      };

      const dispatchKeydowEvent = (eventParams) => {
        const event = new KeyboardEvent('keydown', eventParams);

        input.dispatchEvent(event);
      };

      const expectStoreMethodToBeCalled = () => {
        expect(actions.updateAssetLinkName).toHaveBeenCalledTimes(1);
        expect(actions.updateAssetLinkName).toHaveBeenCalledWith(expect.anything(), {
          linkIdToUpdate,
          newName,
        });
      };

      it('does not call the "updateAssetLinkName" store method before the field is changed', () => {
        expectStoreMethodNotToBeCalled();
      });

      describe('when text is entered into the "Link title" input field', () => {
        beforeEach(() => {
          wrapper.findComponent({ ref: 'nameInput' }).vm.$emit('change', newName);
        });

        it('calls the "updateAssetLinkName" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });

      describe('when Ctrl+Enter is pressed inside the "Link title" input field', () => {
        beforeEach(() => {
          input.value = newName;

          dispatchKeydowEvent({ key: ENTER_KEY, ctrlKey: true });
        });

        it('calls the "updateAssetLinkName" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });

      describe('when Cmd+Enter is pressed inside the "Link title" input field', () => {
        beforeEach(() => {
          input.value = newName;

          dispatchKeydowEvent({ key: ENTER_KEY, metaKey: true });
        });

        it('calls the "updateAssetLinkName" store method', () => {
          expectStoreMethodToBeCalled();
        });
      });
    });

    it('does not call the "updateAssetLinkType" store method before an option is selected', () => {
      expect(actions.updateAssetLinkType).not.toHaveBeenCalled();
    });

    describe('when an option is selected from the "Type" dropdown', () => {
      const newType = ASSET_LINK_TYPE.RUNBOOK;

      beforeEach(() => {
        wrapper.findComponent({ ref: 'typeSelect' }).vm.$emit('change', newType);
      });

      it('calls the "updateAssetLinkType" store method', () => {
        const linkIdToUpdate = release.assets.links[0].id;

        expect(actions.updateAssetLinkType).toHaveBeenCalledTimes(1);
        expect(actions.updateAssetLinkType).toHaveBeenCalledWith(expect.anything(), {
          linkIdToUpdate,
          newType,
        });
      });
    });

    describe('when no link type was provided by the backend', () => {
      beforeEach(() => {
        delete release.assets.links[0].linkType;

        factory({ mountFn: shallowMount, release });
      });

      it('selects the default asset type', () => {
        expect(wrapper.findComponent({ ref: 'typeSelect' }).attributes('value')).toBe(
          DEFAULT_ASSET_LINK_TYPE,
        );
      });
    });
  });

  describe('validation', () => {
    let linkId;

    beforeEach(() => {
      linkId = release.assets.links[0].id;
    });

    const findUrlValidationMessage = () => wrapper.find('.url-field .invalid-feedback');
    const findNameValidationMessage = () => wrapper.find('.link-title-field .invalid-feedback');

    it('does not show any validation messages if there are no validation errors', () => {
      factory({ mountFn: shallowMount });

      expect(findUrlValidationMessage().exists()).toBe(false);
      expect(findNameValidationMessage().exists()).toBe(false);
    });

    describe('when two links have the same URLs', () => {
      beforeEach(() => {
        factory({
          linkErrors: {
            [linkId]: { isDuplicate: true },
          },
        });
      });

      it('shows a validation error message', () => {
        expect(findUrlValidationMessage().text()).toBe('This URL already exists.');
      });
    });

    describe('when a URL has a bad format', () => {
      beforeEach(() => {
        factory({
          linkErrors: {
            [linkId]: { isBadFormat: true },
          },
        });
      });

      it('shows a validation error message', () => {
        expect(findUrlValidationMessage().text()).toBe(
          'URL must start with http://, https://, or ftp://',
        );
      });
    });

    describe('when the URL is empty (and the title is not empty)', () => {
      beforeEach(() => {
        factory({
          linkErrors: {
            [linkId]: { isUrlEmpty: true },
          },
        });
      });

      it('shows a validation error message', () => {
        expect(findUrlValidationMessage().text()).toBe('URL is required');
      });
    });

    describe('when the title is empty (and the URL is not empty)', () => {
      beforeEach(() => {
        factory({
          linkErrors: {
            [linkId]: { isNameEmpty: true },
          },
        });
      });

      it('shows a validation error message', () => {
        expect(findNameValidationMessage().text()).toBe('Link title is required');
      });
    });
  });

  describe('remove button state', () => {
    describe('when there is only one link', () => {
      beforeEach(() => {
        factory({
          release: {
            ...release,
            assets: {
              links: release.assets.links.slice(0, 1),
            },
          },
        });
      });

      it('remove asset link button should not be present', () => {
        expect(wrapper.find('.remove-button').exists()).toBe(false);
      });
    });

    describe('when there are multiple links', () => {
      beforeEach(() => {
        factory({
          release: {
            ...release,
            assets: {
              links: release.assets.links.slice(0, 2),
            },
          },
        });
      });

      it('remove asset link button should be visible', () => {
        expect(wrapper.find('.remove-button').exists()).toBe(true);
      });
    });
  });

  describe('empty state', () => {
    describe('when the release fetched from the API has no links', () => {
      beforeEach(() => {
        factory({
          release: {
            ...release,
            assets: {
              links: [],
            },
          },
        });
      });

      it('calls the addEmptyAssetLink store method on creation', () => {
        expect(actions.addEmptyAssetLink).toHaveBeenCalledTimes(1);
      });
    });

    describe('when the release fetched from the API has one link', () => {
      beforeEach(() => {
        factory({
          release: {
            ...release,
            assets: {
              links: release.assets.links.slice(0, 1),
            },
          },
        });
      });

      it('does not call the addEmptyAssetLink store method on creation', () => {
        expect(actions.addEmptyAssetLink).not.toHaveBeenCalled();
      });
    });
  });
});
