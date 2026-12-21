import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlBadge, GlButton, GlCard, GlIcon, GlLink, GlProgressBar } from '@gitlab/ui';
import { GlSingleStat } from '@gitlab/ui/src/charts';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { createMockDirective, getBinding } from 'helpers/vue_mock_directive';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import groupTriageAndRemediationCreditEstimateQuery from 'ee/security_configuration/graphql/scan_profiles/group_triage_and_remediation_credit_estimate.query.graphql';
import EnableScannersReview from 'ee/security_configuration/components/enable_scanners_wizard/review.vue';
import ScannersCard from 'ee/security_configuration/components/enable_scanners_wizard/scanners_card.vue';
import ProfileCard from 'ee/security_configuration/components/enable_scanners_wizard/profile_card.vue';
import RolloutPlan from 'ee/security_configuration/components/enable_scanners_wizard/rollout_plan.vue';
import {
  APPROACH_ADVANCED,
  APPROACH_QUICK,
  ATTACH_MODE_SET,
  ATTACH_MODE_FILL_SCAN_GAPS,
  ATTACH_MODE_FILL_PROFILE_GAPS,
  ATTACH_MODE_REPLACE,
  ATTACH_MODE_OPTIONS,
} from 'ee/security_configuration/components/enable_scanners_wizard/constants';

Vue.use(VueApollo);

describe('EnableScannersReview', () => {
  let wrapper;
  let wizard;
  let creditEstimateHandler;

  const creditEstimateResponse = (estimate) => ({
    data: {
      group: {
        __typename: 'Group',
        id: 'gid://gitlab/Group/1',
        triageAndRemediationCreditEstimate: estimate && {
          __typename: 'TriageAndRemediationCreditEstimate',
          triggers: estimate.map(([triggerType, credits]) => ({
            __typename: 'TriageAndRemediationTriggerCreditEstimate',
            triggerType,
            credits,
          })),
        },
      },
    },
  });

  const selectedItems = [
    { id: 'gid://gitlab/Project/1', name: 'Project 1', group: { name: 'Group A', webPath: '/a' } },
    { id: 'gid://gitlab/Project/2', name: 'Project 2', group: { name: 'Group B', webPath: '/b' } },
    { id: 'gid://gitlab/Project/3', name: 'Project 3', group: { name: 'Group B', webPath: '/b' } },
  ];
  const selectedProfiles = [
    { id: 'gid://gitlab/Security::ScanProfile/1', name: 'SAST Profile', scanType: 'SAST' },
    {
      id: 'gid://gitlab/Security::ScanProfile/2',
      name: 'Secret Detection Profile',
      scanType: 'SECRET_DETECTION',
    },
  ];

  const GlTableLiteStub = {
    props: ['items', 'fields'],
    template: `
      <div>
        <div v-for="(item, index) in items" :key="index">
          <slot v-for="field in fields" :name="'cell(' + field.key + ')'" :item="item" />
        </div>
      </div>
    `,
  };

  const createComponent = ({
    approach = APPROACH_QUICK,
    selectedItems: items = [],
    selectedProfiles: scanners = [],
    areAllItemsSelected = false,
    hasModeStep = false,
    attachMode = ATTACH_MODE_FILL_SCAN_GAPS,
    attachModeProjectCounts = {},
    stubs = { GlTableLite: GlTableLiteStub },
    props = {},
    provide = {},
    handler = jest.fn().mockResolvedValue(creditEstimateResponse(null)),
  } = {}) => {
    creditEstimateHandler = handler;

    wizard = {
      approach,
      selectedItems: items,
      selectedProfiles: scanners,
      areAllItemsSelected,
      hasModeStep,
      attachMode,
      attachModeOptions: ATTACH_MODE_OPTIONS,
      attachModeProjectCounts,
      routes: { items: 'wizard_step_items' },
    };

    wrapper = shallowMountExtended(EnableScannersReview, {
      apolloProvider: createMockApollo([
        [groupTriageAndRemediationCreditEstimateQuery, creditEstimateHandler],
      ]),
      propsData: props,
      provide: {
        groupFullPath: 'group/subgroup',
        wizard,
        ...provide,
        glFeatures: { triageAndRemediationCreditEstimate: true, ...provide.glFeatures },
      },
      directives: { GlTooltip: createMockDirective('gl-tooltip') },
      stubs,
    });
  };

  const findItemsImpactedStat = () => wrapper.findComponentByTestId('items-impacted-stat');
  const findScannersConfiguredStat = () =>
    wrapper.findComponentByTestId('scanners-configured-stat');
  const findItemsTable = () => wrapper.findComponentByTestId('items-table');
  const findScannersCard = () => wrapper.findComponent(ScannersCard);
  const findCreditEstimate = () => wrapper.findByTestId('credit-estimate');
  const findCreditEstimateStat = () => findCreditEstimate().findComponent(GlSingleStat);
  const findSummaryStats = () => wrapper.findByTestId('summary-stats');
  const findCreditEstimateLoading = () => wrapper.findByTestId('credit-estimate-loading');
  const findCreditImpactLoading = () => wrapper.findByTestId('credit-impact-loading');

  describe('summary stats', () => {
    describe('when all items are selected', () => {
      beforeEach(() => createComponent({ areAllItemsSelected: true }));

      it('shows "All" for items impacted', () => {
        expect(findItemsImpactedStat().props('value')).toBe('All');
      });
    });

    it('shows the selected item count for items impacted otherwise', () => {
      createComponent({ selectedItems });

      expect(findItemsImpactedStat().props('value')).toBe('3');
    });

    it('shows the selected scanner count for scanners configured', () => {
      createComponent({ selectedProfiles });

      expect(findScannersConfiguredStat().props('value')).toBe(2);
    });

    describe.each`
      attachMode                    | label
      ${ATTACH_MODE_SET}            | ${'All projects'}
      ${ATTACH_MODE_FILL_SCAN_GAPS} | ${"Projects that don't scan yet"}
      ${ATTACH_MODE_REPLACE}        | ${'Replace existing'}
    `('when the mode is $attachMode', ({ attachMode, label }) => {
      beforeEach(() =>
        createComponent({ areAllItemsSelected: true, hasModeStep: true, attachMode }),
      );

      it(`shows "${label}" for items impacted`, () => {
        expect(findItemsImpactedStat().props('value')).toBe(label);
      });
    });

    describe.each`
      attachModeProjectCounts | value
      ${{ REPLACE: 7 }}       | ${'7'}
      ${{ REPLACE: 1520 }}    | ${'1,520'}
      ${{ REPLACE: 0 }}       | ${'0'}
      ${{ REPLACE: null }}    | ${'Replace existing'}
    `('when the mode counts are $attachModeProjectCounts', ({ attachModeProjectCounts, value }) => {
      beforeEach(() =>
        createComponent({
          areAllItemsSelected: true,
          hasModeStep: true,
          attachMode: ATTACH_MODE_REPLACE,
          attachModeProjectCounts,
        }),
      );

      it(`shows ${value} for items impacted`, () => {
        expect(findItemsImpactedStat().props('value')).toBe(value);
      });
    });

    describe.each`
      counts                                                                    | value
      ${[{ count: 3, isEstimate: false }, { count: 7, isEstimate: false }]}     | ${'7'}
      ${[{ count: 3, isEstimate: false }, { count: 1520, isEstimate: false }]}  | ${'1,520'}
      ${[{ count: 1200, isEstimate: true }, { count: null, isEstimate: true }]} | ${'Up to 1,200'}
      ${[{ count: null, isEstimate: false }]}                                   | ${'Replace existing'}
    `('when the per-scanner counts are $counts', ({ counts, value }) => {
      beforeEach(() =>
        createComponent({
          areAllItemsSelected: true,
          hasModeStep: true,
          attachMode: ATTACH_MODE_REPLACE,
          attachModeProjectCounts: { REPLACE: counts },
        }),
      );

      it(`shows ${value} for items impacted`, () => {
        expect(findItemsImpactedStat().props('value')).toBe(value);
      });
    });
  });

  describe('items card', () => {
    describe('when all items are selected', () => {
      beforeEach(() => createComponent({ areAllItemsSelected: true }));

      it('shows the all uncovered projects message', () => {
        expect(wrapper.text()).toContain('All uncovered projects are selected.');
        expect(findItemsTable().exists()).toBe(false);
      });
    });

    describe.each`
      attachMode                    | message
      ${ATTACH_MODE_SET}            | ${'All projects are selected.'}
      ${ATTACH_MODE_FILL_SCAN_GAPS} | ${"Projects that don't scan yet are selected."}
      ${ATTACH_MODE_REPLACE}        | ${'Projects with an existing profile are selected.'}
    `('when all items are selected and the mode is $attachMode', ({ attachMode, message }) => {
      beforeEach(() =>
        createComponent({ areAllItemsSelected: true, hasModeStep: true, attachMode }),
      );

      it(`shows "${message}"`, () => {
        expect(wrapper.text()).toContain(message);
        expect(wrapper.text()).not.toContain('uncovered');
      });
    });

    it('renders a table row per selected item otherwise', () => {
      createComponent({ selectedItems });

      expect(findItemsTable().props('items')).toBe(selectedItems);
    });

    it('renders — in the group column for a selected subgroup', () => {
      const subgroup = { id: 'gid://gitlab/Group/5', name: 'Subgroup', __typename: 'Group' };
      createComponent({
        selectedItems: [subgroup],
        stubs: {
          GlTableLite: {
            props: ['items', 'fields'],
            template: `
              <div>
                <div v-for="(item, index) in items" :key="index">
                  <slot name="cell(group)" :item="item" />
                </div>
              </div>
            `,
          },
        },
      });

      expect(findItemsTable().text()).toContain('—');
    });

    it('sets the edit button aria-label', () => {
      createComponent({
        approach: APPROACH_ADVANCED,
        stubs: { GlCard, GlTableLite: GlTableLiteStub },
      });

      expect(wrapper.findComponent(GlButton).attributes('aria-label')).toBe('Edit project scope');
    });

    it("links the edit button to the wizard's items step", () => {
      createComponent({
        approach: APPROACH_ADVANCED,
        stubs: { GlCard, GlTableLite: GlTableLiteStub },
      });

      expect(wrapper.findComponent(GlButton).props('to')).toEqual({ name: 'wizard_step_items' });
    });
  });

  describe('scanners card', () => {
    it.each`
      approach             | editable
      ${APPROACH_QUICK}    | ${false}
      ${APPROACH_ADVANCED} | ${true}
    `('sets editable to $editable for the $approach approach', ({ approach, editable }) => {
      createComponent({ approach });

      expect(findScannersCard().props('editable')).toBe(editable);
    });

    it('shows the card the wizard passes', () => {
      createComponent({ approach: APPROACH_ADVANCED, props: { profilesCard: ProfileCard } });

      expect(wrapper.findComponent(ProfileCard).props('editable')).toBe(true);
      expect(findScannersCard().exists()).toBe(false);
    });
  });

  describe('rollout plan', () => {
    it('is hidden by default', () => {
      createComponent({ selectedItems, selectedProfiles });

      expect(wrapper.findComponent(RolloutPlan).exists()).toBe(false);
    });

    it('is shown with showRolloutPlan', () => {
      createComponent({ selectedItems, selectedProfiles, props: { showRolloutPlan: true } });

      expect(wrapper.findComponent(RolloutPlan).exists()).toBe(true);
    });
  });

  describe('credit estimate', () => {
    const triageProfile = {
      id: 'gid://gitlab/Security::ScanProfile/3',
      name: 'Triage Profile',
      scanType: 'TRIAGE_AND_REMEDIATION',
      triggers: ['SAST_FALSE_POSITIVE', 'SAST_VULNERABILITY_RESOLUTION'],
      triggerSettings: [
        {
          triggerType: 'SAST_FALSE_POSITIVE',
          configuration: { __typename: 'SastFalsePositiveConfiguration', severityLevel: 'HIGH' },
        },
      ],
    };

    const createEstimateComponent = (options = {}) =>
      createComponent({
        selectedItems,
        selectedProfiles: [triageProfile],
        props: { showCreditEstimate: true },
        ...options,
      });

    it('shows the credit impact level and disclaimer', async () => {
      createEstimateComponent({
        stubs: { GlCard, GlTableLite: GlTableLiteStub },
        handler: jest.fn().mockResolvedValue(
          creditEstimateResponse([
            ['SAST_FALSE_POSITIVE', 1200],
            ['SAST_VULNERABILITY_RESOLUTION', 345],
          ]),
        ),
      });
      await waitForPromises();

      expect(findCreditEstimate().text()).toContain('Estimated credit usage');
      expect(findCreditEstimateStat().props('value')).toBe('High');
      expect(findCreditEstimate().text()).toContain(
        'Estimate based on current pricing and recent activity. Actual usage might differ.',
      );
      expect(findSummaryStats().classes()).toContain('gl-grid-cols-3');
    });

    it.each`
      credits | level
      ${0}    | ${'-'}
      ${99}   | ${'Low'}
      ${100}  | ${'Medium'}
      ${999}  | ${'Medium'}
      ${1000} | ${'High'}
    `('shows $level impact for $credits credits per month', async ({ credits, level }) => {
      createEstimateComponent({
        handler: jest
          .fn()
          .mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', credits]])),
      });
      await waitForPromises();

      expect(findCreditEstimateStat().props('value')).toBe(level);
    });

    describe('when no capability uses credits automatically', () => {
      beforeEach(async () => {
        createEstimateComponent({
          selectedProfiles: [
            {
              ...triageProfile,
              triggerSettings: [
                {
                  triggerType: 'SAST_FALSE_POSITIVE',
                  configuration: {
                    __typename: 'SastFalsePositiveConfiguration',
                    runMode: 'MANUAL',
                  },
                },
              ],
            },
          ],
          handler: jest.fn().mockResolvedValue(
            creditEstimateResponse([
              ['SAST_FALSE_POSITIVE', 0],
              ['SAST_VULNERABILITY_RESOLUTION', 0],
            ]),
          ),
        });
        await waitForPromises();
      });

      it('shows no impact', () => {
        expect(findCreditEstimateStat().props('value')).toBe('None');
      });
    });

    it('combines the credits of the rated triggers', async () => {
      createEstimateComponent({
        handler: jest.fn().mockResolvedValue(
          creditEstimateResponse([
            ['SAST_FALSE_POSITIVE', 60],
            ['SAST_VULNERABILITY_RESOLUTION', 40],
            ['SBOM_INGESTED', null],
          ]),
        ),
      });
      await waitForPromises();

      expect(findCreditEstimateStat().props('value')).toBe('Medium');
    });

    it('hides the estimate for unrated triggers', async () => {
      createEstimateComponent({
        handler: jest.fn().mockResolvedValue(
          creditEstimateResponse([
            ['SBOM_INGESTED', null],
            ['SAST_FALSE_POSITIVE', null],
          ]),
        ),
      });
      await waitForPromises();

      expect(findCreditEstimate().exists()).toBe(false);
    });

    it('hides the estimate and reports a failed query', async () => {
      const error = new Error('Network error');
      jest.spyOn(Sentry, 'captureException');
      createEstimateComponent({ handler: jest.fn().mockRejectedValue(error) });
      await waitForPromises();

      expect(findCreditEstimate().exists()).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalled();
    });

    it('fetches the estimate for the selected projects', async () => {
      createEstimateComponent();
      await waitForPromises();

      expect(creditEstimateHandler).toHaveBeenCalledWith({
        fullPath: 'group/subgroup',
        projectIds: ['gid://gitlab/Project/1', 'gid://gitlab/Project/2', 'gid://gitlab/Project/3'],
        triggers: [
          {
            triggerType: 'SAST_FALSE_POSITIVE',
            configuration: {
              triageAndRemediation: { sastFalsePositive: { severityLevel: 'HIGH' } },
            },
          },
          { triggerType: 'SAST_VULNERABILITY_RESOLUTION' },
        ],
      });
    });

    describe.each`
      flagEnabled | expectedTriggers
      ${true}     | ${['VULNERABILITY_ENRICHMENT', 'SAST_VULNERABILITY_RESOLUTION']}
      ${false}    | ${['SAST_VULNERABILITY_RESOLUTION']}
    `(
      'when vulnerabilityContextProfileTrigger is $flagEnabled',
      ({ flagEnabled, expectedTriggers }) => {
        beforeEach(async () => {
          createEstimateComponent({
            selectedProfiles: [
              {
                ...triageProfile,
                triggers: ['VULNERABILITY_ENRICHMENT', 'SAST_VULNERABILITY_RESOLUTION'],
              },
            ],
            provide: { glFeatures: { vulnerabilityContextProfileTrigger: flagEnabled } },
          });
          await waitForPromises();
        });

        it(`fetches the estimate for ${expectedTriggers}`, () => {
          expect(creditEstimateHandler).toHaveBeenCalledWith(
            expect.objectContaining({
              triggers: expectedTriggers.map((triggerType) => ({ triggerType })),
            }),
          );
        });
      },
    );

    it.each`
      attachMode                       | modeName
      ${ATTACH_MODE_SET}               | ${'Set'}
      ${ATTACH_MODE_FILL_PROFILE_GAPS} | ${'Fill gaps'}
      ${ATTACH_MODE_REPLACE}           | ${'Replace'}
    `('shows the estimate for the whole group in $modeName mode', async ({ attachMode }) => {
      createEstimateComponent({
        areAllItemsSelected: true,
        hasModeStep: true,
        attachMode,
        handler: jest.fn().mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', 5]])),
      });
      await waitForPromises();

      expect(creditEstimateHandler).toHaveBeenCalledWith(
        expect.objectContaining({ projectIds: null }),
      );
      expect(findCreditEstimate().exists()).toBe(true);
    });

    describe('titles', () => {
      const findCreditImpactCard = () => wrapper.findByTestId('credit-impact');
      const groupEstimateHelp =
        'Estimated as if the profile applied to every project in the group, whichever mode you choose.';

      describe('in quick setup', () => {
        beforeEach(async () => {
          createEstimateComponent({
            areAllItemsSelected: true,
            hasModeStep: true,
            attachMode: ATTACH_MODE_REPLACE,
            stubs: { GlCard, GlTableLite: GlTableLiteStub },
            handler: jest
              .fn()
              .mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', 5]])),
          });
          await waitForPromises();
        });

        it.each`
          card                       | findCard                        | title                                              | infoTestId
          ${'credit usage'}          | ${() => findCreditEstimate()}   | ${'Estimated credit usage for the group'}          | ${'credit-estimate-group-info'}
          ${'credits by capability'} | ${() => findCreditImpactCard()} | ${'Estimated credits by capability for the group'} | ${'credit-impact-group-info'}
        `('shows the $card group title and tooltip', ({ findCard, title, infoTestId }) => {
          const infoButton = wrapper.findComponentByTestId(infoTestId);

          expect(findCard().text()).toContain(title);
          expect(infoButton.attributes('aria-label')).toBe(groupEstimateHelp);
          expect(infoButton.attributes('title')).toBe(groupEstimateHelp);
          expect(getBinding(infoButton.element, 'gl-tooltip')).toBeDefined();
        });
      });

      describe('in advanced setup', () => {
        beforeEach(async () => {
          createEstimateComponent({
            approach: APPROACH_ADVANCED,
            stubs: { GlCard, GlTableLite: GlTableLiteStub },
            handler: jest
              .fn()
              .mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', 5]])),
          });
          await waitForPromises();
        });

        it('keeps the card titles without an info tooltip', () => {
          expect(findCreditEstimate().text()).toContain('Estimated credit usage');
          expect(findCreditEstimate().text()).not.toContain('for the group');
          expect(findCreditImpactCard().text()).toContain('Estimated credits by capability');
          expect(findCreditImpactCard().text()).not.toContain('for the group');
          expect(wrapper.findByTestId('credit-estimate-group-info').exists()).toBe(false);
          expect(wrapper.findByTestId('credit-impact-group-info').exists()).toBe(false);
        });
      });
    });

    it('shows the estimate without a mode step', async () => {
      createEstimateComponent({
        areAllItemsSelected: true,
        hasModeStep: false,
        attachMode: ATTACH_MODE_FILL_PROFILE_GAPS,
        handler: jest.fn().mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', 5]])),
      });
      await waitForPromises();

      expect(creditEstimateHandler).toHaveBeenCalled();
      expect(findCreditEstimate().exists()).toBe(true);
    });

    describe('while the estimate loads', () => {
      beforeEach(() => {
        createEstimateComponent({ handler: jest.fn().mockReturnValue(new Promise(() => {})) });
      });

      it('shows skeletons in place of the estimate cards', () => {
        expect(findCreditEstimate().exists()).toBe(false);
        expect(findCreditEstimateLoading().exists()).toBe(true);
        expect(findCreditImpactLoading().exists()).toBe(true);
      });

      it('keeps room for the estimate in the summary stats', () => {
        expect(findSummaryStats().classes()).toContain('gl-grid-cols-3');
      });
    });

    it('shows the estimate in place of the skeletons', async () => {
      createEstimateComponent({
        handler: jest.fn().mockResolvedValue(creditEstimateResponse([['SAST_FALSE_POSITIVE', 5]])),
      });
      await waitForPromises();

      expect(findCreditEstimateLoading().exists()).toBe(false);
      expect(findCreditImpactLoading().exists()).toBe(false);
      expect(findCreditEstimate().exists()).toBe(true);
      expect(wrapper.findByTestId('credit-impact').exists()).toBe(true);
    });

    describe('without the triage_and_remediation_credit_estimate flag', () => {
      beforeEach(() => {
        createEstimateComponent({
          provide: { glFeatures: { triageAndRemediationCreditEstimate: false } },
        });
      });

      it('fetches no estimate', () => {
        expect(creditEstimateHandler).not.toHaveBeenCalled();
      });

      it('shows no skeletons and two columns', () => {
        expect(findCreditEstimateLoading().exists()).toBe(false);
        expect(findCreditImpactLoading().exists()).toBe(false);
        expect(findSummaryStats().classes()).toContain('gl-grid-cols-2');
      });
    });

    it('hides the estimate for a null result', async () => {
      createEstimateComponent();
      await waitForPromises();

      expect(findCreditEstimate().exists()).toBe(false);
      expect(findSummaryStats().classes()).toContain('gl-grid-cols-2');
    });

    it('hides the estimate for a selected subgroup', async () => {
      createEstimateComponent({
        selectedItems: [{ id: 'gid://gitlab/Group/5', name: 'Subgroup', __typename: 'Group' }],
      });
      await waitForPromises();

      expect(creditEstimateHandler).not.toHaveBeenCalled();
      expect(findCreditEstimate().exists()).toBe(false);
    });

    it('hides the estimate for projects with a subgroup', async () => {
      createEstimateComponent({
        selectedItems: [
          selectedItems[0],
          { id: 'gid://gitlab/Group/5', name: 'Subgroup', __typename: 'Group' },
        ],
      });
      await waitForPromises();

      expect(creditEstimateHandler).not.toHaveBeenCalled();
      expect(findCreditEstimate().exists()).toBe(false);
    });

    it('hides the estimate without showCreditEstimate', async () => {
      createComponent({ selectedItems, selectedProfiles: [triageProfile] });
      await waitForPromises();

      expect(creditEstimateHandler).not.toHaveBeenCalled();
    });
  });

  describe('credit impact card', () => {
    const triageProfile = {
      id: 'gid://gitlab/Security::ScanProfile/3',
      name: 'Triage Profile',
      scanType: 'TRIAGE_AND_REMEDIATION',
      triggers: [
        'VULNERABILITY_ENRICHMENT',
        'SAST_FALSE_POSITIVE',
        'SAST_VULNERABILITY_RESOLUTION',
        'SBOM_INGESTED',
        'SECRET_DETECTION_FALSE_POSITIVE',
      ],
      triggerSettings: [
        {
          triggerType: 'SAST_FALSE_POSITIVE',
          configuration: { __typename: 'SastFalsePositiveConfiguration', severityLevel: 'HIGH' },
        },
        {
          triggerType: 'SECRET_DETECTION_FALSE_POSITIVE',
          configuration: {
            __typename: 'SecretDetectionFalsePositiveConfiguration',
            severityLevel: 'MEDIUM',
          },
        },
      ],
    };

    const CreditImpactTableStub = {
      props: ['items', 'fields'],
      template: `
        <div>
          <div v-for="item in items" :key="item.triggerType" data-testid="credit-impact-row">
            <div v-for="field in fields" :key="field.key">
              <slot :name="'cell(' + field.key + ')'" :item="item">{{ item[field.key] }}</slot>
            </div>
          </div>
          <slot name="custom-foot" />
        </div>
      `,
    };

    const findCreditImpact = () => wrapper.findByTestId('credit-impact');
    const findRows = () =>
      wrapper.findByTestId('credit-impact-table').findAll('[data-testid="credit-impact-row"]');
    const findRow = (index) => findRows().at(index);
    const findEmptyState = () => wrapper.findByTestId('credit-impact-empty');
    const findCreditsUsageLink = () => wrapper.findByTestId('credits-usage-link');

    const createImpactComponent = async ({
      estimate,
      provide,
      profile = triageProfile,
      hasModeStep = false,
    } = {}) => {
      createComponent({
        selectedItems,
        hasModeStep,
        selectedProfiles: [profile],
        props: { showCreditEstimate: true },
        provide,
        stubs: { GlTableLite: CreditImpactTableStub },
        handler: jest.fn().mockResolvedValue(creditEstimateResponse(estimate)),
      });
      await waitForPromises();
    };

    describe('with an estimate', () => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [
            ['SAST_FALSE_POSITIVE', 4928],
            ['VULNERABILITY_ENRICHMENT', 1000],
            ['SAST_VULNERABILITY_RESOLUTION', 0],
            ['SBOM_INGESTED', null],
            ['SECRET_DETECTION_FALSE_POSITIVE', 49],
          ],
        }),
      );

      it('renders a row per capability in the estimate', () => {
        expect(findRows().wrappers.map((row) => row.text())).toEqual([
          expect.stringContaining('Vulnerability context'),
          expect.stringContaining('SAST false positive detection'),
          expect.stringContaining('SAST vulnerability resolution'),
          expect.stringContaining('Dependency scanning auto-remediation'),
          expect.stringContaining('Secret detection false positive detection'),
        ]);
      });

      it('shows what each capability runs on', () => {
        expect(findRow(0).text()).toContain('Projects with recent pushes');
        expect(findRow(1).text()).toContain('New SAST vulnerabilities');
        expect(findRow(2).text()).toContain('New SAST vulnerabilities');
        expect(findRow(3).text()).toContain('New dependency vulnerabilities');
        expect(findRow(4).text()).toContain('New secret detection vulnerabilities');
      });

      it("shows each capability's severity threshold", () => {
        expect(findRow(1).findComponent(GlBadge).text()).toBe('High and above');
        expect(findRow(4).findComponent(GlBadge).text()).toBe('Medium and above');
      });

      it('hides the badge without a severity setting', () => {
        expect(findRow(2).findComponent(GlBadge).exists()).toBe(false);
      });

      it('shows the credits with bars sized to the largest', () => {
        expect(findRow(1).find('[data-testid="credit-impact-credits"]').text()).toBe('4,928');
        expect(findRow(1).findComponent(GlProgressBar).props('value')).toBe(100);
        expect(findRow(4).find('[data-testid="credit-impact-credits"]').text()).toBe('49');
        expect(findRow(4).findComponent(GlProgressBar).props('value')).toBe(4);
      });

      it('shows an empty bar for zero credits', () => {
        expect(findRow(2).find('[data-testid="credit-impact-credits"]').text()).toBe('0');
        expect(findRow(2).findComponent(GlProgressBar).props('value')).toBe(0);
      });

      it('shows a capability with no rate as free', () => {
        expect(findRow(3).find('[data-testid="credit-impact-no-rate"]').text()).toBe(
          "Doesn't use credits",
        );
        expect(findRow(3).findComponent(GlProgressBar).exists()).toBe(false);
      });

      it('shows the vulnerability context row', () => {
        expect(findRow(0).findComponent(GlIcon).props('name')).toBe('bulb');
        expect(findRow(0).find('[data-testid="credit-impact-credits"]').text()).toBe('1,000');
      });

      it('shows the total credits', () => {
        expect(wrapper.findByTestId('credit-impact-total').text()).toBe('5,977');
      });

      it('does not show the empty state', () => {
        expect(findEmptyState().exists()).toBe(false);
      });

      it('links to how credits are calculated', () => {
        expect(findCreditImpact().findComponent(GlLink).attributes('href')).toBe(
          '/help/subscriptions/gitlab_credits#credit-multipliers',
        );
      });

      it('hides the credits usage link', () => {
        expect(findCreditsUsageLink().exists()).toBe(false);
      });
    });

    describe('with an on-demand capability', () => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [
            ['SAST_FALSE_POSITIVE', 0],
            ['SECRET_DETECTION_FALSE_POSITIVE', 49],
          ],
          profile: {
            ...triageProfile,
            triggerSettings: [
              {
                triggerType: 'SAST_FALSE_POSITIVE',
                configuration: {
                  __typename: 'SastFalsePositiveConfiguration',
                  runMode: 'MANUAL',
                },
              },
            ],
          },
        }),
      );

      it('shows the run mode in place of a bar', () => {
        expect(findRow(0).find('[data-testid="credit-impact-on-demand"]').text()).toBe('On demand');
        expect(findRow(0).findComponent(GlProgressBar).exists()).toBe(false);
        expect(findRow(0).find('[data-testid="credit-impact-credits"]').exists()).toBe(false);
      });

      it('shows a bar for an automatic capability', () => {
        expect(findRow(1).find('[data-testid="credit-impact-credits"]').text()).toBe('49');
      });
    });

    describe('with vulnerability context on demand', () => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [
            ['VULNERABILITY_ENRICHMENT', 0],
            ['SECRET_DETECTION_FALSE_POSITIVE', 49],
          ],
          profile: {
            ...triageProfile,
            triggerSettings: [
              {
                triggerType: 'VULNERABILITY_ENRICHMENT',
                configuration: {
                  __typename: 'VulnerabilityEnrichmentConfiguration',
                  runMode: 'MANUAL',
                },
              },
            ],
          },
        }),
      );

      it('hides vulnerability context', () => {
        expect(findRows().wrappers.map((row) => row.text())).toEqual([
          expect.stringContaining('Secret detection false positive detection'),
        ]);
      });
    });

    describe('with a credits usage path', () => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [['SAST_FALSE_POSITIVE', 4928]],
          provide: { creditsUsagePath: '/groups/group/-/usage_quotas' },
        }),
      );

      it('links to the credits usage', () => {
        expect(findCreditsUsageLink().attributes('href')).toBe('/groups/group/-/usage_quotas');
        expect(findCreditsUsageLink().text()).toBe('View GitLab Credits usage');
      });
    });

    describe.each`
      description                                     | runMode     | estimate                                                              | emptyState
      ${'no capability has a rate'}                   | ${'AUTO'}   | ${[['SBOM_INGESTED', null]]}                                          | ${'No capability in this profile uses credits automatically on these projects.'}
      ${'only an on-demand capability has a rate'}    | ${'MANUAL'} | ${[['SAST_FALSE_POSITIVE', 0]]}                                       | ${'No capability in this profile uses credits automatically on these projects.'}
      ${'automatic resolution is idle'}               | ${'AUTO'}   | ${[['SAST_VULNERABILITY_RESOLUTION', 0]]}                             | ${"There's not enough recent activity to estimate credits. Capabilities use credits only when they run, based on project activity and the vulnerabilities detected by security scans."}
      ${'only false positive detection is on demand'} | ${'MANUAL'} | ${[['SAST_FALSE_POSITIVE', 0], ['SAST_VULNERABILITY_RESOLUTION', 0]]} | ${'No capability in this profile uses credits automatically on these projects.'}
      ${'every automatic capability is idle'}         | ${'AUTO'}   | ${[['SAST_FALSE_POSITIVE', 0]]}                                       | ${"There's not enough recent activity to estimate credits. Capabilities use credits only when they run, based on project activity and the vulnerabilities detected by security scans."}
    `('when $description', ({ runMode, estimate, emptyState }) => {
      beforeEach(() =>
        createImpactComponent({
          estimate,
          profile: {
            ...triageProfile,
            triggerSettings: [
              {
                triggerType: 'SAST_FALSE_POSITIVE',
                configuration: { __typename: 'SastFalsePositiveConfiguration', runMode },
              },
            ],
          },
        }),
      );

      it('shows the empty state, not the table', () => {
        expect(findEmptyState().text()).toBe(emptyState);
        expect(wrapper.findByTestId('credit-impact-table').exists()).toBe(false);
      });
    });

    describe('when the profile has resolution without false positive detection', () => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [['SAST_VULNERABILITY_RESOLUTION', 0]],
          profile: {
            ...triageProfile,
            triggers: ['SAST_VULNERABILITY_RESOLUTION'],
            triggerSettings: [],
          },
        }),
      );

      it('shows that no capability uses credits automatically', () => {
        expect(findEmptyState().text()).toBe(
          'No capability in this profile uses credits automatically on these projects.',
        );
      });
    });

    describe.each`
      flagEnabled | description
      ${true}     | ${"Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Vulnerability context instead runs at most once a day on a project, after a push to its default branch. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities and pushes in these projects over the last 30 days."}
      ${false}    | ${"Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities in these projects over the last 30 days."}
    `('when vulnerabilityContextProfileTrigger is $flagEnabled', ({ flagEnabled, description }) => {
      beforeEach(() =>
        createImpactComponent({
          estimate: [['SAST_FALSE_POSITIVE', 4928]],
          provide: { glFeatures: { vulnerabilityContextProfileTrigger: flagEnabled } },
        }),
      );

      it('explains how credits are spent', () => {
        expect(wrapper.findByTestId('credits-spent-description').text()).toBe(description);
      });
    });

    describe('in quick setup', () => {
      describe.each`
        description                             | estimate                        | emptyState
        ${'no capability has a rate'}           | ${[['SBOM_INGESTED', null]]}    | ${'No capability in this profile uses credits automatically on any project in the group.'}
        ${'every automatic capability is idle'} | ${[['SAST_FALSE_POSITIVE', 0]]} | ${"There's not enough recent activity to estimate credits. Capabilities use credits only when they run, based on project activity and the vulnerabilities detected by security scans."}
      `('when $description', ({ estimate, emptyState }) => {
        beforeEach(() => createImpactComponent({ estimate, hasModeStep: true }));

        it('shows the empty state for the group', () => {
          expect(findEmptyState().text()).toBe(emptyState);
        });
      });

      describe.each`
        flagEnabled | description
        ${true}     | ${"Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Vulnerability context instead runs at most once a day on a project, after a push to its default branch. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities and pushes across all projects in the group over the last 30 days."}
        ${false}    | ${"Applying the configuration doesn't spend credits. Spending starts with the next pipeline: a capability runs each time it acts on a new vulnerability. Each capability uses a set number of credits per run. The estimate is based on new vulnerabilities across all projects in the group over the last 30 days."}
      `(
        'when vulnerabilityContextProfileTrigger is $flagEnabled',
        ({ flagEnabled, description }) => {
          beforeEach(() =>
            createImpactComponent({
              estimate: [['SAST_FALSE_POSITIVE', 4928]],
              hasModeStep: true,
              provide: { glFeatures: { vulnerabilityContextProfileTrigger: flagEnabled } },
            }),
          );

          it('shows how credits are spent for the group', () => {
            expect(wrapper.findByTestId('credits-spent-description').text()).toBe(description);
          });
        },
      );
    });

    describe('without an estimate', () => {
      beforeEach(() => createImpactComponent({ estimate: null }));

      it('hides the card', () => {
        expect(findCreditImpact().exists()).toBe(false);
      });
    });
  });
});
