import Vue from 'vue';
import VueApollo from 'vue-apollo';
import superSidebarDataQuery from '~/super_sidebar/graphql/queries/super_sidebar.query.graphql';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import SidebarMenu from '~/super_sidebar/components/sidebar_menu.vue';
import NavItem from '~/super_sidebar/components/nav_item.vue';
import PinnedSection from '~/super_sidebar/components/pinned_section.vue';
import MenuSection from '~/super_sidebar/components/menu_section.vue';
import { PANELS_WITH_PINS } from '~/super_sidebar/constants';
import { sidebarData, sidebarDataCountResponse } from '../mock_data';

const menuItems = [
  { id: 1, title: 'No subitems' },
  { id: 2, title: 'With subitems', items: [{ id: 21, title: 'Pinned subitem' }] },
  { id: 3, title: 'Empty subitems array', items: [] },
  { id: 4, title: 'Also with subitems', items: [{ id: 41, title: 'Subitem' }] },
];

Vue.use(VueApollo);

describe('EE Sidebar Menu', () => {
  let wrapper;
  let handler;

  const createWrapper = ({ queryHandler = handler, provide = {}, ...extraProps }) => {
    wrapper = shallowMountExtended(SidebarMenu, {
      apolloProvider: createMockApollo([[superSidebarDataQuery, queryHandler]]),
      propsData: {
        items: sidebarData.current_menu_items,
        isLoggedIn: sidebarData.is_logged_in,
        pinnedItemIds: sidebarData.pinned_items,
        panelType: sidebarData.panel_type,
        ...extraProps,
      },
      provide: {
        currentPath: 'group',
        ...provide,
      },
    });
  };

  const findStaticItemsSection = () => wrapper.findByTestId('static-items-section');
  const findStaticItems = () => findStaticItemsSection().findAllComponents(NavItem);
  const findPinnedSection = () => wrapper.findComponent(PinnedSection);
  const findNonStaticItemsSection = () => wrapper.findByTestId('non-static-items-section');
  const findNonStaticItems = () => findNonStaticItemsSection().findAllComponents(NavItem);
  const findNonStaticSectionItems = () =>
    findNonStaticItemsSection().findAllComponents(MenuSection);

  describe('Fetching async nav item pill count', () => {
    handler = jest.fn().mockResolvedValue(
      sidebarDataCountResponse({
        openIssuesCount: 8,
        openMergeRequestsCount: 2,
        openEpicsCount: 1,
      }),
    );

    describe('when there is no `currentPath` prop', () => {
      beforeEach(async () => {
        createWrapper({
          provide: { currentPath: null },
        });
        await waitForPromises();
      });

      it('the query is not called', () => {
        expect(handler).not.toHaveBeenCalled();
      });
    });

    describe('when there is a `currentPath` prop', () => {
      beforeEach(async () => {
        createWrapper({
          provide: {
            currentPath: 'group',
          },
        });
        await waitForPromises();
      });

      it('the query is called', () => {
        expect(handler).toHaveBeenCalled();
      });
    });
  });

  describe('Child components receive correct asyncCount prop', () => {
    const emptyData = {
      data: null,
    };
    const emptyNamespace = {
      data: {
        namespace: null,
      },
    };
    const emptySidebar = {
      data: {
        namespace: {
          id: 'gid://gitlab/Project/11',
          sidebar: null,
          __typename: 'Namespace',
        },
      },
    };

    describe('When the query is successful', () => {
      describe.each`
        component               | panelType              | property       | response          | componentAsyncProp
        ${'static NavItem'}     | ${PANELS_WITH_PINS[0]} | ${'data'}      | ${emptyData}      | ${findStaticItems}
        ${'static NavItem'}     | ${PANELS_WITH_PINS[0]} | ${'namespace'} | ${emptyNamespace} | ${findStaticItems}
        ${'static NavItem'}     | ${PANELS_WITH_PINS[0]} | ${'sidebar'}   | ${emptySidebar}   | ${findStaticItems}
        ${'non-static NavItem'} | ${'explore'}           | ${'data'}      | ${emptyData}      | ${findNonStaticItems}
        ${'non-static NavItem'} | ${'explore'}           | ${'namespace'} | ${emptyNamespace} | ${findNonStaticItems}
        ${'non-static NavItem'} | ${'explore'}           | ${'sidebar'}   | ${emptySidebar}   | ${findNonStaticItems}
        ${'MenuSection'}        | ${PANELS_WITH_PINS[0]} | ${'data'}      | ${emptyData}      | ${findNonStaticSectionItems}
        ${'MenuSection'}        | ${PANELS_WITH_PINS[0]} | ${'namespace'} | ${emptyNamespace} | ${findNonStaticSectionItems}
        ${'MenuSection'}        | ${PANELS_WITH_PINS[0]} | ${'sidebar'}   | ${emptySidebar}   | ${findNonStaticSectionItems}
      `(
        'when `$property` is undefined for `$component`',
        ({ response, panelType, componentAsyncProp }) => {
          beforeEach(async () => {
            handler = jest.fn().mockResolvedValue(response);

            createWrapper({
              items: menuItems,
              panelType,
              handler,
              provide: {
                currentPath: 'group',
              },
            });

            await waitForPromises();
          });

          it('asyncCount prop returns an empty object', () => {
            expect(handler).toHaveBeenCalled();
            expect(componentAsyncProp().wrappers.map((w) => w.props('asyncCount'))[0]).toEqual({});
          });
        },
      );

      describe.each`
        component          | panelType    | property       | response
        ${'PinnedSection'} | ${'project'} | ${'data'}      | ${emptyData}
        ${'PinnedSection'} | ${'project'} | ${'namespace'} | ${emptyNamespace}
        ${'PinnedSection'} | ${'project'} | ${'sidebar'}   | ${emptySidebar}
      `('when `$property` is undefined for `$component`', ({ response, panelType }) => {
        beforeEach(async () => {
          handler = jest.fn().mockResolvedValue(response);

          createWrapper({
            items: menuItems,
            panelType,
            handler,
            provide: {
              currentPath: 'group',
            },
          });

          await waitForPromises();
        });

        it('asyncCount prop returns an empty object', () => {
          expect(handler).toHaveBeenCalled();
          expect(findPinnedSection().props('asyncCount')).toEqual({});
        });
      });

      describe.each`
        component               | panelType              | componentAsyncProp
        ${'static NavItem'}     | ${PANELS_WITH_PINS[0]} | ${findStaticItems}
        ${'non-static NavItem'} | ${'explore'}           | ${findNonStaticItems}
        ${'MenuSection'}        | ${PANELS_WITH_PINS[0]} | ${findNonStaticSectionItems}
      `('when the sidebar object exists for `$component`', ({ panelType, componentAsyncProp }) => {
        beforeEach(async () => {
          handler = jest.fn().mockResolvedValue(
            sidebarDataCountResponse({
              openEpicsCount: 0,
            }),
          );

          createWrapper({
            items: menuItems,
            panelType,
            provide: {
              currentPath: 'group',
            },
          });

          await waitForPromises();
        });

        it('asyncCount prop returns the sidebar object', () => {
          expect(handler).toHaveBeenCalled();
          expect(componentAsyncProp().wrappers.map((w) => w.props('asyncCount'))[0]).toMatchObject({
            openIssuesCount: '8',
            openMergeRequestsCount: '236.5k',
            openEpicsCount: '0',
          });
        });
      });

      describe('when the sidebar object exists for PinnedSection', () => {
        beforeEach(async () => {
          handler = jest.fn().mockResolvedValue(
            sidebarDataCountResponse({
              openEpicsCount: 0,
            }),
          );
          createWrapper({
            items: menuItems,
            panelType: 'project',
            provide: {
              currentPath: 'group',
            },
          });
          await waitForPromises();
        });

        it('asyncCount prop returns the sidebar object for PinnedSection', () => {
          expect(handler).toHaveBeenCalled();
          expect(findPinnedSection().props('asyncCount')).toMatchObject({
            openIssuesCount: '8',
            openMergeRequestsCount: '236.5k',
            openEpicsCount: '0',
          });
        });
      });
    });

    describe('When the query is unsuccessful', () => {
      beforeEach(() => {
        handler = jest.fn().mockRejectedValue();
      });

      describe.each`
        component               | panelType              | componentAsyncProp
        ${'static NavItem'}     | ${PANELS_WITH_PINS[0]} | ${findStaticItems}
        ${'non-static NavItem'} | ${'explore'}           | ${findNonStaticItems}
        ${'MenuSection'}        | ${PANELS_WITH_PINS[0]} | ${findNonStaticSectionItems}
      `('for `$component`', ({ panelType, componentAsyncProp }) => {
        beforeEach(async () => {
          createWrapper({
            items: menuItems,
            panelType,
            handler,
            provide: {
              currentPath: 'group',
            },
          });

          await waitForPromises();
        });

        it('asyncCount prop returns an empty object', () => {
          expect(handler).toHaveBeenCalled();
          expect(componentAsyncProp().wrappers.map((w) => w.props('asyncCount'))[0]).toEqual({});
        });
      });

      describe('for PinnedSection', () => {
        beforeEach(async () => {
          createWrapper({
            items: menuItems,
            panelType: 'project',
            handler,
            provide: {
              currentPath: 'group',
            },
          });
          await waitForPromises();
        });

        it('asyncCount prop returns an empty object', () => {
          expect(handler).toHaveBeenCalled();
          expect(findPinnedSection().props('asyncCount')).toEqual({});
        });
      });
    });
  });
});
