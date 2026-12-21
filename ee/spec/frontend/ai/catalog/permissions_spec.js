import { isLoggedIn } from '~/lib/utils/common_utils';
import {
  canAdminItem,
  canAdminAiCatalogItem,
  canCreateAiCatalogAgent,
  canCreateAiCatalogFlow,
  canCreateAiCatalogItem,
  canCreateThirdPartyFlow,
  canEditAiCatalogItem,
  canEditThirdPartyFlow,
  canDuplicateAiCatalogItem,
  canReportAiCatalogItem,
  canDeleteAiCatalogItem,
  canReadMcpServer,
  canEnableAiCatalogItem,
  canEnableAiCatalogItemInCurrentContext,
  canCreateAiFlowTriggers,
  canDeleteAiFlowTriggers,
  canUpdateAiFlowTriggers,
  isItemTypeEnabledInDuoSettings,
  showTypeSelectionInAgentForm,
} from 'ee/ai/catalog/permissions';
import {
  AI_CATALOG_TYPE_AGENT,
  AI_CATALOG_TYPE_FLOW,
  AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
  AI_CATALOG_TYPE_FOUNDATIONAL_AGENT,
  AI_CATALOG_TYPE_SKILL,
  VISIBILITY_LEVEL_PRIVATE,
  VISIBILITY_LEVEL_PUBLIC,
} from 'ee/ai/catalog/constants';

jest.mock('~/lib/utils/common_utils');

describe('AI Catalog Permissions', () => {
  beforeEach(() => {
    isLoggedIn.mockReturnValue(true);
  });

  describe('canAdminItem', () => {
    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(canAdminItem(null)).toBe(false);
        expect(canAdminItem(undefined)).toBe(false);
      });
    });

    describe('when adminAiCatalogItem is false', () => {
      it('returns false', () => {
        expect(canAdminItem({ userPermissions: { adminAiCatalogItem: false } })).toBe(false);
      });
    });

    describe('when adminAiCatalogItem is true', () => {
      it('returns true', () => {
        expect(canAdminItem({ userPermissions: { adminAiCatalogItem: true } })).toBe(true);
      });
    });
  });

  describe('canAdminAiCatalogItem', () => {
    describe('when item has no admin permission', () => {
      it('returns false', () => {
        expect(
          canAdminAiCatalogItem(
            { userPermissions: { adminAiCatalogItem: false } },
            { isGroupNamespace: false },
          ),
        ).toBe(false);
      });
    });

    describe('when isGroupNamespace is true even if permission is granted', () => {
      it('returns false', () => {
        expect(
          canAdminAiCatalogItem(
            { userPermissions: { adminAiCatalogItem: true } },
            { isGroupNamespace: true },
          ),
        ).toBe(false);
      });
    });

    describe('when permission is granted and not in group namespace', () => {
      it('returns true', () => {
        expect(
          canAdminAiCatalogItem(
            { userPermissions: { adminAiCatalogItem: true } },
            { isGroupNamespace: false },
          ),
        ).toBe(true);
      });
    });

    it('defaults isGroupNamespace to false', () => {
      expect(canAdminAiCatalogItem({ userPermissions: { adminAiCatalogItem: true } })).toBe(true);
    });

    it('returns false for a skill', () => {
      expect(
        canAdminAiCatalogItem({
          itemType: AI_CATALOG_TYPE_SKILL,
          userPermissions: { adminAiCatalogItem: true },
        }),
      ).toBe(false);
    });
  });

  describe('canReportAiCatalogItem', () => {
    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canReportAiCatalogItem()).toBe(false);
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canReportAiCatalogItem({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when item null even if permission is true', () => {
      it('returns false', () => {
        expect(
          canReportAiCatalogItem({
            glAbilities: { reportAiCatalogItem: true },
          }),
        ).toBe(false);
      });
    });

    describe('when reportAiCatalogItem is false', () => {
      it('returns false', () => {
        expect(canReportAiCatalogItem({ glAbilities: { reportAiCatalogItem: false } })).toBe(false);
      });
    });

    describe('when item is GitLab-maintained even if permission is true', () => {
      it('returns false', () => {
        expect(
          canReportAiCatalogItem({
            glAbilities: { reportAiCatalogItem: true },
            item: { verificationLevel: 'GITLAB_MAINTAINED' },
          }),
        ).toBe(false);
      });
    });

    describe('when reportAiCatalogItem is true and item is not GitLab-maintained', () => {
      it('returns true', () => {
        expect(
          canReportAiCatalogItem({
            glAbilities: { reportAiCatalogItem: true },
            item: { verificationLevel: 'UNVERIFIED' },
          }),
        ).toBe(true);
      });
    });
  });

  describe('canDeleteAiCatalogItem', () => {
    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canDeleteAiCatalogItem()).toBe(false);
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canDeleteAiCatalogItem({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when forceHardDeleteAiCatalogItem is false', () => {
      it('returns false', () => {
        expect(
          canDeleteAiCatalogItem({ glAbilities: { forceHardDeleteAiCatalogItem: false } }),
        ).toBe(false);
      });
    });

    describe('when forceHardDeleteAiCatalogItem is true', () => {
      it('returns true', () => {
        expect(
          canDeleteAiCatalogItem({ glAbilities: { forceHardDeleteAiCatalogItem: true } }),
        ).toBe(true);
      });
    });
  });

  describe('canReadMcpServer', () => {
    describe('when readAiCatalogMcpServer ability is true', () => {
      it('returns true', () => {
        expect(canReadMcpServer({ glAbilities: { readAiCatalogMcpServer: true } })).toBe(true);
      });
    });

    describe('when readAiCatalogMcpServer ability is false', () => {
      it('returns false', () => {
        expect(canReadMcpServer({ glAbilities: { readAiCatalogMcpServer: false } })).toBe(false);
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canReadMcpServer({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canReadMcpServer()).toBe(false);
      });
    });
  });

  describe('canEditThirdPartyFlow', () => {
    describe('when createAiCatalogThirdPartyFlow ability is true', () => {
      it('returns true', () => {
        expect(
          canEditThirdPartyFlow({
            glAbilities: { createAiCatalogThirdPartyFlow: true },
            glFeatures: {},
          }),
        ).toBe(true);
      });
    });

    describe('when ability is nullish', () => {
      it('uses aiCatalogThirdPartyFlows flag as fallback', () => {
        expect(
          canEditThirdPartyFlow({
            glAbilities: {},
            glFeatures: { aiCatalogThirdPartyFlows: true },
          }),
        ).toBe(true);
      });
    });

    it('does not require aiCatalogCreateThirdPartyFlows flag', () => {
      expect(
        canEditThirdPartyFlow({
          glAbilities: {},
          glFeatures: { aiCatalogThirdPartyFlows: false, aiCatalogCreateThirdPartyFlows: true },
        }),
      ).toBe(false);
    });

    it('ability takes precedence over flags', () => {
      expect(
        canEditThirdPartyFlow({
          glAbilities: { createAiCatalogThirdPartyFlow: false },
          glFeatures: { aiCatalogThirdPartyFlows: true },
        }),
      ).toBe(false);
    });

    describe('when ability is false and flag is false', () => {
      it('returns false', () => {
        expect(
          canEditThirdPartyFlow({
            glAbilities: { createAiCatalogThirdPartyFlow: false },
            glFeatures: { aiCatalogThirdPartyFlows: false },
          }),
        ).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canEditThirdPartyFlow()).toBe(false);
      });
    });
  });

  describe('canCreateThirdPartyFlow', () => {
    describe('when createAiCatalogThirdPartyFlow ability is true', () => {
      it('returns true', () => {
        expect(
          canCreateThirdPartyFlow({
            glAbilities: { createAiCatalogThirdPartyFlow: true },
            glFeatures: {},
          }),
        ).toBe(true);
      });
    });

    describe('when ability is false and no flags are set', () => {
      it('returns false', () => {
        expect(
          canCreateThirdPartyFlow({
            glAbilities: { createAiCatalogThirdPartyFlow: false },
            glFeatures: {},
          }),
        ).toBe(false);
      });
    });

    describe('when ability is null or undefined', () => {
      it('uses feature flags as fallback', () => {
        expect(
          canCreateThirdPartyFlow({
            glAbilities: {},
            glFeatures: { aiCatalogThirdPartyFlows: true, aiCatalogCreateThirdPartyFlows: true },
          }),
        ).toBe(true);
      });
    });

    describe('when ability is nullish and only one flag is true', () => {
      it('returns false', () => {
        expect(
          canCreateThirdPartyFlow({
            glAbilities: {},
            glFeatures: { aiCatalogThirdPartyFlows: true, aiCatalogCreateThirdPartyFlows: false },
          }),
        ).toBe(false);
        expect(
          canCreateThirdPartyFlow({
            glAbilities: {},
            glFeatures: { aiCatalogThirdPartyFlows: false, aiCatalogCreateThirdPartyFlows: true },
          }),
        ).toBe(false);
      });
    });

    it('ability takes precedence over flags', () => {
      expect(
        canCreateThirdPartyFlow({
          glAbilities: { createAiCatalogThirdPartyFlow: false },
          glFeatures: { aiCatalogThirdPartyFlows: true, aiCatalogCreateThirdPartyFlows: true },
        }),
      ).toBe(false);
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canCreateThirdPartyFlow()).toBe(false);
      });
    });
  });

  describe('showTypeSelectionInAgentForm', () => {
    // Detailed flag/ability rules are covered by canEditThirdPartyFlow and
    // canCreateThirdPartyFlow specs. These tests only verify the dispatch
    // behavior between the two permission helpers.
    it('delegates based on isEditMode', () => {
      // Input where edit and create diverge: only aiCatalogThirdPartyFlows
      // is set (edit: true, create needs both flags: false).
      const opts = {
        glAbilities: {},
        glFeatures: { aiCatalogThirdPartyFlows: true },
      };

      expect(showTypeSelectionInAgentForm({ isEditMode: true, ...opts })).toBe(true);
      expect(showTypeSelectionInAgentForm({ isEditMode: false, ...opts })).toBe(false);
    });

    describe('when isEditMode is omitted', () => {
      it('defaults isEditMode to false', () => {
        expect(
          showTypeSelectionInAgentForm({
            glAbilities: {},
            glFeatures: { aiCatalogThirdPartyFlows: true },
          }),
        ).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(showTypeSelectionInAgentForm()).toBe(false);
      });
    });
  });

  describe('canCreateAiCatalogItem', () => {
    describe('when isGlobalNamespace is true', () => {
      it('returns true', () => {
        expect(canCreateAiCatalogItem({ isGlobalNamespace: true })).toBe(true);
        expect(
          canCreateAiCatalogItem({
            isGlobalNamespace: true,
            glAbilities: { adminAiCatalogItem: false },
          }),
        ).toBe(true);
      });
    });

    describe('when isGlobalNamespace is false or not provided', () => {
      describe('when glAbilities.adminAiCatalogItem is false', () => {
        it('returns false', () => {
          expect(canCreateAiCatalogItem({ glAbilities: { adminAiCatalogItem: false } })).toBe(
            false,
          );
          expect(canCreateAiCatalogItem({})).toBe(false);
        });
      });

      describe('when glAbilities.adminAiCatalogItem is true', () => {
        it('returns true', () => {
          expect(canCreateAiCatalogItem({ glAbilities: { adminAiCatalogItem: true } })).toBe(true);
        });
      });
    });
  });

  describe('canCreateAiCatalogAgent', () => {
    describe('when createAiCatalogAgent ability is true', () => {
      it('returns true', () => {
        expect(canCreateAiCatalogAgent({ glAbilities: { createAiCatalogAgent: true } })).toBe(true);
      });
    });

    describe('when createAiCatalogThirdPartyFlow ability is true', () => {
      it('returns true', () => {
        expect(
          canCreateAiCatalogAgent({ glAbilities: { createAiCatalogThirdPartyFlow: true } }),
        ).toBe(true);
      });
    });

    describe('when both abilities are true', () => {
      it('returns true', () => {
        expect(
          canCreateAiCatalogAgent({
            glAbilities: { createAiCatalogAgent: true, createAiCatalogThirdPartyFlow: true },
          }),
        ).toBe(true);
      });
    });

    describe('when both abilities are false', () => {
      it('returns false', () => {
        expect(
          canCreateAiCatalogAgent({
            glAbilities: { createAiCatalogAgent: false, createAiCatalogThirdPartyFlow: false },
          }),
        ).toBe(false);
      });
    });

    describe('when both abilities are missing', () => {
      it('returns false', () => {
        expect(canCreateAiCatalogAgent({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canCreateAiCatalogAgent()).toBe(false);
      });
    });
  });

  describe('canCreateAiCatalogFlow', () => {
    describe('when createAiCatalogFlow ability is true', () => {
      it('returns true', () => {
        expect(canCreateAiCatalogFlow({ glAbilities: { createAiCatalogFlow: true } })).toBe(true);
      });
    });

    describe('when createAiCatalogFlow ability is false', () => {
      it('returns false', () => {
        expect(canCreateAiCatalogFlow({ glAbilities: { createAiCatalogFlow: false } })).toBe(false);
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canCreateAiCatalogFlow({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canCreateAiCatalogFlow()).toBe(false);
      });
    });
  });

  describe('canDuplicateAiCatalogItem', () => {
    it('returns false for a skill', () => {
      expect(
        canDuplicateAiCatalogItem(
          { itemType: AI_CATALOG_TYPE_SKILL, userPermissions: { adminAiCatalogItem: true } },
          { isGlobalNamespace: false, isGroupNamespace: false },
        ),
      ).toBe(false);
    });

    describe('when user is not logged in', () => {
      beforeEach(() => {
        isLoggedIn.mockReturnValue(false);
      });

      it('returns false', () => {
        expect(
          canDuplicateAiCatalogItem(
            {
              itemType: AI_CATALOG_TYPE_AGENT,
              userPermissions: { adminAiCatalogItem: true },
            },
            { isGlobalNamespace: true },
          ),
        ).toBe(false);
      });
    });

    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(canDuplicateAiCatalogItem(null)).toBe(false);
        expect(canDuplicateAiCatalogItem(undefined)).toBe(false);
      });
    });

    it.each`
      isGlobalNamespace | adminPermission | expected
      ${true}           | ${false}        | ${true}
      ${true}           | ${true}         | ${true}
      ${false}          | ${false}        | ${false}
      ${false}          | ${true}         | ${true}
    `(
      'with isGlobalNamespace = $isGlobalNamespace and adminAiCatalogItem = $adminPermission returns $expected',
      ({ isGlobalNamespace, adminPermission, expected }) => {
        expect(
          canDuplicateAiCatalogItem(
            {
              itemType: AI_CATALOG_TYPE_AGENT,
              userPermissions: { adminAiCatalogItem: adminPermission },
            },
            { isGlobalNamespace },
          ),
        ).toBe(expected);
      },
    );

    describe('when itemType is THIRD_PARTY_FLOW', () => {
      it.each`
        isGlobalNamespace | createAbility | adminPermission | expected
        ${false}          | ${false}      | ${true}         | ${false}
        ${false}          | ${true}       | ${true}         | ${true}
        ${true}           | ${true}       | ${false}        | ${true}
        ${true}           | ${false}      | ${false}        | ${false}
      `(
        'with isGlobalNamespace = $isGlobalNamespace, createAiCatalogThirdPartyFlow = $createAbility, and adminAiCatalogItem = $adminPermission returns $expected',
        ({ isGlobalNamespace, createAbility, adminPermission, expected }) => {
          expect(
            canDuplicateAiCatalogItem(
              {
                itemType: AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
                userPermissions: { adminAiCatalogItem: adminPermission },
              },
              {
                isGlobalNamespace,
                glAbilities: { createAiCatalogThirdPartyFlow: createAbility },
              },
            ),
          ).toBe(expected);
        },
      );

      describe('when glAbilities is not set', () => {
        it('uses glFeatures as fallback', () => {
          expect(
            canDuplicateAiCatalogItem(
              {
                itemType: AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
                userPermissions: { adminAiCatalogItem: true },
              },
              {
                isGlobalNamespace: false,
                glFeatures: {
                  aiCatalogThirdPartyFlows: true,
                  aiCatalogCreateThirdPartyFlows: true,
                },
              },
            ),
          ).toBe(true);
        });
      });
    });

    describe('when itemType is FLOW and item is foundational', () => {
      it.each`
        isGlobalNamespace | adminPermission
        ${true}           | ${true}
        ${true}           | ${false}
        ${false}          | ${true}
        ${false}          | ${false}
      `(
        'returns false with isGlobalNamespace = $isGlobalNamespace and adminAiCatalogItem = $adminPermission',
        ({ isGlobalNamespace, adminPermission }) => {
          expect(
            canDuplicateAiCatalogItem(
              {
                itemType: AI_CATALOG_TYPE_FLOW,
                foundational: true,
                userPermissions: { adminAiCatalogItem: adminPermission },
              },
              { isGlobalNamespace },
            ),
          ).toBe(false);
        },
      );
    });

    describe('when itemType is FOUNDATIONAL_AGENT', () => {
      it.each`
        isGlobalNamespace | adminPermission
        ${true}           | ${true}
        ${true}           | ${false}
        ${false}          | ${true}
        ${false}          | ${false}
      `(
        'returns false with isGlobalNamespace = $isGlobalNamespace and adminAiCatalogItem = $adminPermission',
        ({ isGlobalNamespace, adminPermission }) => {
          expect(
            canDuplicateAiCatalogItem(
              {
                itemType: AI_CATALOG_TYPE_FOUNDATIONAL_AGENT,
                userPermissions: { adminAiCatalogItem: adminPermission },
              },
              { isGlobalNamespace },
            ),
          ).toBe(false);
        },
      );
    });

    describe.each`
      itemType
      ${AI_CATALOG_TYPE_AGENT}
      ${AI_CATALOG_TYPE_FLOW}
    `('when itemType is $itemType', ({ itemType }) => {
      it('ignores glAbilities and glFeatures', () => {
        expect(
          canDuplicateAiCatalogItem(
            {
              itemType,
              userPermissions: { adminAiCatalogItem: true },
            },
            {
              isGlobalNamespace: false,
              glAbilities: { createAiCatalogThirdPartyFlow: false },
              glFeatures: { aiCatalogThirdPartyFlows: false },
            },
          ),
        ).toBe(true);
      });
    });

    describe('when isGlobalNamespace is not provided', () => {
      it('defaults isGlobalNamespace to false', () => {
        expect(
          canDuplicateAiCatalogItem({
            itemType: AI_CATALOG_TYPE_AGENT,
            userPermissions: { adminAiCatalogItem: false },
          }),
        ).toBe(false);
      });
    });

    it('defaults glAbilities and glFeatures to empty objects', () => {
      expect(
        canDuplicateAiCatalogItem(
          {
            itemType: AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
            userPermissions: { adminAiCatalogItem: true },
          },
          { isGlobalNamespace: false },
        ),
      ).toBe(false);
    });
  });

  describe('canEditAiCatalogItem', () => {
    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(canEditAiCatalogItem(null)).toBe(false);
        expect(canEditAiCatalogItem(undefined)).toBe(false);
      });
    });

    describe('when item has no userPermissions', () => {
      it('returns false', () => {
        expect(canEditAiCatalogItem({})).toBe(false);
        expect(canEditAiCatalogItem({ userPermissions: null })).toBe(false);
      });
    });

    describe('when adminAiCatalogItem is false', () => {
      it('returns false', () => {
        expect(
          canEditAiCatalogItem({
            userPermissions: { adminAiCatalogItem: false },
          }),
        ).toBe(false);
      });
    });

    describe('when adminAiCatalogItem is true', () => {
      it('returns true', () => {
        expect(
          canEditAiCatalogItem({
            userPermissions: { adminAiCatalogItem: true },
          }),
        ).toBe(true);
      });
    });

    describe('when adminAiCatalogItem is missing', () => {
      it('returns false', () => {
        expect(
          canEditAiCatalogItem({
            userPermissions: { otherPermission: true },
          }),
        ).toBe(false);
      });
    });

    it('handles items with additional properties', () => {
      expect(
        canEditAiCatalogItem({
          id: '123',
          name: 'Test Agent',
          userPermissions: { adminAiCatalogItem: true },
        }),
      ).toBe(true);
    });
  });

  describe('canEnableAiCatalogItem', () => {
    describe('when isGlobalNamespace is true', () => {
      describe('when user is maintainer of at least one project', () => {
        it('returns true', () => {
          expect(
            canEnableAiCatalogItem({
              projectsIsUserMaintainer: [{ id: '1' }],
              isGlobalNamespace: true,
            }),
          ).toBe(true);
        });
      });

      describe('when user has no maintainer projects', () => {
        it('returns false', () => {
          expect(
            canEnableAiCatalogItem({
              projectsIsUserMaintainer: [],
              isGlobalNamespace: true,
            }),
          ).toBe(false);
        });
      });

      describe('for a private non-restricted item', () => {
        describe('when user can admin the owning project consumer', () => {
          it('returns true', () => {
            expect(
              canEnableAiCatalogItem({
                projectsIsUserMaintainer: [],
                canAdminOwningProjectConsumer: true,
                isGlobalNamespace: true,
                isPrivateNonRestrictedItem: true,
              }),
            ).toBe(true);
          });
        });

        describe('when user cannot admin the owning project consumer', () => {
          it('returns false, even as maintainer elsewhere', () => {
            expect(
              canEnableAiCatalogItem({
                projectsIsUserMaintainer: [{ id: '1' }],
                canAdminOwningProjectConsumer: false,
                isGlobalNamespace: true,
                isPrivateNonRestrictedItem: true,
              }),
            ).toBe(false);
          });
        });
      });
    });

    describe('when isGlobalNamespace is false', () => {
      describe('when canAdminConsumer is true', () => {
        it('returns true', () => {
          expect(
            canEnableAiCatalogItem({
              canAdminConsumer: true,
              isGlobalNamespace: false,
            }),
          ).toBe(true);
        });
      });

      describe('when canAdminConsumer is false', () => {
        it('returns false', () => {
          expect(
            canEnableAiCatalogItem({
              canAdminConsumer: false,
              isGlobalNamespace: false,
            }),
          ).toBe(false);
        });
      });
    });

    it('defaults all options to false/empty', () => {
      expect(canEnableAiCatalogItem()).toBe(false);
    });

    it('returns false for items outside the owning project, regardless of other permissions', () => {
      expect(
        canEnableAiCatalogItem({
          projectsIsUserMaintainer: [{ id: '1' }],
          canAdminConsumer: true,
          isGlobalNamespace: true,
          isOutsideOwningProject: true,
        }),
      ).toBe(false);
      expect(
        canEnableAiCatalogItem({
          canAdminConsumer: true,
          isGlobalNamespace: false,
          isOutsideOwningProject: true,
        }),
      ).toBe(false);
    });
  });

  describe('canEnableAiCatalogItemInCurrentContext', () => {
    const publicItem = { visibility: VISIBILITY_LEVEL_PUBLIC };
    const privateItemFromProject1 = {
      visibility: VISIBILITY_LEVEL_PRIVATE,
      project: { id: 'gid://gitlab/Project/1', nameWithNamespace: 'Group 1 / Project 1' },
    };

    describe('when the user is not logged in', () => {
      beforeEach(() => {
        isLoggedIn.mockReturnValue(false);
      });

      it('returns false', () => {
        expect(canEnableAiCatalogItemInCurrentContext(publicItem, { readAiCatalog: true })).toBe(
          false,
        );
      });
    });

    describe('when readAiCatalog is false', () => {
      it('returns false in global namespace', () => {
        expect(
          canEnableAiCatalogItemInCurrentContext(publicItem, {
            isGlobalNamespace: true,
            readAiCatalog: false,
          }),
        ).toBe(false);
      });
    });

    describe('when the item is already enabled', () => {
      it('returns false in project namespace', () => {
        expect(
          canEnableAiCatalogItemInCurrentContext(publicItem, {
            isProjectNamespace: true,
            isEnabled: true,
            readAiCatalog: true,
          }),
        ).toBe(false);
      });
    });

    it('returns false for a private item viewed from a different project', () => {
      expect(
        canEnableAiCatalogItemInCurrentContext(privateItemFromProject1, {
          isProjectNamespace: true,
          projectId: '99',
          readAiCatalog: true,
        }),
      ).toBe(false);
    });

    it('returns true for a private item viewed from Explore (not gated)', () => {
      expect(
        canEnableAiCatalogItemInCurrentContext(privateItemFromProject1, {
          isGlobalNamespace: true,
          readAiCatalog: true,
        }),
      ).toBe(true);
    });

    it('returns true for a private item viewed from its managing project', () => {
      expect(
        canEnableAiCatalogItemInCurrentContext(privateItemFromProject1, {
          isProjectNamespace: true,
          projectId: '1',
          readAiCatalog: true,
        }),
      ).toBe(true);
    });

    it('returns true for a public item in a namespace with read access', () => {
      expect(
        canEnableAiCatalogItemInCurrentContext(publicItem, {
          isGlobalNamespace: true,
          readAiCatalog: true,
        }),
      ).toBe(true);
    });
  });

  describe('isItemTypeEnabledInDuoSettings', () => {
    describe.each`
      itemType                            | settingKey                    | expected
      ${AI_CATALOG_TYPE_AGENT}            | ${'duoCustomAgentsEnabled'}   | ${true}
      ${AI_CATALOG_TYPE_FLOW}             | ${'duoCustomFlowsEnabled'}    | ${true}
      ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW} | ${'duoExternalAgentsEnabled'} | ${true}
    `('when $settingKey is true for itemType $itemType', ({ itemType, settingKey, expected }) => {
      it(`returns ${expected}`, () => {
        expect(
          isItemTypeEnabledInDuoSettings({
            duoSettings: { [settingKey]: true },
            itemType,
          }),
        ).toBe(expected);
      });
    });

    describe.each`
      itemType                            | settingKey
      ${AI_CATALOG_TYPE_AGENT}            | ${'duoCustomAgentsEnabled'}
      ${AI_CATALOG_TYPE_FLOW}             | ${'duoCustomFlowsEnabled'}
      ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW} | ${'duoExternalAgentsEnabled'}
    `('when $settingKey is false for itemType $itemType', ({ itemType, settingKey }) => {
      it('returns false', () => {
        expect(
          isItemTypeEnabledInDuoSettings({
            duoSettings: { [settingKey]: false },
            itemType,
          }),
        ).toBe(false);
      });
    });

    describe('when duoSettings is empty', () => {
      it.each([AI_CATALOG_TYPE_AGENT, AI_CATALOG_TYPE_FLOW, AI_CATALOG_TYPE_THIRD_PARTY_FLOW])(
        'returns false for itemType %s',
        (itemType) => {
          expect(isItemTypeEnabledInDuoSettings({ duoSettings: {}, itemType })).toBe(false);
        },
      );
    });

    it('returns true for a skill regardless of duoSettings', () => {
      expect(
        isItemTypeEnabledInDuoSettings({ duoSettings: {}, itemType: AI_CATALOG_TYPE_SKILL }),
      ).toBe(true);
    });

    it('returns false for an unknown itemType', () => {
      expect(
        isItemTypeEnabledInDuoSettings({
          duoSettings: {
            duoCustomAgentsEnabled: true,
            duoCustomFlowsEnabled: true,
            duoExternalAgentsEnabled: true,
          },
          itemType: 'unknown_type',
        }),
      ).toBe(false);
    });

    describe('when itemType is null (default)', () => {
      it('returns false', () => {
        expect(
          isItemTypeEnabledInDuoSettings({
            duoSettings: {
              duoCustomAgentsEnabled: true,
              duoCustomFlowsEnabled: true,
              duoExternalAgentsEnabled: true,
            },
          }),
        ).toBe(false);
      });
    });

    describe('when called with an empty object', () => {
      it('returns false', () => {
        expect(isItemTypeEnabledInDuoSettings({})).toBe(false);
      });
    });

    it('only enables the matching itemType', () => {
      const duoSettings = {
        duoCustomAgentsEnabled: true,
        duoCustomFlowsEnabled: false,
        duoExternalAgentsEnabled: false,
      };

      expect(isItemTypeEnabledInDuoSettings({ duoSettings, itemType: AI_CATALOG_TYPE_AGENT })).toBe(
        true,
      );
      expect(isItemTypeEnabledInDuoSettings({ duoSettings, itemType: AI_CATALOG_TYPE_FLOW })).toBe(
        false,
      );
      expect(
        isItemTypeEnabledInDuoSettings({ duoSettings, itemType: AI_CATALOG_TYPE_THIRD_PARTY_FLOW }),
      ).toBe(false);
    });
  });

  describe('canCreateAiFlowTriggers', () => {
    describe('when createAiFlowTrigger ability is true', () => {
      it('returns true', () => {
        expect(canCreateAiFlowTriggers({ glAbilities: { createAiFlowTrigger: true } })).toBe(true);
      });
    });

    describe('when createAiFlowTrigger ability is false', () => {
      it('returns false', () => {
        expect(canCreateAiFlowTriggers({ glAbilities: { createAiFlowTrigger: false } })).toBe(
          false,
        );
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canCreateAiFlowTriggers({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canCreateAiFlowTriggers()).toBe(false);
      });
    });
  });

  describe('canUpdateAiFlowTriggers', () => {
    describe('when updateAiFlowTrigger ability is true', () => {
      it('returns true', () => {
        expect(canUpdateAiFlowTriggers({ glAbilities: { updateAiFlowTrigger: true } })).toBe(true);
      });
    });

    describe('when updateAiFlowTrigger ability is false', () => {
      it('returns false', () => {
        expect(canUpdateAiFlowTriggers({ glAbilities: { updateAiFlowTrigger: false } })).toBe(
          false,
        );
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canUpdateAiFlowTriggers({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canUpdateAiFlowTriggers()).toBe(false);
      });
    });
  });

  describe('canDeleteAiFlowTriggers', () => {
    describe('when deleteAiFlowTrigger ability is true', () => {
      it('returns true', () => {
        expect(canDeleteAiFlowTriggers({ glAbilities: { deleteAiFlowTrigger: true } })).toBe(true);
      });
    });

    describe('when deleteAiFlowTrigger ability is false', () => {
      it('returns false', () => {
        expect(canDeleteAiFlowTriggers({ glAbilities: { deleteAiFlowTrigger: false } })).toBe(
          false,
        );
      });
    });

    describe('when ability is missing', () => {
      it('returns false', () => {
        expect(canDeleteAiFlowTriggers({ glAbilities: {} })).toBe(false);
      });
    });

    describe('when called with no arguments', () => {
      it('defaults to false', () => {
        expect(canDeleteAiFlowTriggers()).toBe(false);
      });
    });
  });
});
