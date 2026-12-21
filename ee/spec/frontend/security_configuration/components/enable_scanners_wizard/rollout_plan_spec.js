import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import RolloutPlan from 'ee/security_configuration/components/enable_scanners_wizard/rollout_plan.vue';
import {
  ATTACH_MODE_FILL_PROFILE_GAPS,
  ATTACH_MODE_REPLACE,
  ATTACH_MODE_SET,
} from 'ee/security_configuration/components/enable_scanners_wizard/constants';

describe('EnableScannersRolloutPlan', () => {
  let wrapper;

  const createComponent = ({
    hasModeStep = true,
    attachMode = ATTACH_MODE_FILL_PROFILE_GAPS,
    triggers = [],
  } = {}) => {
    wrapper = shallowMountExtended(RolloutPlan, {
      provide: {
        wizard: { hasModeStep, attachMode, selectedProfiles: [{ triggers }] },
      },
    });
  };

  const findSteps = () => wrapper.findAllByTestId('rollout-plan-step');
  const findStep = (index) => findSteps().at(index);

  it('renders the four steps', () => {
    createComponent();

    expect(findSteps().wrappers.map((step) => step.text())).toEqual([
      expect.stringContaining('The profile is assigned'),
      expect.stringContaining('Rollout completes'),
      expect.stringContaining('Capabilities start'),
      expect.stringContaining('Everything else stays as it is'),
    ]);
  });

  it('describes the rollout without a duration', () => {
    createComponent();

    expect(findStep(1).text()).toContain('In batches');
    expect(findStep(1).text()).toContain("We'll notify you if some projects fail.");
  });

  describe('assigned step', () => {
    it('states that projects created later do not get the profile', () => {
      createComponent();

      expect(findStep(0).text()).toContain(
        "Applied to existing projects. Projects created later don't get it.",
      );
      expect(findStep(0).text()).not.toContain('is removed');
    });

    it.each([ATTACH_MODE_SET, ATTACH_MODE_REPLACE])(
      'states that the previous profile is removed in %s mode',
      (attachMode) => {
        createComponent({ attachMode });

        expect(findStep(0).text()).toContain('Any profile they had before is removed.');
      },
    );

    it('states that the previous profile is removed without a mode step', () => {
      createComponent({ hasModeStep: false, attachMode: ATTACH_MODE_FILL_PROFILE_GAPS });

      expect(findStep(0).text()).toContain('Any profile they had before is removed.');
    });
  });

  describe('capabilities step', () => {
    it('covers tracked branches and on demand capabilities', () => {
      createComponent();

      expect(findStep(2).text()).toContain('Next pipeline on a tracked branch');
      expect(findStep(2).text()).toContain(
        'Capabilities set to On demand run only when you start them.',
      );
    });

    describe.each([
      'SAST_FALSE_POSITIVE',
      'SAST_VULNERABILITY_RESOLUTION',
      'SECRET_DETECTION_FALSE_POSITIVE',
      'VULNERABILITY_ENRICHMENT',
    ])('when the profile has the AI trigger %s', (trigger) => {
      beforeEach(() => {
        createComponent({ triggers: [trigger] });
      });

      it('shows the credits line', () => {
        expect(findStep(2).text()).toContain('Credits start to be spent.');
      });
    });

    describe('when the profile has no AI trigger', () => {
      beforeEach(() => {
        createComponent({ triggers: ['SBOM_INGESTED'] });
      });

      it('hides the credits line', () => {
        expect(findStep(2).text()).not.toContain('Credits start to be spent.');
      });
    });

    it.each([ATTACH_MODE_FILL_PROFILE_GAPS, ATTACH_MODE_REPLACE])(
      'shows the credits line in %s mode without a credit estimate',
      (attachMode) => {
        createComponent({ attachMode, triggers: ['SAST_FALSE_POSITIVE'] });

        expect(findStep(2).text()).toContain('Credits start to be spent.');
      },
    );
  });

  describe('ongoing step', () => {
    it('states that existing vulnerabilities keep their state', () => {
      createComponent();

      expect(findStep(3).text()).toContain('Existing vulnerabilities keep their state.');
      expect(findStep(3).text()).not.toContain('Dependency auto-remediation');
    });

    describe('when the profile includes it', () => {
      beforeEach(() => {
        createComponent({ triggers: ['SBOM_INGESTED'] });
      });

      it('mentions dependency auto-remediation', () => {
        expect(findStep(3).text()).toContain(
          'Dependency auto-remediation can still open merge requests for existing vulnerable dependencies.',
        );
      });
    });
  });
});
