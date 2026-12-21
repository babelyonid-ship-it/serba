import Vue, { nextTick } from 'vue';
import VueApollo from 'vue-apollo';
import { GlSkeletonLoader } from '@gitlab/ui';
import { shallowMount } from '@vue/test-utils';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { createAlert } from '~/alert';
import { confirmAction } from '~/lib/utils/confirm_via_gl_modal/confirm_via_gl_modal';
import ConfigureAttributes from 'ee/security_configuration/components/security_attributes/configure_attributes.vue';
import CategoryList from 'ee/security_configuration/components/security_attributes/category_list.vue';
import CategoryForm from 'ee/security_configuration/components/security_attributes/category_form.vue';
import AttributeDrawer from 'ee/security_configuration/components/security_attributes/attribute_drawer.vue';
import createMockApollo from 'helpers/mock_apollo_helper';
import getSecurityAttributesQuery from 'ee/security_configuration/graphql/security_attributes.query.graphql';
import createSecurityCategoryMutation from 'ee/security_configuration/graphql/security_category_create.mutation.graphql';
import updateSecurityCategoryMutation from 'ee/security_configuration/graphql/security_category_update.mutation.graphql';
import deleteSecurityCategoryMutation from 'ee/security_configuration/graphql/security_category_delete.mutation.graphql';
import createSecurityAttributesMutation from 'ee/security_configuration/graphql/security_attributes_create.mutation.graphql';
import updateSecurityAttributeMutation from 'ee/security_configuration/graphql/security_attribute_update.mutation.graphql';
import deleteSecurityAttributeMutation from 'ee/security_configuration/graphql/security_attribute_delete.mutation.graphql';
import waitForPromises from 'helpers/wait_for_promises';
import { useMockInternalEventsTracking } from 'helpers/tracking_internal_events_helper';
import {
  mockSecurityAttributeCategories,
  mockFailedCategoryCreateResponse,
  mockFailedCategoryUpdateResponse,
  mockFailedAttributeCreateResponse,
  mockFailedAttributeUpdateResponse,
} from './mock_data';

jest.mock('~/vue_shared/plugins/global_toast');
jest.mock('~/lib/utils/confirm_via_gl_modal/confirm_via_gl_modal');
jest.mock('~/alert');

Vue.use(VueApollo);

const firstCategory = mockSecurityAttributeCategories[0];
const secondCategory = mockSecurityAttributeCategories[1];
const mockAttribute = mockSecurityAttributeCategories[0].securityAttributes[0];

describe('Configure attributes', () => {
  let wrapper;

  const findCategoryListSkeleton = () => wrapper.find('[data-testid="category-list-skeleton"]');
  const findCategoryFormSkeleton = () => wrapper.find('[data-testid="category-form-skeleton"]');

  const handlers = {
    getSecurityAttributesQuery: jest.fn().mockResolvedValue({
      data: {
        group: {
          id: 'gid://gitlab/Group/group/1',
          securityCategories: mockSecurityAttributeCategories,
        },
      },
    }),
    createSecurityCategoryMutation: jest.fn().mockResolvedValue({
      data: {
        securityCategoryCreate: {
          securityCategory: mockSecurityAttributeCategories[0],
          errors: [],
        },
      },
    }),
    updateSecurityCategoryMutation: jest.fn().mockResolvedValue({
      data: {
        securityCategoryUpdate: {
          securityCategory: mockSecurityAttributeCategories[0],
          errors: [],
        },
      },
    }),
    deleteSecurityCategoryMutation: jest.fn().mockResolvedValue({
      data: {
        securityCategoryDestroy: {
          deletedCategoryGid: mockSecurityAttributeCategories[0].id,
          deletedAttributesGid: [],
          errors: [],
        },
      },
    }),
    createSecurityAttributesMutation: jest.fn().mockResolvedValue({
      data: {
        securityAttributeCreate: {
          securityAttributes: [
            { ...mockAttribute, editableState: '', securityCategory: { id: 'blah', name: 'blah' } },
          ],
          errors: [],
        },
      },
    }),
    updateSecurityAttributeMutation: jest.fn().mockResolvedValue({
      data: {
        securityAttributeUpdate: {
          securityAttribute: {
            ...mockAttribute,
            editableState: '',
            securityCategory: { id: 'blah', name: 'blah' },
          },
          errors: [],
        },
      },
    }),
    deleteSecurityAttributeMutation: jest.fn().mockResolvedValue({
      data: {
        securityAttributeDestroy: {
          deletedAttributeGid: mockSecurityAttributeCategories[0].securityAttributes[0].id,
          errors: [],
        },
      },
    }),
  };

  const createComponent = (
    requestHandlers = [
      [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
      [createSecurityCategoryMutation, handlers.createSecurityCategoryMutation],
      [updateSecurityCategoryMutation, handlers.updateSecurityCategoryMutation],
      [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
      [createSecurityAttributesMutation, handlers.createSecurityAttributesMutation],
      [updateSecurityAttributeMutation, handlers.updateSecurityAttributeMutation],
      [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
    ],
  ) => {
    confirmAction.mockResolvedValue(true);
    const apolloProvider = createMockApollo(requestHandlers, [], {
      typePolicies: {
        Query: {
          fields: {
            group: {
              merge: true,
            },
          },
        },
      },
    });
    wrapper = shallowMount(ConfigureAttributes, {
      provide: { groupFullPath: 'path/to/group', namespaceId: 'namespace_id' },
      mocks: {
        $toast: {
          show: jest.fn(),
        },
      },
      apolloProvider,
    });
  };

  const { bindInternalEventDocument } = useMockInternalEventsTracking();

  beforeEach(async () => {
    createComponent();
    await waitForPromises();
  });

  it('tracks a page view', () => {
    const { trackEventSpy } = bindInternalEventDocument(wrapper.element);

    expect(trackEventSpy).toHaveBeenCalledWith('view_group_security_attributes', {}, undefined);
  });

  it('queries for the security attribute categories', () => {
    expect(handlers.getSecurityAttributesQuery).toHaveBeenCalledWith({
      fullPath: 'path/to/group',
    });
  });

  it('renders the list of categories', () => {
    expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(false);
    expect(wrapper.findComponent(CategoryList).props()).toStrictEqual({
      securityCategories: mockSecurityAttributeCategories,
      selectedCategory: firstCategory,
    });
  });

  it('changes the selected category on the "select-category" event of the list', async () => {
    expect(wrapper.findComponent(CategoryForm).props('selectedCategory')).toStrictEqual(
      firstCategory,
    );

    wrapper.findComponent(CategoryList).vm.$emit('select-category', secondCategory);
    await nextTick();

    expect(wrapper.findComponent(CategoryForm).props('selectedCategory')).toStrictEqual(
      secondCategory,
    );
  });

  describe('loading state', () => {
    it('shows a skeleton loader in each column while the query is loading', () => {
      createComponent();

      expect(findCategoryListSkeleton().exists()).toBe(true);
      expect(findCategoryFormSkeleton().exists()).toBe(true);
      expect(wrapper.findComponent(CategoryList).exists()).toBe(false);
      expect(wrapper.findComponent(CategoryForm).exists()).toBe(false);
    });

    describe('when the query fails', () => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        createComponent([
          [getSecurityAttributesQuery, jest.fn().mockRejectedValue(new Error('query failed'))],
        ]);
        await waitForPromises();
      });

      it('hides the skeleton loaders, alerts the user and reports the error', () => {
        expect(wrapper.findComponent(GlSkeletonLoader).exists()).toBe(false);
        expect(createAlert).toHaveBeenCalledWith({
          message: 'An error has occurred while loading security categories.',
        });
        expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
      });
    });

    describe('when the group has no categories yet', () => {
      beforeEach(async () => {
        createComponent([
          [
            getSecurityAttributesQuery,
            jest.fn().mockResolvedValue({
              data: {
                group: {
                  id: 'gid://gitlab/Group/group/1',
                  securityCategories: [],
                },
              },
            }),
          ],
        ]);
        await waitForPromises();
      });

      it('hides the skeleton loaders', () => {
        expect(findCategoryListSkeleton().exists()).toBe(false);
        expect(findCategoryFormSkeleton().exists()).toBe(false);
        expect(wrapper.findComponent(CategoryList).exists()).toBe(true);
        expect(wrapper.findComponent(CategoryForm).exists()).toBe(true);
      });
    });

    describe('when the group security categories are null', () => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        createComponent([
          [
            getSecurityAttributesQuery,
            jest.fn().mockResolvedValue({
              data: {
                group: {
                  id: 'gid://gitlab/Group/group/1',
                  securityCategories: null,
                },
              },
            }),
          ],
        ]);
        await waitForPromises();
      });

      it('hides the skeleton loaders without selecting a category or reporting an error', () => {
        expect(findCategoryListSkeleton().exists()).toBe(false);
        expect(findCategoryFormSkeleton().exists()).toBe(false);
        expect(wrapper.findComponent(CategoryForm).props('selectedCategory')).toBeNull();
        expect(createAlert).not.toHaveBeenCalled();
        expect(Sentry.captureException).not.toHaveBeenCalled();
      });

      it('passes an empty list to the category list', () => {
        expect(wrapper.findComponent(CategoryList).props('securityCategories')).toEqual([]);
      });

      it('does not throw in the result handler', () => {
        const { result } = wrapper.vm.$options.apollo.group;

        expect(() =>
          result.call(wrapper.vm, { data: { group: { securityCategories: null } } }),
        ).not.toThrow();
      });
    });

    describe('when the group is null', () => {
      beforeEach(async () => {
        createComponent([
          [getSecurityAttributesQuery, jest.fn().mockResolvedValue({ data: { group: null } })],
        ]);
        await waitForPromises();
      });

      it('renders an empty category list without selecting a category', () => {
        expect(findCategoryListSkeleton().exists()).toBe(false);
        expect(wrapper.findComponent(CategoryList).props('securityCategories')).toEqual([]);
        expect(wrapper.findComponent(CategoryForm).props('selectedCategory')).toBeNull();
      });
    });
  });

  describe('when form emits add-attribute', () => {
    beforeEach(async () => {
      wrapper.vm.$refs.attributeDrawer.open = jest.fn();
      wrapper.findComponent(CategoryForm).vm.$emit('add-attribute');
      await nextTick();
    });

    it('opens the drawer', () => {
      expect(wrapper.vm.$refs.attributeDrawer.open).toHaveBeenCalledWith('add', undefined);
    });
  });

  describe('when form emits edit-attribute', () => {
    beforeEach(async () => {
      wrapper.vm.$refs.attributeDrawer.open = jest.fn();
      wrapper
        .findComponent(CategoryForm)
        .vm.$emit('edit-attribute', mockSecurityAttributeCategories[0].securityAttributes[0]);
      await nextTick();
    });

    it('opens the drawer', () => {
      expect(wrapper.vm.$refs.attributeDrawer.open).toHaveBeenCalledWith(
        'edit',
        expect.objectContaining({ name: 'Business Administrative' }),
      );
    });
  });

  it('calls the category create mutation on save-category without id', async () => {
    const category = { name: 'Category' };
    wrapper.findComponent(CategoryForm).vm.$emit('save-category', category);
    await nextTick();

    expect(handlers.createSecurityCategoryMutation).toHaveBeenCalledWith(
      expect.objectContaining(category),
    );
  });

  describe('when category creation fails', () => {
    describe.each`
      handler                                                          | expectedMessage                                                | sentryReported
      ${jest.fn().mockResolvedValue(mockFailedCategoryCreateResponse)} | ${'Namespace cannot have more than 20 categories'}             | ${false}
      ${jest.fn().mockRejectedValue()}                                 | ${'An error has occurred while saving the security category.'} | ${true}
    `('with $expectedMessage', ({ handler, expectedMessage, sentryReported }) => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        createComponent([
          [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
          [createSecurityCategoryMutation, handler],
          [updateSecurityCategoryMutation, handlers.updateSecurityCategoryMutation],
          [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
          [createSecurityAttributesMutation, handlers.createSecurityAttributesMutation],
          [updateSecurityAttributeMutation, handlers.updateSecurityAttributeMutation],
          [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
        ]);
        await waitForPromises();

        const category = { name: 'Category' };
        wrapper.findComponent(CategoryForm).vm.$emit('save-category', category);
        await waitForPromises();
      });

      it('shows an alert', () => {
        expect(createAlert).toHaveBeenCalledWith({
          message: expectedMessage,
        });
        if (sentryReported) {
          expect(Sentry.captureException).toHaveBeenCalled();
        } else {
          expect(Sentry.captureException).not.toHaveBeenCalled();
        }
      });
    });
  });

  it('queues attributes for a new category and saves them once the category is saved', async () => {
    const category = { name: 'Category' };
    const attribute = { name: 'Attribute' };

    wrapper.vm.selectCategory(null);
    wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
    await nextTick();

    expect(handlers.createSecurityAttributesMutation).not.toHaveBeenCalled();

    wrapper.findComponent(CategoryForm).vm.$emit('save-category', category);
    await waitForPromises();

    expect(handlers.createSecurityCategoryMutation).toHaveBeenCalledWith(
      expect.objectContaining(category),
    );
    expect(handlers.createSecurityAttributesMutation).toHaveBeenCalledWith(
      expect.objectContaining({
        attributes: [attribute],
      }),
    );
  });

  describe('when saving queued attributes of a new category fails', () => {
    const attribute = { name: 'Attribute' };
    let createAttributesHandler;
    let queryCallsBeforeSave;

    const setup = async (attributesHandler) => {
      createAttributesHandler = attributesHandler;
      jest.spyOn(Sentry, 'captureException');
      createComponent([
        [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
        [createSecurityCategoryMutation, handlers.createSecurityCategoryMutation],
        [updateSecurityCategoryMutation, handlers.updateSecurityCategoryMutation],
        [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
        [createSecurityAttributesMutation, createAttributesHandler],
        [updateSecurityAttributeMutation, handlers.updateSecurityAttributeMutation],
        [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
      ]);
      await waitForPromises();

      wrapper.vm.selectCategory(null);
      wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
      await nextTick();

      queryCallsBeforeSave = handlers.getSecurityAttributesQuery.mock.calls.length;
      wrapper.findComponent(CategoryForm).vm.$emit('save-category', { name: 'Category' });
      await waitForPromises();
    };

    it.each`
      response                                                                | message                                           | sentryReported
      ${() => jest.fn().mockResolvedValue(mockFailedAttributeCreateResponse)} | ${'Category cannot have more than 5 attributes.'} | ${false}
      ${() => jest.fn().mockRejectedValue(new Error('Network error'))}        | ${'Network error'}                                | ${true}
    `(
      'alerts "$message", selects the created category and keeps the queue',
      async ({ response, message, sentryReported }) => {
        await setup(response());

        expect(createAlert).toHaveBeenCalledWith({ message });
        expect(Sentry.captureException).toHaveBeenCalledTimes(sentryReported ? 1 : 0);
        expect(wrapper.vm.$toast.show).not.toHaveBeenCalledWith('Category saved');
        expect(handlers.getSecurityAttributesQuery).toHaveBeenCalledTimes(queryCallsBeforeSave + 1);
        expect(wrapper.findComponent(CategoryForm).props('selectedCategory')).toStrictEqual(
          firstCategory,
        );
        expect(wrapper.findComponent(CategoryForm).props('unsavedAttributes')).toEqual([attribute]);
      },
    );

    it('submits the queued attributes on the next save', async () => {
      await setup(jest.fn().mockResolvedValueOnce(mockFailedAttributeCreateResponse));
      createAttributesHandler.mockResolvedValue(await handlers.createSecurityAttributesMutation());
      handlers.createSecurityCategoryMutation.mockClear();
      handlers.updateSecurityCategoryMutation.mockClear();

      wrapper.findComponent(CategoryForm).vm.$emit('save-category', firstCategory);
      await waitForPromises();

      expect(handlers.createSecurityCategoryMutation).not.toHaveBeenCalled();
      expect(handlers.updateSecurityCategoryMutation).toHaveBeenCalled();
      expect(createAttributesHandler).toHaveBeenCalledTimes(2);
      expect(createAttributesHandler).toHaveBeenLastCalledWith(
        expect.objectContaining({ categoryId: firstCategory.id, attributes: [attribute] }),
      );
      expect(wrapper.vm.$toast.show).toHaveBeenCalledWith('Category saved');
      expect(wrapper.findComponent(CategoryForm).props('unsavedAttributes')).toEqual([]);
    });

    it('refetches if the queued attribute request throws on the update path', async () => {
      await setup(jest.fn().mockResolvedValueOnce(mockFailedAttributeCreateResponse));
      createAttributesHandler.mockRejectedValue(new Error('Network error'));
      handlers.getSecurityAttributesQuery.mockClear();

      wrapper.findComponent(CategoryForm).vm.$emit('save-category', firstCategory);
      await waitForPromises();

      expect(handlers.updateSecurityCategoryMutation).toHaveBeenCalled();
      expect(handlers.getSecurityAttributesQuery).toHaveBeenCalledTimes(1);
      expect(wrapper.vm.$toast.show).not.toHaveBeenCalledWith('Category saved');
    });
  });

  it('calls the category update mutation on save-category with id', async () => {
    const category = { id: 'gid://gitlab/SecurityCategory/3', name: 'Category' };
    wrapper.findComponent(CategoryForm).vm.$emit('save-category', category);
    await nextTick();

    expect(handlers.updateSecurityCategoryMutation).toHaveBeenCalledWith(
      expect.objectContaining(category),
    );
  });

  describe('when category update fails', () => {
    describe.each`
      handler                                                          | expectedMessage                                                | sentryReported
      ${jest.fn().mockResolvedValue(mockFailedCategoryUpdateResponse)} | ${'Name has already been taken'}                               | ${false}
      ${jest.fn().mockRejectedValue()}                                 | ${'An error has occurred while saving the security category.'} | ${true}
    `('with $expectedMessage', ({ handler, expectedMessage, sentryReported }) => {
      beforeEach(async () => {
        jest.spyOn(Sentry, 'captureException');
        createComponent([
          [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
          [createSecurityCategoryMutation, handlers.createSecurityCategoryMutation],
          [updateSecurityCategoryMutation, handler],
          [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
          [createSecurityAttributesMutation, handlers.createSecurityAttributesMutation],
          [updateSecurityAttributeMutation, handlers.updateSecurityAttributeMutation],
          [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
        ]);
        await waitForPromises();

        const category = { id: 'gid://gitlab/SecurityCategory/3', name: 'Category' };
        wrapper.findComponent(CategoryForm).vm.$emit('save-category', category);
        await waitForPromises();
      });

      it('shows an alert and no success toast', () => {
        expect(createAlert).toHaveBeenCalledWith({ message: expectedMessage });
        expect(wrapper.vm.$toast.show).not.toHaveBeenCalledWith('Category saved');
        if (sentryReported) {
          expect(Sentry.captureException).toHaveBeenCalled();
        } else {
          expect(Sentry.captureException).not.toHaveBeenCalled();
        }
      });
    });
  });

  it('calls the category delete mutation on delete-category', async () => {
    const category = { id: 'gid://gitlab/SecurityCategory/3', name: 'Category' };
    wrapper.findComponent(CategoryForm).vm.$emit('delete-category', category);
    await waitForPromises();

    expect(handlers.deleteSecurityCategoryMutation).toHaveBeenCalledWith({ id: category.id });
  });

  it('calls the attribute create mutation on save-attribute without id', async () => {
    const attribute = { name: 'Attribute' };
    wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
    await nextTick();

    expect(handlers.createSecurityAttributesMutation).toHaveBeenCalledWith(
      expect.objectContaining({
        attributes: [attribute],
      }),
    );
  });

  describe('when attribute creation fails', () => {
    describe.each`
      handler                                                                                   | expectedMessage                                                 | sentryReported
      ${jest.fn().mockResolvedValue(mockFailedAttributeCreateResponse)}                         | ${'Category cannot have more than 5 attributes.'}               | ${false}
      ${jest.fn().mockRejectedValue(new Error('Category cannot have more than 5 attributes.'))} | ${'Category cannot have more than 5 attributes.'}               | ${true}
      ${jest.fn().mockRejectedValue(new Error())}                                               | ${'An error has occurred while saving the security attribute.'} | ${true}
    `(
      'with $expectedMessage (Sentry reported: $sentryReported)',
      ({ handler, expectedMessage, sentryReported }) => {
        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          createComponent([
            [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
            [createSecurityCategoryMutation, handlers.createSecurityCategoryMutation],
            [updateSecurityCategoryMutation, handlers.updateSecurityCategoryMutation],
            [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
            [createSecurityAttributesMutation, handler],
            [updateSecurityAttributeMutation, handlers.updateSecurityAttributeMutation],
            [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
          ]);

          await waitForPromises();

          const attribute = { name: 'Attribute' };
          wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
          await waitForPromises();
        });

        it('shows an alert', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: expectedMessage,
          });
          if (sentryReported) {
            expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
          } else {
            expect(Sentry.captureException).not.toHaveBeenCalled();
          }
        });
      },
    );
  });

  it('calls the attribute update mutation on save-attribute with id', async () => {
    const attribute = { id: 'gid://gitlab/SecurityAttribute/123', name: 'Attribute' };
    wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
    await nextTick();

    expect(handlers.updateSecurityAttributeMutation).toHaveBeenCalledWith(attribute);
  });

  describe('when attribute update fails', () => {
    describe.each`
      handler                                                                  | expectedMessage                                                 | sentryReported
      ${jest.fn().mockResolvedValue(mockFailedAttributeUpdateResponse)}        | ${'Name has already been taken'}                                | ${false}
      ${jest.fn().mockRejectedValue(new Error('Name has already been taken'))} | ${'Name has already been taken'}                                | ${true}
      ${jest.fn().mockRejectedValue(new Error())}                              | ${'An error has occurred while saving the security attribute.'} | ${true}
    `(
      'with $expectedMessage (Sentry reported: $sentryReported)',
      ({ handler, expectedMessage, sentryReported }) => {
        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          createComponent([
            [getSecurityAttributesQuery, handlers.getSecurityAttributesQuery],
            [createSecurityCategoryMutation, handlers.createSecurityCategoryMutation],
            [updateSecurityCategoryMutation, handlers.updateSecurityCategoryMutation],
            [deleteSecurityCategoryMutation, handlers.deleteSecurityCategoryMutation],
            [createSecurityAttributesMutation, handlers.createSecurityAttributesMutation],
            [updateSecurityAttributeMutation, handler],
            [deleteSecurityAttributeMutation, handlers.deleteSecurityAttributeMutation],
          ]);

          await waitForPromises();

          const attribute = { id: 'gid://gitlab/SecurityAttribute/123', name: 'Attribute' };
          wrapper.findComponent(AttributeDrawer).vm.$emit('save-attribute', attribute);
          await waitForPromises();
        });

        it('shows an alert', () => {
          expect(createAlert).toHaveBeenCalledWith({
            message: expectedMessage,
          });
          if (sentryReported) {
            expect(Sentry.captureException).toHaveBeenCalledWith(expect.any(Error));
          } else {
            expect(Sentry.captureException).not.toHaveBeenCalled();
          }
        });
      },
    );
  });

  it('calls the attribute delete mutation on delete-attribute', async () => {
    const attribute = { id: 'gid://gitlab/SecurityAttribute/123', name: 'Attribute' };
    wrapper.findComponent(CategoryForm).vm.$emit('delete-attribute', attribute);
    await waitForPromises();

    expect(handlers.deleteSecurityAttributeMutation).toHaveBeenCalledWith({ id: attribute.id });
  });

  describe('when ID is not present', () => {
    beforeEach(async () => {
      const attribute = { id: null, name: 'Attribute', description: 'desc' };
      wrapper.findComponent(CategoryForm).vm.$emit('delete-attribute', attribute);
      await waitForPromises();
    });

    it('does not call the attribute delete mutation', () => {
      expect(handlers.deleteSecurityAttributeMutation).not.toHaveBeenCalled();
    });
  });
});
