import {
  canDisableAiCatalogItem,
  getAiCatalogItemOwningProjectId,
  getAiCatalogItemOwningProjectName,
  isAiCatalogItemEnabledInGroup,
  isAiCatalogItemInheritedInGroup,
  isAiCatalogItemEnabledInProject,
  isAiCatalogItemEnabledInManagedByProject,
  isAiCatalogItemEnabled,
  isAiCatalogItemOutsideOwningProject,
  showEnableFromGlobalAction,
} from 'ee/ai/catalog/capabilities';
import {
  AI_CATALOG_TYPE_AGENT,
  AI_CATALOG_TYPE_FLOW,
  AI_CATALOG_TYPE_FOUNDATIONAL_AGENT,
  AI_CATALOG_TYPE_THIRD_PARTY_FLOW,
  VISIBILITY_LEVEL_PRIVATE,
  VISIBILITY_LEVEL_RESTRICTED,
  VISIBILITY_LEVEL_PUBLIC,
} from 'ee/ai/catalog/constants';

describe('AI Catalog Capabilities', () => {
  describe('isAiCatalogItemInheritedInGroup', () => {
    it.each`
      consumer                           | expected
      ${{ consumerKind: 'INHERITANCE' }} | ${true}
      ${{ consumerKind: 'DIRECT' }}      | ${false}
      ${{}}                              | ${false}
      ${null}                            | ${false}
    `('returns $expected for $consumer', ({ consumer, expected }) => {
      expect(isAiCatalogItemInheritedInGroup(consumer)).toBe(expected);
    });
  });

  describe('isAiCatalogItemEnabledInGroup', () => {
    describe('when configurationForGroup.enabled is true', () => {
      it('returns true', () => {
        expect(isAiCatalogItemEnabledInGroup({ configurationForGroup: { enabled: true } })).toBe(
          true,
        );
      });
    });

    describe('when configurationForGroup.enabled is false', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInGroup({ configurationForGroup: { enabled: false } })).toBe(
          false,
        );
      });
    });

    describe('when configurationForGroup is missing', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInGroup({})).toBe(false);
      });
    });

    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInGroup(null)).toBe(false);
        expect(isAiCatalogItemEnabledInGroup(undefined)).toBe(false);
      });
    });
  });

  describe('isAiCatalogItemEnabledInProject', () => {
    describe('when configurationForProject.enabled is true', () => {
      it('returns true', () => {
        expect(
          isAiCatalogItemEnabledInProject({ configurationForProject: { enabled: true } }),
        ).toBe(true);
      });
    });

    describe('when configurationForProject.enabled is false', () => {
      it('returns false', () => {
        expect(
          isAiCatalogItemEnabledInProject({ configurationForProject: { enabled: false } }),
        ).toBe(false);
      });
    });

    describe('when configurationForProject is missing', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInProject({})).toBe(false);
      });
    });

    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInProject(null)).toBe(false);
        expect(isAiCatalogItemEnabledInProject(undefined)).toBe(false);
      });
    });
  });

  describe('isAiCatalogItemEnabledInManagedByProject', () => {
    describe('when isEnabledInManagedByProject is true', () => {
      it('returns true', () => {
        expect(
          isAiCatalogItemEnabledInManagedByProject({ isEnabledInManagedByProject: true }),
        ).toBe(true);
      });
    });

    describe('when isEnabledInManagedByProject is false', () => {
      it('returns false', () => {
        expect(
          isAiCatalogItemEnabledInManagedByProject({ isEnabledInManagedByProject: false }),
        ).toBe(false);
      });
    });

    describe('when isEnabledInManagedByProject is missing', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInManagedByProject({})).toBe(false);
      });
    });

    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabledInManagedByProject(null)).toBe(false);
        expect(isAiCatalogItemEnabledInManagedByProject(undefined)).toBe(false);
      });
    });
  });

  describe('isAiCatalogItemEnabled', () => {
    const publicItem = {
      visibility: VISIBILITY_LEVEL_PUBLIC,
      configurationForProject: { enabled: true },
      configurationForGroup: { enabled: false },
    };

    describe('for a public item', () => {
      describe('when isProjectNamespace is true', () => {
        it('reads configurationForProject', () => {
          expect(isAiCatalogItemEnabled(publicItem, { isProjectNamespace: true })).toBe(true);
        });
      });

      describe('when isProjectNamespace is false', () => {
        it('reads configurationForGroup', () => {
          expect(isAiCatalogItemEnabled(publicItem, { isProjectNamespace: false })).toBe(false);
        });
      });

      describe('when isProjectNamespace is not provided', () => {
        it('defaults to group namespace', () => {
          expect(isAiCatalogItemEnabled(publicItem)).toBe(false);
        });
      });
    });

    describe('for a private item', () => {
      // Outside a project namespace (Explore, group) a private item counts as
      // enabled only when it is enabled in its managing project (#599660).
      // Inside a project namespace see the group below (#624376).
      describe.each`
        isEnabledInManagedByProject | isProjectNamespace | expected
        ${true}                     | ${false}           | ${true}
        ${false}                    | ${false}           | ${false}
        ${undefined}                | ${false}           | ${false}
      `(
        'when isEnabledInManagedByProject=$isEnabledInManagedByProject and isProjectNamespace=$isProjectNamespace',
        ({ isEnabledInManagedByProject, isProjectNamespace, expected }) => {
          let item;

          beforeEach(() => {
            item = {
              visibility: VISIBILITY_LEVEL_PRIVATE,
              isEnabledInManagedByProject,
              // legacy fields should be ignored for private items
              configurationForProject: { enabled: false },
              configurationForGroup: { enabled: false },
            };
          });

          it(`returns ${expected}`, () => {
            expect(isAiCatalogItemEnabled(item, { isProjectNamespace })).toBe(expected);
          });
        },
      );

      it('ignores configurationForProject for private items', () => {
        // Outside a project namespace, private items are always evaluated
        // against the owning project via isEnabledInManagedByProject.
        const item = {
          visibility: VISIBILITY_LEVEL_PRIVATE,
          isEnabledInManagedByProject: false,
          configurationForProject: { enabled: true },
        };

        expect(isAiCatalogItemEnabled(item, { isProjectNamespace: false })).toBe(false);
      });

      // In a project namespace, configurationForProject is queried for the
      // project being viewed, so it alone answers "enabled here". The managing
      // project's state must not leak into another project's page.
      describe('in a project namespace', () => {
        describe.each`
          isEnabledInManagedByProject | configurationForProject | expected
          ${true}                     | ${{ enabled: false }}   | ${false}
          ${true}                     | ${null}                 | ${false}
          ${true}                     | ${{ enabled: true }}    | ${true}
          ${false}                    | ${{ enabled: true }}    | ${true}
          ${false}                    | ${{ enabled: false }}   | ${false}
        `(
          'when configurationForProject=$configurationForProject and isEnabledInManagedByProject=$isEnabledInManagedByProject',
          ({ isEnabledInManagedByProject, configurationForProject, expected }) => {
            let item;

            beforeEach(() => {
              item = {
                visibility: VISIBILITY_LEVEL_PRIVATE,
                isEnabledInManagedByProject,
                configurationForProject,
                configurationForGroup: { enabled: true },
              };
            });

            it(`returns ${expected}`, () => {
              expect(isAiCatalogItemEnabled(item, { isProjectNamespace: true })).toBe(expected);
            });
          },
        );

        describe('when viewed from another project', () => {
          let item;

          beforeEach(() => {
            item = {
              visibility: VISIBILITY_LEVEL_PRIVATE,
              isEnabledInManagedByProject: true,
              configurationForProject: null,
            };
          });

          it('does not report the managing project state', () => {
            expect(isAiCatalogItemEnabled(item, { isProjectNamespace: true })).toBe(false);
          });
        });
      });
    });

    describe('for a restricted item', () => {
      const restrictedItem = {
        visibility: VISIBILITY_LEVEL_RESTRICTED,
        isEnabledInManagedByProject: true,
        configurationForProject: { enabled: false },
        configurationForGroup: { enabled: true },
      };

      describe('when in project namespace', () => {
        it('reads configurationForProject (not isEnabledInManagedByProject)', () => {
          expect(isAiCatalogItemEnabled(restrictedItem, { isProjectNamespace: true })).toBe(false);
        });
      });

      describe('when not in project namespace', () => {
        it('reads configurationForGroup', () => {
          expect(isAiCatalogItemEnabled(restrictedItem, { isProjectNamespace: false })).toBe(true);
        });
      });
    });

    describe('when item is null or undefined', () => {
      it('returns false', () => {
        expect(isAiCatalogItemEnabled(null)).toBe(false);
        expect(isAiCatalogItemEnabled(undefined)).toBe(false);
      });
    });

    describe('when configuration is missing on a public item', () => {
      it('returns false', () => {
        expect(
          isAiCatalogItemEnabled(
            { visibility: VISIBILITY_LEVEL_PUBLIC },
            { isProjectNamespace: true },
          ),
        ).toBe(false);
        expect(
          isAiCatalogItemEnabled(
            { visibility: VISIBILITY_LEVEL_PUBLIC },
            { isProjectNamespace: false },
          ),
        ).toBe(false);
      });
    });
  });

  describe('canDisableAiCatalogItem', () => {
    it.each`
      scenario                                    | itemType                              | foundational | isGroupNamespace | expected
      ${'custom agent in a group'}                | ${AI_CATALOG_TYPE_AGENT}              | ${false}     | ${true}          | ${true}
      ${'custom flow in a project'}               | ${AI_CATALOG_TYPE_FLOW}               | ${false}     | ${false}         | ${true}
      ${'foundational agent'}                     | ${AI_CATALOG_TYPE_AGENT}              | ${true}      | ${false}         | ${false}
      ${'synthetic foundational agent'}           | ${AI_CATALOG_TYPE_FOUNDATIONAL_AGENT} | ${false}     | ${false}         | ${false}
      ${'foundational flow in project'}           | ${AI_CATALOG_TYPE_FLOW}               | ${true}      | ${false}         | ${true}
      ${'foundational flow in group'}             | ${AI_CATALOG_TYPE_FLOW}               | ${true}      | ${true}          | ${false}
      ${'foundational external agent in project'} | ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW}   | ${true}      | ${false}         | ${true}
      ${'foundational external agent in group'}   | ${AI_CATALOG_TYPE_THIRD_PARTY_FLOW}   | ${true}      | ${true}          | ${true}
    `(
      'returns $expected for a $scenario',
      ({ itemType, foundational, isGroupNamespace, expected }) => {
        expect(canDisableAiCatalogItem({ itemType, foundational }, { isGroupNamespace })).toBe(
          expected,
        );
      },
    );
  });

  describe('showEnableFromGlobalAction', () => {
    describe('when isGlobalNamespace and item is not foundational', () => {
      it('returns true', () => {
        expect(
          showEnableFromGlobalAction(
            { foundational: false, itemType: AI_CATALOG_TYPE_AGENT },
            { isGlobalNamespace: true },
          ),
        ).toBe(true);
      });
    });

    describe('when not in global namespace', () => {
      it('returns false', () => {
        expect(
          showEnableFromGlobalAction(
            { foundational: false, itemType: AI_CATALOG_TYPE_AGENT },
            { isGlobalNamespace: false },
          ),
        ).toBe(false);
      });
    });

    describe('when item is foundational and not a third-party flow', () => {
      it('returns false', () => {
        expect(
          showEnableFromGlobalAction(
            { foundational: true, itemType: AI_CATALOG_TYPE_FLOW },
            { isGlobalNamespace: true },
          ),
        ).toBe(false);
      });
    });

    describe('when item is foundational but is a third-party flow', () => {
      it('returns true', () => {
        expect(
          showEnableFromGlobalAction(
            { foundational: true, itemType: AI_CATALOG_TYPE_THIRD_PARTY_FLOW },
            { isGlobalNamespace: true },
          ),
        ).toBe(true);
      });
    });
  });

  describe('getAiCatalogItemOwningProjectId', () => {
    it('extracts the numeric project id from a GraphQL global id', () => {
      expect(getAiCatalogItemOwningProjectId({ project: { id: 'gid://gitlab/Project/42' } })).toBe(
        42,
      );
    });

    describe('when the item has no project', () => {
      it('returns null', () => {
        expect(getAiCatalogItemOwningProjectId({})).toBeNull();
        expect(getAiCatalogItemOwningProjectId(null)).toBeNull();
      });
    });

    describe('when the project has no id', () => {
      it('returns null', () => {
        expect(getAiCatalogItemOwningProjectId({ project: { id: null } })).toBeNull();
      });
    });
  });

  describe('getAiCatalogItemOwningProjectName', () => {
    it('returns the project nameWithNamespace', () => {
      expect(
        getAiCatalogItemOwningProjectName({
          project: { nameWithNamespace: 'Group 1 / Project 1' },
        }),
      ).toBe('Group 1 / Project 1');
    });

    describe('when the field is missing', () => {
      it('returns null', () => {
        expect(getAiCatalogItemOwningProjectName({})).toBeNull();
        expect(getAiCatalogItemOwningProjectName(null)).toBeNull();
      });
    });
  });

  describe('isAiCatalogItemOutsideOwningProject', () => {
    const privateItem = {
      visibility: VISIBILITY_LEVEL_PRIVATE,
      project: { id: 'gid://gitlab/Project/42', nameWithNamespace: 'Group 1 / Project 1' },
    };

    it('returns false for public items regardless of namespace', () => {
      expect(
        isAiCatalogItemOutsideOwningProject(
          { ...privateItem, visibility: VISIBILITY_LEVEL_PUBLIC },
          { isProjectNamespace: true, projectId: '99' },
        ),
      ).toBe(false);
    });

    describe('when the item has no owning project id (fail open)', () => {
      it('returns false', () => {
        expect(
          isAiCatalogItemOutsideOwningProject(
            { visibility: VISIBILITY_LEVEL_PRIVATE, project: { id: null } },
            { isProjectNamespace: true, projectId: '99' },
          ),
        ).toBe(false);
      });
    });

    it('returns false for a private item viewed from Explore (not a project namespace)', () => {
      expect(
        isAiCatalogItemOutsideOwningProject(privateItem, {
          isProjectNamespace: false,
          projectId: null,
        }),
      ).toBe(false);
    });

    it('returns false for a private item viewed from a group namespace', () => {
      expect(
        isAiCatalogItemOutsideOwningProject(privateItem, {
          isProjectNamespace: false,
          projectId: null,
        }),
      ).toBe(false);
    });

    it('returns true for a private item viewed from a different project', () => {
      expect(
        isAiCatalogItemOutsideOwningProject(privateItem, {
          isProjectNamespace: true,
          projectId: '99',
        }),
      ).toBe(true);
    });

    it('returns false for a private item viewed from its owning project', () => {
      expect(
        isAiCatalogItemOutsideOwningProject(privateItem, {
          isProjectNamespace: true,
          projectId: '42',
        }),
      ).toBe(false);
    });

    describe('for a restricted item', () => {
      const restrictedItem = {
        visibility: VISIBILITY_LEVEL_RESTRICTED,
        project: { id: 'gid://gitlab/Project/42', nameWithNamespace: 'Group 1 / Project 1' },
      };

      describe('when viewed from a different project', () => {
        it('returns false', () => {
          expect(
            isAiCatalogItemOutsideOwningProject(restrictedItem, {
              isProjectNamespace: true,
              projectId: '99',
            }),
          ).toBe(false);
        });
      });

      describe('when viewed from the owning project', () => {
        it('returns false', () => {
          expect(
            isAiCatalogItemOutsideOwningProject(restrictedItem, {
              isProjectNamespace: true,
              projectId: '42',
            }),
          ).toBe(false);
        });
      });
    });
  });
});
