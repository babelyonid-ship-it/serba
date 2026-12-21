import { GlSprintf } from '@gitlab/ui';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RiskAreaRow from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_area_row.vue';
import RiskFooter from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_footer.vue';
import RiskAssessmentDetails from 'ee/vue_merge_request_widget/widgets/risk_assessment/components/risk_assessment_details.vue';
import { makeArea, makeRiskAssessment } from '../mock_data';

describe('RiskAssessmentDetails', () => {
  let wrapper;

  const createComponent = (overrides = {}) => {
    wrapper = shallowMountExtended(RiskAssessmentDetails, {
      propsData: {
        riskAssessment: makeRiskAssessment(overrides),
        projectPath: 'group/proj',
      },
      stubs: { GlSprintf },
    });
  };

  const findUnassessed = () => wrapper.findByTestId('risk-unassessed');
  const findSkipped = () => wrapper.findByTestId('risk-skipped-areas');

  it('lists the rated areas, with no unassessed or skipped notice for a full assessment', () => {
    createComponent();

    expect(
      wrapper.findAllComponents(RiskAreaRow).wrappers.map((row) => row.props('area').name),
    ).toEqual(['db', 'docs']);
    expect(findUnassessed().exists()).toBe(false);
    expect(findSkipped().exists()).toBe(false);
    expect(wrapper.findComponent(RiskFooter).props()).toMatchObject({
      projectPath: 'group/proj',
      headSha: 'a1b2c3d4e5f60718293a4b5c6d7e8f9012345678',
    });
  });

  it('hides the footer on a backend without the assessment details', () => {
    createComponent({ headSha: null, completedAt: null, criteriaFiles: null });

    expect(wrapper.findComponent(RiskFooter).exists()).toBe(false);
  });

  it('counts the files no risk area matches', () => {
    createComponent({ assessedFilesCount: 1 });

    expect(findUnassessed().text()).toContain(
      'No risk area matches these files, so GitLab Duo did not assess them.',
    );
    expect(findUnassessed().text()).toContain('2 files');
  });

  it('lists each skipped area with its layer and reason', () => {
    createComponent({
      assessedFilesCount: 2,
      areaResults: [
        makeArea(),
        makeArea({ name: 'scratch', status: 'SKIPPED', riskLevel: null, reason: 'No rubric.' }),
      ],
    });

    expect(findSkipped().text().replace(/\s+/g, ' ')).toContain(
      'scratch (Project criteria): No rubric.',
    );
    expect(findUnassessed().text()).toContain(
      'No valid risk area matches these files, so GitLab Duo did not assess them.',
    );
  });
});
