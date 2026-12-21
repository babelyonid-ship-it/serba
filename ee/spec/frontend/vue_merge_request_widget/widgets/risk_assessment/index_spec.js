import { GlBadge, GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import waitForPromises from 'helpers/wait_for_promises';
import MrWidget from '~/vue_merge_request_widget/components/widget/widget.vue';
import RiskAssessmentWidget from 'ee/vue_merge_request_widget/widgets/risk_assessment/index.vue';
import RiskNextSteps from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_next_steps.vue';
import RiskAssessmentDetails from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_assessment_details.vue';
import SeverityMeter from 'ee/vue_shared/components/severity_meter/severity_meter.vue';
import { makeArea, makeRiskAssessment } from './mock_data';

describe('RiskAssessmentWidget', () => {
  let wrapper;

  const createComponent = ({ riskAssessment = makeRiskAssessment(), ...props } = {}) => {
    wrapper = shallowMountExtended(RiskAssessmentWidget, {
      propsData: { riskAssessment, projectPath: 'group/proj', ...props },
      stubs: { MrWidget, GlSprintf },
    });
  };

  const findWidget = () => wrapper.findComponent(MrWidget);
  const findMeter = () => wrapper.findComponent(SeverityMeter);
  const findRetry = () => wrapper.findComponentByTestId('risk-retry');
  const findDetails = () => wrapper.findComponent(RiskAssessmentDetails);
  const summaryText = () => wrapper.findByTestId('risk-summary').text().replace(/\s+/g, ' ');
  // The framework renders the content slot only once expanded.
  const expandWidget = async () => {
    await waitForPromises();
    await wrapper.findComponentByTestId('toggle-button').vm.$emit('click');
    await waitForPromises();
  };

  it('summarizes a full assessment with its level, coverage and next step', () => {
    createComponent();

    expect(summaryText()).toBe('Risk assessment: High');
    expect(findMeter().props()).toMatchObject({ severity: 'HIGH', label: 'Risk level: High' });
    expect(wrapper.text()).toContain('3 of 3 files assessed');
    expect(wrapper.findComponent(RiskNextSteps).props('steps')).toEqual([
      'Get a second reviewer for the High areas.',
    ]);
    expect(wrapper.findAllComponents(GlBadge)).toHaveLength(0);
    expect(findWidget().props()).toMatchObject({ isCollapsible: true, statusIconName: 'success' });
  });

  it('flags a partial assessment and skipped areas in the summary', () => {
    createComponent({
      riskAssessment: makeRiskAssessment({
        assessedFilesCount: 2,
        areaResults: [makeArea(), makeArea({ name: 'bad', status: 'SKIPPED', riskLevel: null })],
      }),
    });

    expect(summaryText()).toBe('Risk assessment: High for the assessed files');
    expect(
      wrapper
        .findAllComponents(GlBadge)
        .wrappers.map((badge) => [badge.text(), badge.props('variant')]),
    ).toEqual([
      ['1 file not assessed', 'warning'],
      ['1 area skipped', 'warning'],
    ]);
  });

  it('dims the meter of a stale result', () => {
    createComponent({ riskAssessment: makeRiskAssessment({ stale: true }) });

    expect(findMeter().classes()).toContain('gl-opacity-5');
  });

  it('passes the assessment and project path to the details once expanded', async () => {
    createComponent();
    await expandWidget();

    expect(findDetails().props()).toMatchObject({
      projectPath: 'group/proj',
      riskAssessment: makeRiskAssessment(),
    });
  });

  it('shows the running state without details', () => {
    createComponent({ riskAssessment: makeRiskAssessment({ status: 'RUNNING', riskLevel: null }) });

    expect(summaryText()).toBe('Risk assessment: Assessing...');
    expect(wrapper.text()).toContain('GitLab Duo is assessing the latest commits.');
    expect(findMeter().props('loading')).toBe(true);
    expect(findWidget().props('isCollapsible')).toBe(false);
  });

  describe('when the assessment failed', () => {
    const failed = makeRiskAssessment({ status: 'FAILED', riskLevel: null });

    describe('when the user can run the flow', () => {
      beforeEach(() => {
        createComponent({ riskAssessment: failed, canRefresh: true, isSubmitting: true });
      });

      it('offers a retry that asks for a refresh', () => {
        expect(summaryText()).toBe('Risk assessment: Unavailable');
        expect(findRetry().props('loading')).toBe(true);

        findRetry().vm.$emit('click');

        expect(wrapper.emitted('refresh')).toHaveLength(1);
      });
    });

    describe('when the user cannot run the flow', () => {
      beforeEach(() => {
        createComponent({ riskAssessment: failed });
      });

      it('shows the failed icon and no retry', () => {
        expect(findRetry().exists()).toBe(false);
        expect(findMeter().exists()).toBe(false);
        expect(findWidget().props('statusIconName')).toBe('failed');
      });
    });
  });

  it('passes the load error to the widget framework, and hides an earlier result', () => {
    createComponent({ hasError: true });

    expect(findWidget().props()).toMatchObject({
      hasError: true,
      errorText: 'Failed to load the risk assessment',
      isCollapsible: false,
    });
    expect(findMeter().exists()).toBe(false);

    findRetry().vm.$emit('click');

    expect(wrapper.emitted('refresh')).toHaveLength(1);
  });
});
