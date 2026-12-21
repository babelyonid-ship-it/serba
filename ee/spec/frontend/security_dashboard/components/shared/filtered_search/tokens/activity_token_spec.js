import { GlFilteredSearchToken, GlDropdownSectionHeader, GlBadge } from '@gitlab/ui';
import Vue, { nextTick } from 'vue';
import VueRouter from 'vue-router';
import ActivityToken, {
  GROUPS,
} from 'ee/security_dashboard/components/shared/filtered_search/tokens/activity_token.vue';
import {
  DASHBOARD_TYPE_PROJECT,
  DASHBOARD_TYPE_GROUP,
  DASHBOARD_TYPE_INSTANCE,
} from 'ee/security_dashboard/constants';
import SearchSuggestion from 'ee/security_dashboard/components/shared/filtered_search/components/search_suggestion.vue';
import { OPERATORS_OR } from '~/vue_shared/components/filtered_search_bar/constants';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';

Vue.use(VueRouter);

describe('ActivityToken', () => {
  let wrapper;
  let router;
  const originalGon = window.gon;

  const mockConfig = {
    multiSelect: true,
    unique: true,
    operators: OPERATORS_OR,
  };

  const createWrapper = ({
    value = { data: ActivityToken.DEFAULT_VALUES, operator: '||' },
    active = false,
    stubs,
    mountFn = shallowMountExtended,
    provide,
  } = {}) => {
    router = new VueRouter({ mode: 'history' });

    wrapper = mountFn(ActivityToken, {
      router,
      propsData: {
        config: mockConfig,
        value,
        active,
      },
      provide: {
        portalName: 'fake target',
        alignSuggestions: jest.fn(),
        termsAsTokens: () => false,
        dashboardType: DASHBOARD_TYPE_PROJECT,
        duoAgentPlatformAvailable: false,
        ...provide,
      },
      stubs: {
        SearchSuggestion,
        ...stubs,
      },
    });
  };

  const findFilteredSearchToken = () => wrapper.findComponent(GlFilteredSearchToken);
  const isOptionChecked = (v) =>
    wrapper.findComponentByTestId(`suggestion-${v}`).props('selected') === true;

  const clickDropdownItem = async (...ids) => {
    await Promise.all(
      ids.map((id) => {
        findFilteredSearchToken().vm.$emit('select', id);
        return nextTick();
      }),
    );

    findFilteredSearchToken().vm.$emit('complete');
    await nextTick();
  };

  const allOptionsExcept = (value) => {
    const exempt = Array.isArray(value) ? value : [value];

    return GROUPS.flatMap((i) => i.options)
      .map((i) => i.value)
      .filter((i) => !exempt.includes(i));
  };

  describe('default view', () => {
    const findAllBadges = () => wrapper.findAllComponents(GlBadge);
    const createWrapperWithAbility = ({
      resolveVulnerabilityWithAi,
      accessAdvancedVulnerabilityManagement,
      provide = {},
    } = {}) => {
      createWrapper({
        provide: {
          glAbilities: {
            resolveVulnerabilityWithAi,
            accessAdvancedVulnerabilityManagement,
          },

          ...provide,
        },
      });
    };

    afterEach(() => {
      window.gon = originalGon;
    });

    it('shows the label', () => {
      createWrapperWithAbility();
      expect(findFilteredSearchToken().props('value')).toEqual({
        data: ['ALL'],
        operator: '||',
      });
      expect(wrapper.findByTestId('activity-token-placeholder').text()).toBe('All activity');
    });

    it('has a defaultValues function', () => {
      expect(ActivityToken.defaultValues()).toEqual(['STILL_DETECTED']);
    });

    const baseOptions = [
      'All activity',
      'Still detected',
      'No longer detected',
      'Has issue',
      'Does not have issue',
      'Has merge request',
      'Does not have merge request',
      'Has a solution',
      'Does not have a solution',
    ];

    const aiResolutionOptions = [
      'Vulnerability Resolution available',
      'Vulnerability Resolution unavailable',
    ];

    const aiFpOptions = ['False positive', 'Not identified as false positive'];

    const policyViolationOptions = ['Dismissed in MR'];
    const policyActionsOptions = [
      'Dismissed by vulnerability policy',
      'Not dismissed by vulnerability policy',
    ];
    const baseGroupHeaders = ['Detection', 'Issue', 'Merge Request', 'Solution available'];
    const aiResolutionHeaders = ['GitLab Duo resolution'];
    const aiFpHeaders = ['GitLab Duo FP detection'];
    const policyViolationsGroupHeaders = ['Policy violations'];
    const policyActionsGroupHeaders = ['Policy actions'];

    describe.each`
      resolveVulnerabilityWithAi | expectedOptions
      ${true}                    | ${[...baseOptions, ...aiResolutionOptions, ...policyActionsOptions]}
      ${false}                   | ${[...baseOptions, ...policyActionsOptions]}
    `(
      'when resolveVulnerabilityWithAi=$resolveVulnerabilityWithAi',
      ({ resolveVulnerabilityWithAi, expectedOptions }) => {
        beforeEach(() => {
          createWrapperWithAbility({ resolveVulnerabilityWithAi });
        });

        it('shows the dropdown with correct options', () => {
          const findDropdownOptions = () =>
            wrapper.findAllComponents(SearchSuggestion).wrappers.map((c) => c.text());

          expect(findDropdownOptions()).toEqual(expectedOptions);
        });
      },
    );

    describe.each`
      accessAdvancedVulnerabilityManagement | duoAgentPlatformAvailable | expectedOptions
      ${true}                               | ${true}                   | ${[...baseOptions, ...aiFpOptions]}
      ${true}                               | ${false}                  | ${baseOptions}
      ${false}                              | ${true}                   | ${baseOptions}
    `(
      'when accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement and ' +
        'duoAgentPlatformAvailable=$duoAgentPlatformAvailable',
      ({ accessAdvancedVulnerabilityManagement, duoAgentPlatformAvailable, expectedOptions }) => {
        beforeEach(() => {
          createWrapperWithAbility({
            accessAdvancedVulnerabilityManagement,
            provide: {
              duoAgentPlatformAvailable,
              dashboardType: DASHBOARD_TYPE_INSTANCE,
            },
          });
        });

        it('shows the dropdown with correct options', () => {
          const findDropdownOptions = () =>
            wrapper.findAllComponents(SearchSuggestion).wrappers.map((c) => c.text());

          expect(findDropdownOptions()).toEqual(expectedOptions);
        });
      },
    );

    describe.each`
      dashboardType              | accessAdvancedVulnerabilityManagement | expectedOptions
      ${DASHBOARD_TYPE_PROJECT}  | ${true}                               | ${[...baseOptions, ...policyViolationOptions, ...policyActionsOptions]}
      ${DASHBOARD_TYPE_PROJECT}  | ${false}                              | ${[...baseOptions, ...policyActionsOptions]}
      ${DASHBOARD_TYPE_GROUP}    | ${true}                               | ${[...baseOptions, ...policyViolationOptions, ...policyActionsOptions]}
      ${DASHBOARD_TYPE_INSTANCE} | ${true}                               | ${baseOptions}
    `(
      'when dashboardType=$dashboardType and accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement',
      ({ dashboardType, accessAdvancedVulnerabilityManagement, expectedOptions }) => {
        beforeEach(() => {
          createWrapperWithAbility({
            accessAdvancedVulnerabilityManagement,
            provide: { dashboardType },
          });
        });

        it('shows the dropdown with correct options', () => {
          const findDropdownOptions = () =>
            wrapper.findAllComponents(SearchSuggestion).wrappers.map((c) => c.text());

          expect(findDropdownOptions()).toEqual(expectedOptions);
        });
      },
    );

    describe('when both the resolveVulnerabilityWithAi and accessAdvancedVulnerabilityManagement are true', () => {
      const findDropdownOptions = () =>
        wrapper.findAllComponents(SearchSuggestion).wrappers.map((c) => c.text());

      beforeEach(() => {
        createWrapperWithAbility({
          accessAdvancedVulnerabilityManagement: true,
          resolveVulnerabilityWithAi: true,
        });
      });

      it('shows the dropdown with correct options', () => {
        expect(findDropdownOptions()).toEqual([
          ...baseOptions,
          ...aiResolutionOptions,
          ...policyViolationOptions,
          ...policyActionsOptions,
        ]);
      });
    });

    describe.each`
      resolveVulnerabilityWithAi | expectedGroups
      ${true}                    | ${[...baseGroupHeaders, ...aiResolutionHeaders, ...policyActionsGroupHeaders]}
      ${false}                   | ${[...baseGroupHeaders, ...policyActionsGroupHeaders]}
    `(
      'when resolveVulnerabilityWithAi=$resolveVulnerabilityWithAi',
      ({ resolveVulnerabilityWithAi, expectedGroups }) => {
        beforeEach(() => {
          createWrapperWithAbility({ resolveVulnerabilityWithAi });
        });

        it('shows the group headers correctly', () => {
          const findDropdownGroupHeaders = () =>
            wrapper.findAllComponents(GlDropdownSectionHeader).wrappers.map((c) => c.text());

          expect(findDropdownGroupHeaders()).toEqual(expectedGroups);
        });
      },
    );

    describe.each`
      accessAdvancedVulnerabilityManagement | duoAgentPlatformAvailable | expectedGroups
      ${true}                               | ${true}                   | ${[...baseGroupHeaders, ...aiFpHeaders]}
      ${true}                               | ${false}                  | ${baseGroupHeaders}
      ${false}                              | ${true}                   | ${baseGroupHeaders}
    `(
      'when accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement and ' +
        'duoAgentPlatformAvailable=$duoAgentPlatformAvailable',
      ({ accessAdvancedVulnerabilityManagement, duoAgentPlatformAvailable, expectedGroups }) => {
        beforeEach(() => {
          createWrapperWithAbility({
            accessAdvancedVulnerabilityManagement,
            provide: {
              duoAgentPlatformAvailable,
              dashboardType: DASHBOARD_TYPE_INSTANCE,
            },
          });
        });

        it('shows the group headers correctly', () => {
          const findDropdownGroupHeaders = () =>
            wrapper.findAllComponents(GlDropdownSectionHeader).wrappers.map((c) => c.text());

          expect(findDropdownGroupHeaders()).toEqual(expectedGroups);
        });
      },
    );

    describe.each`
      dashboardType              | accessAdvancedVulnerabilityManagement | expectedGroups
      ${DASHBOARD_TYPE_PROJECT}  | ${true}                               | ${[...baseGroupHeaders, ...policyViolationsGroupHeaders, ...policyActionsGroupHeaders]}
      ${DASHBOARD_TYPE_PROJECT}  | ${false}                              | ${[...baseGroupHeaders, ...policyActionsGroupHeaders]}
      ${DASHBOARD_TYPE_GROUP}    | ${true}                               | ${[...baseGroupHeaders, ...policyViolationsGroupHeaders, ...policyActionsGroupHeaders]}
      ${DASHBOARD_TYPE_INSTANCE} | ${true}                               | ${baseGroupHeaders}
    `(
      'when dashboardType=$dashboardType and accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement',
      ({ dashboardType, accessAdvancedVulnerabilityManagement, expectedGroups }) => {
        beforeEach(() => {
          createWrapperWithAbility({
            accessAdvancedVulnerabilityManagement,
            provide: { dashboardType },
          });
        });

        it('shows the correct group headers', () => {
          const findDropdownGroupHeaders = () =>
            wrapper.findAllComponents(GlDropdownSectionHeader).wrappers.map((c) => c.text());

          expect(findDropdownGroupHeaders()).toEqual(expectedGroups);
        });
      },
    );

    it.each`
      dashboardType              | expectedGroups
      ${DASHBOARD_TYPE_PROJECT}  | ${[...baseGroupHeaders, ...policyActionsGroupHeaders]}
      ${DASHBOARD_TYPE_GROUP}    | ${[...baseGroupHeaders, ...policyActionsGroupHeaders]}
      ${DASHBOARD_TYPE_INSTANCE} | ${baseGroupHeaders}
    `(
      'renders policy actions group based on dashboard type',
      ({ dashboardType, expectedGroups }) => {
        createWrapper({ provide: { dashboardType } });

        const findDropdownGroupHeaders = () =>
          wrapper.findAllComponents(GlDropdownSectionHeader).wrappers.map((c) => c.text());

        expect(findDropdownGroupHeaders()).toEqual(expectedGroups);
      },
    );

    describe('when both resolveVulnerabilityWithAi and accessAdvancedVulnerabilityManagement are true', () => {
      const findDropdownGroupHeaders = () =>
        wrapper.findAllComponents(GlDropdownSectionHeader).wrappers.map((c) => c.text());

      beforeEach(() => {
        createWrapperWithAbility({
          accessAdvancedVulnerabilityManagement: true,
          resolveVulnerabilityWithAi: true,
        });
      });

      it('shows the correct group headers', () => {
        expect(findDropdownGroupHeaders()).toEqual([
          ...baseGroupHeaders,
          ...aiResolutionHeaders,
          ...policyViolationsGroupHeaders,
          ...policyActionsGroupHeaders,
        ]);
      });
    });

    describe('badges', () => {
      const defaultBadges = ['check-circle-dashed', 'work-item-issue', 'merge-request', 'bulb'];

      describe.each`
        resolveVulnerabilityWithAi | expectedBadges
        ${true}                    | ${[...defaultBadges, 'tanuki-ai', 'clear-all']}
        ${false}                   | ${[...defaultBadges, 'clear-all']}
      `(
        'when resolveVulnerabilityWithAi=$resolveVulnerabilityWithAi',
        ({ resolveVulnerabilityWithAi, expectedBadges }) => {
          beforeEach(() => {
            createWrapperWithAbility({ resolveVulnerabilityWithAi });
          });

          it('shows the correct badges', () => {
            expect(findAllBadges().wrappers.map((component) => component.props('icon'))).toEqual(
              expectedBadges,
            );
          });
        },
      );

      describe.each`
        accessAdvancedVulnerabilityManagement | expectedBadges
        ${true}                               | ${[...defaultBadges, 'flag', 'clear-all']}
        ${false}                              | ${[...defaultBadges, 'clear-all']}
      `(
        'when accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement',
        ({ accessAdvancedVulnerabilityManagement, expectedBadges }) => {
          beforeEach(() => {
            createWrapperWithAbility({ accessAdvancedVulnerabilityManagement });
          });

          it('shows the correct badges', () => {
            expect(findAllBadges().wrappers.map((component) => component.props('icon'))).toEqual(
              expectedBadges,
            );
          });
        },
      );

      it('shows the policy actions badge', () => {
        createWrapper();

        expect(findAllBadges().wrappers.map((component) => component.props('icon'))).toEqual([
          ...defaultBadges,
          'clear-all',
        ]);
      });

      describe('when resolveVulnerabilityWithAi and accessAdvancedVulnerabilityManagement is true', () => {
        beforeEach(() => {
          createWrapperWithAbility({
            accessAdvancedVulnerabilityManagement: true,
            resolveVulnerabilityWithAi: true,
          });
        });

        it('shows the correct badges', () => {
          expect(findAllBadges().wrappers.map((component) => component.props('icon'))).toEqual([
            'check-circle-dashed',
            'work-item-issue',
            'merge-request',
            'bulb',
            'tanuki-ai',
            'flag',
            'clear-all',
          ]);
        });
      });
    });
  });

  describe('item selection', () => {
    beforeEach(async () => {
      createWrapper({});
      await clickDropdownItem('ALL');
    });

    it('allows multiple selection of items across groups', async () => {
      await clickDropdownItem('HAS_ISSUE', 'HAS_MERGE_REQUEST');

      expect(isOptionChecked('HAS_ISSUE')).toBe(true);
      expect(isOptionChecked('HAS_MERGE_REQUEST')).toBe(true);
      expect(isOptionChecked('ALL')).toBe(false);
    });

    it('allows only one item to be selected within a group', async () => {
      await clickDropdownItem('HAS_ISSUE', 'DOES_NOT_HAVE_ISSUE');

      expect(isOptionChecked('HAS_ISSUE')).toBe(false);
      expect(isOptionChecked('DOES_NOT_HAVE_ISSUE')).toBe(true);
      expect(isOptionChecked('ALL')).toBe(false);
    });

    describe('when "All activity" is selected after other items', () => {
      beforeEach(async () => {
        await clickDropdownItem('HAS_ISSUE', 'HAS_MERGE_REQUEST', 'ALL');
      });

      it('selects only "All activity"', () => {
        allOptionsExcept('ALL').forEach((value) => {
          expect(isOptionChecked(value)).toBe(false);
        });
        expect(isOptionChecked('ALL')).toBe(true);
      });
    });

    describe('when last selected item is deselected', () => {
      beforeEach(async () => {
        // Select and deselect "Has issue"
        await clickDropdownItem('HAS_ISSUE', 'HAS_ISSUE');
      });

      it('selects "All activity"', () => {
        allOptionsExcept('ALL').forEach((value) => {
          expect(isOptionChecked(value)).toBe(false);
        });
        expect(isOptionChecked('ALL')).toBe(true);
      });
    });
  });

  describe('toggle text', () => {
    const findViewSlot = () => wrapper.findAllByTestId('filtered-search-token-segment').at(2);

    beforeEach(async () => {
      createWrapper({ mountFn: mountExtended });

      // Let's set initial state as ALL. It's easier to manipulate because
      // selecting a new value should unselect this value automatically and
      // we can start from an empty state.
      await clickDropdownItem('ALL');
    });

    describe('when only "Has issue" is selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('HAS_ISSUE');
      });

      it('shows "Has issue"', () => {
        expect(findViewSlot().text()).toBe('Has issue');
      });
    });

    describe('when "Has issue" and another option is selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('HAS_ISSUE', 'HAS_MERGE_REQUEST');
      });

      it('shows "Has issue, Has merge request"', () => {
        expect(findViewSlot().text()).toBe('Has issue, Has merge request');
      });
    });

    describe('when more than 2 options are selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('STILL_DETECTED', 'HAS_ISSUE', 'HAS_MERGE_REQUEST');
      });

      it('shows "Still detected, Has issue +1 more"', () => {
        expect(findViewSlot().text()).toBe('Still detected, Has issue +1 more');
      });
    });

    describe('when "All activity" is selected', () => {
      beforeEach(async () => {
        await clickDropdownItem('ALL');
      });

      it('shows "All activity"', () => {
        expect(findViewSlot().text()).toBe('All activity');
      });
    });
  });

  describe('transformFilters', () => {
    const defaultOptions = { dashboardType: DASHBOARD_TYPE_PROJECT };

    afterEach(() => {
      window.gon = originalGon;
    });

    describe('when given an empty array', () => {
      beforeEach(() => {
        window.gon = { abilities: {} };
      });

      it('returns base filters', () => {
        expect(ActivityToken.transformFilters([], defaultOptions)).toEqual({
          hasResolution: undefined,
          hasIssues: undefined,
          hasMergeRequest: undefined,
          hasRemediations: undefined,
        });
      });
    });

    it('sets hasResolution correctly based on filters', () => {
      window.gon = { abilities: {} };

      expect(ActivityToken.transformFilters(['STILL_DETECTED'], defaultOptions).hasResolution).toBe(
        false,
      );

      expect(
        ActivityToken.transformFilters(['NO_LONGER_DETECTED'], defaultOptions).hasResolution,
      ).toBe(true);
    });

    it('sets hasIssues correctly based on filters', () => {
      window.gon = { abilities: {} };

      expect(ActivityToken.transformFilters(['HAS_ISSUE'], defaultOptions).hasIssues).toBe(true);

      expect(
        ActivityToken.transformFilters(['DOES_NOT_HAVE_ISSUE'], defaultOptions).hasIssues,
      ).toBe(false);
    });

    it('sets hasMergeRequest correctly based on filters', () => {
      window.gon = { abilities: {} };

      expect(
        ActivityToken.transformFilters(['HAS_MERGE_REQUEST'], defaultOptions).hasMergeRequest,
      ).toBe(true);

      expect(
        ActivityToken.transformFilters(['DOES_NOT_HAVE_MERGE_REQUEST'], defaultOptions)
          .hasMergeRequest,
      ).toBe(false);
    });

    it('sets hasRemediations correctly based on filters', () => {
      window.gon = { abilities: {} };

      expect(ActivityToken.transformFilters(['HAS_SOLUTION'], defaultOptions).hasRemediations).toBe(
        true,
      );

      expect(
        ActivityToken.transformFilters(['DOES_NOT_HAVE_SOLUTION'], defaultOptions).hasRemediations,
      ).toBe(false);
    });

    describe('AI resolution filter', () => {
      describe('when resolveVulnerabilityWithAi ability is true', () => {
        it('sets hasAiResolution correctly based on filters', () => {
          window.gon = { abilities: { resolveVulnerabilityWithAi: true } };

          expect(
            ActivityToken.transformFilters(['AI_RESOLUTION_AVAILABLE'], defaultOptions)
              .hasAiResolution,
          ).toBe(true);

          expect(
            ActivityToken.transformFilters(['AI_RESOLUTION_UNAVAILABLE'], defaultOptions)
              .hasAiResolution,
          ).toBe(false);
        });
      });

      describe('when resolveVulnerabilityWithAi ability is false', () => {
        let result;

        beforeEach(() => {
          window.gon = { abilities: { resolveVulnerabilityWithAi: false } };
          result = ActivityToken.transformFilters(['AI_RESOLUTION_AVAILABLE'], defaultOptions);
        });

        it('does not include hasAiResolution', () => {
          expect(result).not.toHaveProperty('hasAiResolution');
        });
      });
    });

    describe('AI FP filter', () => {
      describe.each`
        accessAdvancedVulnerabilityManagement | queryParam       | expected
        ${true}                               | ${['AI_FP']}     | ${true}
        ${true}                               | ${['AI_NON_FP']} | ${false}
        ${false}                              | ${['AI_NON_FP']} | ${undefined}
        ${false}                              | ${[]}            | ${undefined}
      `(
        'when accessAdvancedVulnerabilityManagement=$accessAdvancedVulnerabilityManagement and ' +
          'the filter is $queryParam',
        ({ accessAdvancedVulnerabilityManagement, queryParam, expected }) => {
          beforeEach(() => {
            window.gon = {
              abilities: { accessAdvancedVulnerabilityManagement },
            };
          });

          it('sets falsePositive to the expected value', () => {
            expect(ActivityToken.transformFilters(queryParam, defaultOptions).falsePositive).toBe(
              expected,
            );
          });
        },
      );
    });

    describe('policy violation filter', () => {
      describe.each([DASHBOARD_TYPE_PROJECT, DASHBOARD_TYPE_GROUP])(
        'when DISMISSED_IN_MR is in filters and dashboardType is %s',
        (dashboardType) => {
          let result;

          beforeEach(() => {
            window.gon = { abilities: { accessAdvancedVulnerabilityManagement: true } };

            result = ActivityToken.transformFilters(['DISMISSED_IN_MR'], { dashboardType });
          });

          it('includes policyViolations', () => {
            expect(result.policyViolations).toBe('DISMISSED_IN_MR');
          });
        },
      );

      describe('when dashboardType is instance', () => {
        let result;

        beforeEach(() => {
          window.gon = { abilities: { accessAdvancedVulnerabilityManagement: true } };
          result = ActivityToken.transformFilters(['DISMISSED_IN_MR'], {
            dashboardType: DASHBOARD_TYPE_INSTANCE,
          });
        });

        it('does not include policyViolations', () => {
          expect(result).not.toHaveProperty('policyViolations');
        });
      });

      describe('when feature flags are disabled', () => {
        let result;

        beforeEach(() => {
          window.gon = { abilities: { accessAdvancedVulnerabilityManagement: false } };
          result = ActivityToken.transformFilters(['DISMISSED_IN_MR'], defaultOptions);
        });

        it('does not include policyViolations', () => {
          expect(result).not.toHaveProperty('policyViolations');
        });
      });

      describe('when DISMISSED_IN_MR is not in filters', () => {
        let result;

        beforeEach(() => {
          window.gon = { abilities: { accessAdvancedVulnerabilityManagement: true } };
          result = ActivityToken.transformFilters(['HAS_ISSUE'], defaultOptions);
        });

        it('does not include policyViolations', () => {
          expect(result).not.toHaveProperty('policyViolations');
        });
      });
    });

    describe('policy auto-dismiss filter', () => {
      describe('when DISMISSED_BY_POLICY is selected', () => {
        let result;

        beforeEach(() => {
          result = ActivityToken.transformFilters(['DISMISSED_BY_POLICY'], defaultOptions);
        });

        it('includes policyAutoDismissed', () => {
          expect(result.policyAutoDismissed).toBe(true);
        });
      });
    });

    it('handles multiple filters correctly', () => {
      window.gon = { abilities: { resolveVulnerabilityWithAi: true } };

      const result = ActivityToken.transformFilters(
        ['STILL_DETECTED', 'HAS_ISSUE', 'HAS_MERGE_REQUEST', 'AI_RESOLUTION_AVAILABLE'],
        defaultOptions,
      );

      expect(result).toEqual({
        hasResolution: false,
        hasIssues: true,
        hasMergeRequest: true,
        hasRemediations: undefined,
        hasAiResolution: true,
      });
    });
  });

  describe('transformQueryParams', () => {
    describe('when filters is an empty array', () => {
      it('returns "ALL"', () => {
        expect(ActivityToken.transformQueryParams([])).toBe('ALL');
      });
    });

    it('joins the filters in comma-separated string otherwise', () => {
      expect(ActivityToken.transformQueryParams(['NO_LONGER_DETECTED', 'HAS_ISSUE'])).toBe(
        'NO_LONGER_DETECTED,HAS_ISSUE',
      );
    });
  });
});
