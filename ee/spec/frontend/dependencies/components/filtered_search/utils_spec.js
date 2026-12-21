import { OPERATORS_OR } from '~/vue_shared/components/filtered_search_bar/constants';
import {
  isTrackedRefFilterEnabled,
  buildDefaultTrackedRefFilter,
} from 'ee/dependencies/components/filtered_search/utils';

describe('project dependencies filtered search utils', () => {
  const defaultBranchContext = {
    id: 'gid://gitlab/Security::ProjectTrackedContext/23',
    name: 'main',
  };

  const enabledArgs = {
    glFeatures: {
      vulnerabilitiesAcrossContexts: true,
      projectDependencyTrackedRef: true,
    },
    glAbilities: { readAdvancedDependencyManagement: true },
    projectFullPath: 'gitlab-org/my-project',
    defaultBranchContext,
  };

  describe('isTrackedRefFilterEnabled', () => {
    describe('when all conditions are met', () => {
      it('returns true', () => {
        expect(isTrackedRefFilterEnabled(enabledArgs)).toBe(true);
      });
    });

    describe('when called without arguments', () => {
      it('returns false', () => {
        expect(isTrackedRefFilterEnabled()).toBe(false);
      });
    });

    describe.each`
      scenario                                  | overrides
      ${'vulnerabilitiesAcrossContexts is off'} | ${{ glFeatures: { vulnerabilitiesAcrossContexts: false, projectDependencyTrackedRef: true } }}
      ${'projectDependencyTrackedRef is off'}   | ${{ glFeatures: { vulnerabilitiesAcrossContexts: true, projectDependencyTrackedRef: false } }}
      ${'projectFullPath is missing'}           | ${{ projectFullPath: '' }}
      ${'defaultBranchContext is null'}         | ${{ defaultBranchContext: null }}
      ${'the ability is missing'}               | ${{ glAbilities: { readAdvancedDependencyManagement: false } }}
    `('when $scenario', ({ overrides }) => {
      it('returns false', () => {
        expect(isTrackedRefFilterEnabled({ ...enabledArgs, ...overrides })).toBe(false);
      });
    });
  });

  describe('buildDefaultTrackedRefFilter', () => {
    it('builds the default tracked ref filter from the default branch context', () => {
      expect(buildDefaultTrackedRefFilter(defaultBranchContext)).toEqual([
        {
          type: 'trackedRefIds',
          value: {
            data: [{ id: defaultBranchContext.id, name: defaultBranchContext.name }],
            operator: OPERATORS_OR[0].value,
          },
        },
      ]);
    });

    describe.each`
      scenario       | context
      ${'null'}      | ${null}
      ${'undefined'} | ${undefined}
    `('when defaultBranchContext is $scenario', ({ context }) => {
      it('returns an empty array', () => {
        expect(buildDefaultTrackedRefFilter(context)).toEqual([]);
      });
    });
  });
});
