import { GlFormGroup } from '@gitlab/ui';
import MockAdapter from 'axios-mock-adapter';
import { nextTick } from 'vue';
import axios from '~/lib/utils/axios_utils';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import TagFieldNew from '~/releases/components/tag_field_new.vue';
import TagSearch from '~/releases/components/tag_search.vue';
import TagCreate from '~/releases/components/tag_create.vue';
import createStore from '~/releases/stores';
import createEditNewModule from '~/releases/stores/modules/edit_new';
import { CREATE } from '~/releases/stores/modules/edit_new/constants';
import { createRefModule } from '~/vue_shared/components/ref/stores';
import { i18n } from '~/releases/constants';
import setWindowLocation from 'helpers/set_window_location_helper';

const TEST_TAG_NAME = 'test-tag-name';
const TEST_PROJECT_ID = '1234';
const TEST_CREATE_FROM = 'test-create-from';
const NONEXISTENT_TAG_NAME = 'nonexistent-tag';

describe('releases/components/tag_field_new', () => {
  let store;
  let wrapper;
  let mock;
  const closeTagSearch = jest.fn();

  const createComponent = () => {
    wrapper = shallowMountExtended(TagFieldNew, {
      store,
      stubs: {
        GlFormGroup,
        TagSearch: stubComponent(TagSearch, {
          template: '<div><slot v-if="isCreating" name="create"></slot></div>',
          computed: {
            isCreating() {
              return this.$store.getters['editNew/isCreating'];
            },
          },
          methods: { close: closeTagSearch },
        }),
      },
    });
  };

  beforeEach(() => {
    store = createStore({
      modules: {
        editNew: createEditNewModule({
          projectId: TEST_PROJECT_ID,
        }),
        ref: createRefModule(),
      },
    });

    store.state.editNew.createFrom = TEST_CREATE_FROM;
    store.state.editNew.step = CREATE;

    store.state.editNew.release = {
      tagName: TEST_TAG_NAME,
      tagMessage: '',
      assets: {
        links: [],
      },
    };

    mock = new MockAdapter(axios);
    gon.api_version = 'v4';
  });

  afterEach(() => mock.restore());

  const findTagNameFormGroup = () => wrapper.findComponent(GlFormGroup);
  const findTagNameSearch = () => wrapper.findComponent(TagSearch);
  const findTagNameToggleText = () => findTagNameSearch().props('toggleText');
  const findTagNameCreate = () => wrapper.findComponent(TagCreate);

  describe('"Tag name" field', () => {
    describe('when the tag_name query param is present', () => {
      beforeEach(async () => {
        setWindowLocation('?tag_name=v2.1');
        createComponent();
        await nextTick();
      });

      it('sets the tag name from the query param', () => {
        expect(findTagNameToggleText()).toBe('v2.1');
      });
    });

    describe('when the tag_name query param is not present', () => {
      beforeEach(async () => {
        setWindowLocation('');
        createComponent();
        await nextTick();
      });

      it('sets the default tag name', () => {
        expect(findTagNameToggleText()).toBe(TEST_TAG_NAME);
      });
    });

    describe('rendering and behavior', () => {
      beforeEach(() => createComponent());

      it('renders a label', () => {
        expect(findTagNameFormGroup().props().label).toBe('Tag name');
        expect(findTagNameFormGroup().props().optionalText).toBe('(required)');
      });

      it('passes the toggle id, toggle text and header to the tag search', () => {
        expect(findTagNameSearch().props()).toMatchObject({
          toggleId: 'release-tag-name',
          toggleText: TEST_TAG_NAME,
          headerText: 'Create tag',
        });
      });

      it('flips between search and create, passing the searched value', async () => {
        const search = findTagNameSearch();

        expect(findTagNameCreate().exists()).toBe(true);

        await findTagNameCreate().vm.$emit('cancel');

        expect(findTagNameCreate().exists()).toBe(false);
        expect(search.props('headerText')).toBe('Tags');

        await search.vm.$emit('create', TEST_TAG_NAME);

        expect(findTagNameCreate().exists()).toBe(true);
        expect(findTagNameCreate().props('value')).toBe(TEST_TAG_NAME);
      });

      describe('when the user selects a new tag name', () => {
        it("updates the store's release.tagName property", async () => {
          findTagNameCreate().vm.$emit('change', NONEXISTENT_TAG_NAME);
          await findTagNameCreate().vm.$emit('create');
          expect(store.state.editNew.release.tagName).toBe(NONEXISTENT_TAG_NAME);
          expect(findTagNameToggleText()).toBe(NONEXISTENT_TAG_NAME);
        });

        it('closes the dropdown', async () => {
          await findTagNameCreate().vm.$emit('create');

          expect(closeTagSearch).toHaveBeenCalled();
        });
      });

      describe('when the user selects an existing tag name', () => {
        const updatedTagName = 'updated-tag-name';

        beforeEach(async () => {
          await findTagNameCreate().vm.$emit('cancel');
          findTagNameSearch().vm.$emit('select', updatedTagName);
        });

        it("updates the store's release.tagName property", () => {
          expect(store.state.editNew.release.tagName).toBe(updatedTagName);
          expect(findTagNameToggleText()).toBe(updatedTagName);
        });

        it('closes the dropdown', () => {
          expect(closeTagSearch).toHaveBeenCalled();
        });

        it('hides the "Create from" field', () => {
          expect(findTagNameCreate().exists()).toBe(false);
        });

        it('fetches the release notes for the tag', () => {
          const expectedUrl = `/api/v4/projects/1234/repository/tags/${updatedTagName}`;
          expect(mock.history.get).toContainEqual(expect.objectContaining({ url: expectedUrl }));
        });
      });
    });

    describe('validation', () => {
      beforeEach(() => {
        createComponent();
        findTagNameCreate().vm.$emit('cancel');
      });

      /**
       * Utility function to test the visibility of the validation message
       * @param {boolean} isShown Whether or not the message is shown.
       */
      const expectValidationMessageToBeShown = async (isShown) => {
        await nextTick();

        const state = findTagNameFormGroup().props('state');

        expect(state).toBe(!isShown);
      };

      describe('when the user has not yet interacted with the component', () => {
        it('does not display a validation error', async () => {
          await expectValidationMessageToBeShown(false);
        });
      });

      describe('when the user has interacted with the component and the value is not empty', () => {
        it('does not display validation error', async () => {
          findTagNameSearch().vm.$emit('select', 'vTest');
          findTagNameSearch().vm.$emit('hidden');

          await expectValidationMessageToBeShown(false);
        });

        it('displays a validation error if the tag has an associated release', async () => {
          findTagNameSearch().vm.$emit('select', 'vTest');
          findTagNameSearch().vm.$emit('hidden');

          store.state.editNew.existingRelease = {};

          await expectValidationMessageToBeShown(true);
          expect(findTagNameFormGroup().props('invalidFeedback')).toBe(
            i18n.tagIsAlredyInUseMessage,
          );
        });
      });

      describe('when the user has interacted with the component and the value is empty', () => {
        it('displays a validation error', async () => {
          findTagNameSearch().vm.$emit('select', '');
          findTagNameSearch().vm.$emit('hidden');

          await expectValidationMessageToBeShown(true);
          expect(findTagNameFormGroup().props('invalidFeedback')).toContain(
            i18n.tagNameIsRequiredMessage,
          );
        });
      });
    });
  });
});
