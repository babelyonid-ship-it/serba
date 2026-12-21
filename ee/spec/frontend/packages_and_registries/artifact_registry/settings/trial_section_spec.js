import Vue from 'vue';
import VueApollo from 'vue-apollo';
import { GlSprintf } from '@gitlab/ui';
import { createControlledMockApollo } from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import SettingsBlock from '~/vue_shared/components/settings/settings_block.vue';
import TrialSection from 'ee/packages_and_registries/artifact_registry/settings/trial_section.vue';
import getTrialQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_registry_trial.query.graphql';
import startTrialMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/start_artifact_registry_trial.mutation.graphql';
import { ORGANIZATION_GID } from '../mock_data';

Vue.use(VueApollo);

jest.mock('~/sentry/sentry_browser_wrapper');

const trialNode = (trial) => ({
  __typename: 'ArtifactCentralTrial',
  state: 'ELIGIBLE',
  notEligibleReason: null,
  expiresOn: null,
  credits: null,
  offer: null,
  ...trial,
});

const trialResponse = (trial, { canStart = true } = {}) => ({
  data: {
    organization: {
      __typename: 'Organization',
      id: ORGANIZATION_GID,
      userPermissions: {
        __typename: 'OrganizationPermissions',
        startArtifactCentralTrial: canStart,
      },
      artifactCentralTrial: trial && trialNode(trial),
    },
  },
});

const startResponse = ({ errors = [], trial = null } = {}) => ({
  data: { artifactCentralStartTrial: { errors, trial: trial && trialNode(trial) } },
});

const offer = { __typename: 'ArtifactCentralTrialOffer', durationDays: 30, initialCredits: 300 };
const credits = { __typename: 'ArtifactCentralTrialCredits', remaining: 120.5, total: 300 };
const activeTrial = { state: 'ACTIVE', expiresOn: '2026-12-19', credits };

describe('ArtifactCentralTrialSection', () => {
  let wrapper;
  let mockApollo;
  let trialHandler;
  let startHandler;

  const findBlock = () => wrapper.findByTestId('trial-settings');
  const findStartButton = () => wrapper.findComponentByTestId('start-trial');
  const findAlert = () => wrapper.findComponentByTestId('trial-alert');
  const findPending = () => wrapper.findByTestId('trial-pending');
  const findDocsLink = () => wrapper.findByTestId('trial-docs-link');

  const startTrial = async ({ startError, readError } = {}) => {
    findStartButton().vm.$emit('click');
    await waitForPromises();
    if (startError) await mockApollo.rejectMutation(startTrialMutation, startError);
    else await mockApollo.resolveMutation(startTrialMutation);
    if (readError) await mockApollo.rejectQuery(getTrialQuery, readError);
    else await mockApollo.resolveQuery(getTrialQuery);
  };

  const createComponent = async ({ queryError } = {}) => {
    mockApollo = createControlledMockApollo([
      [getTrialQuery, trialHandler],
      [startTrialMutation, startHandler],
    ]);
    wrapper = shallowMountExtended(TrialSection, {
      apolloProvider: mockApollo.apolloProvider,
      provide: { organizationGid: ORGANIZATION_GID },
      stubs: { GlSprintf, SettingsBlock },
    });
    if (queryError) await mockApollo.rejectQuery(getTrialQuery, queryError);
    else await mockApollo.resolveQuery(getTrialQuery);
  };

  beforeEach(() => {
    startHandler = jest.fn().mockResolvedValue(startResponse());
  });

  describe('when the trial cannot be read', () => {
    beforeEach(async () => {
      trialHandler = jest.fn().mockResolvedValue(trialResponse(null));
      await createComponent();
    });

    it('renders nothing', () => {
      expect(findBlock().exists()).toBe(false);
    });
  });

  describe('when the trial request fails', () => {
    beforeEach(async () => {
      trialHandler = jest.fn();
      await createComponent({ queryError: new Error('network') });
    });

    it('renders nothing and reports the error', () => {
      expect(findBlock().exists()).toBe(false);
      expect(Sentry.captureException).toHaveBeenCalled();
    });
  });

  describe('when the organization can start a trial', () => {
    beforeEach(() => {
      trialHandler = jest.fn().mockResolvedValue(trialResponse({ offer }));
    });

    describe('off GitLab.com', () => {
      beforeEach(async () => {
        await createComponent();
      });

      it('links to how the trial works from the section description', () => {
        expect(findDocsLink().text()).toBe('How does the trial work?');
        expect(findDocsLink().attributes('href')).toBe(
          'https://docs.gitlab.com/artifact-central/#start-a-free-trial',
        );
      });

      it('shows a time-only offer, what happens at the end, and the start button', () => {
        const text = wrapper.findByTestId('trial-offer').text();

        expect(text).toContain('Start a 30-day trial.');
        expect(text).toContain(
          'When the trial ends, Artifact Central keeps working if your subscription accepted the usage billing terms. If not, pushes stop until your subscription owner accepts them. Pulls continue to work.',
        );
        expect(text).not.toContain('Credits,');
        expect(findStartButton().text()).toBe('Start free trial');
      });
    });

    describe('on GitLab.com', () => {
      beforeEach(() => {
        window.gon.dot_com = true;
      });

      describe.each`
        description               | initialCredits | message
        ${'with 300 credits'}     | ${300}         | ${'Start a 30-day trial with 300 free GitLab Credits, whichever runs out first.'}
        ${'with a single credit'} | ${1}           | ${'Start a 30-day trial with 1 free GitLab Credit, whichever runs out first.'}
        ${'with 1,500 credits'}   | ${1500}        | ${'Start a 30-day trial with 1,500 free GitLab Credits, whichever runs out first.'}
      `('$description', ({ initialCredits, message }) => {
        beforeEach(async () => {
          trialHandler.mockResolvedValue(trialResponse({ offer: { ...offer, initialCredits } }));
          await createComponent();
        });

        it('shows the credits in the offer', () => {
          expect(wrapper.findByTestId('trial-offer').text()).toContain(message);
        });
      });
    });

    describe('when the user starts the trial', () => {
      beforeEach(async () => {
        await createComponent();
      });

      describe('while the trial starts', () => {
        beforeEach(async () => {
          findStartButton().vm.$emit('click');
          await waitForPromises();
        });

        it('shows the button as loading', () => {
          expect(findStartButton().props('loading')).toBe(true);
        });
      });

      describe('when the start returns the trial', () => {
        beforeEach(async () => {
          startHandler.mockResolvedValue(startResponse({ trial: activeTrial }));
          await startTrial();
        });

        it('shows it and announces the start without reading it back', () => {
          expect(startHandler).toHaveBeenCalledTimes(1);
          expect(trialHandler).toHaveBeenCalledTimes(1);
          expect(findAlert().props('variant')).toBe('success');
          expect(findAlert().text()).toBe('Your Artifact Central trial has started.');
          expect(wrapper.findByTestId('trial-active').text()).toContain(
            'Your trial is active until',
          );
        });
      });

      describe('with no trial in the start result', () => {
        beforeEach(async () => {
          trialHandler.mockResolvedValue(trialResponse(activeTrial));
          await startTrial();
        });

        it('reads the trial back', () => {
          expect(trialHandler).toHaveBeenCalledTimes(2);
          expect(wrapper.findByTestId('trial-active').text()).toContain(
            'Your trial is active until',
          );
        });
      });

      describe('when CustomersDot has not reported the new trial yet', () => {
        describe.each`
          description          | readBack                    | readError               | reportsError
          ${'still eligible'}  | ${trialResponse({ offer })} | ${undefined}            | ${false}
          ${'not readable'}    | ${trialResponse(null)}      | ${undefined}            | ${false}
          ${'failing to load'} | ${trialResponse(null)}      | ${new Error('network')} | ${true}
        `('with a read that is $description', ({ readBack, readError, reportsError }) => {
          beforeEach(async () => {
            trialHandler.mockResolvedValue(readBack);
            await startTrial({ readError });
          });

          it('keeps the start and hides the offer', () => {
            expect(findBlock().exists()).toBe(true);
            expect(findAlert().props('variant')).toBe('success');
            expect(findPending().text()).toContain('Your trial has started.');
            expect(findStartButton().exists()).toBe(false);
            expect(Sentry.captureException).toHaveBeenCalledTimes(reportsError ? 1 : 0);
          });
        });
      });

      describe('when the mutation returns errors', () => {
        beforeEach(async () => {
          startHandler.mockResolvedValue(
            startResponse({ errors: ['This subscription cannot start a trial.'] }),
          );
          await startTrial();
        });

        it('shows the refusal', () => {
          expect(findAlert().props('variant')).toBe('danger');
          expect(findAlert().text()).toBe('This subscription cannot start a trial.');
          expect(trialHandler).toHaveBeenCalledTimes(1);
        });
      });

      describe.each`
        failure                       | startError              | startResult
        ${'the request fails'}        | ${new Error('network')} | ${undefined}
        ${'an older backend answers'} | ${undefined}            | ${{ data: { artifactCentralStartTrial: null } }}
      `('when $failure', ({ startError, startResult }) => {
        beforeEach(async () => {
          if (startResult) startHandler.mockResolvedValue(startResult);
          await startTrial({ startError });
        });

        it('shows a danger alert, reports it, and stops loading without reading the trial back', () => {
          expect(findAlert().props('variant')).toBe('danger');
          expect(findAlert().text()).toBe('Something went wrong. Please try again.');
          expect(findStartButton().props('loading')).toBe(false);
          expect(Sentry.captureException).toHaveBeenCalled();
          expect(trialHandler).toHaveBeenCalledTimes(1);
        });
      });
    });
  });

  describe('when the user cannot start the trial', () => {
    beforeEach(() => {
      trialHandler = jest.fn().mockResolvedValue(trialResponse({ offer }, { canStart: false }));
    });

    describe('off GitLab.com', () => {
      beforeEach(async () => {
        await createComponent();
      });

      it('asks for an administrator and shows no offer or button', () => {
        expect(wrapper.findByTestId('trial-ask-admin').text()).toBe(
          'Only an instance administrator can start the trial.',
        );
        expect(wrapper.findByTestId('trial-offer').exists()).toBe(false);
        expect(findStartButton().exists()).toBe(false);
      });
    });

    describe('on GitLab.com', () => {
      beforeEach(async () => {
        window.gon.dot_com = true;
        await createComponent();
      });

      it('asks for an organization administrator and shows no offer or button', () => {
        expect(wrapper.findByTestId('trial-ask-admin').text()).toBe(
          'Only an organization administrator can start the trial.',
        );
        expect(wrapper.findByTestId('trial-offer').exists()).toBe(false);
        expect(findStartButton().exists()).toBe(false);
      });
    });
  });

  describe('when the user can start the trial but CustomersDot sent no terms', () => {
    beforeEach(() => {
      trialHandler = jest.fn().mockResolvedValue(trialResponse({ offer: null }));
    });

    describe('off GitLab.com', () => {
      beforeEach(async () => {
        await createComponent();
      });

      it('says the terms are not available yet, without asking for an administrator', () => {
        expect(wrapper.findByTestId('trial-terms-unavailable').text()).toBe(
          "The trial terms aren't available yet. Try again later.",
        );
        expect(wrapper.findByTestId('trial-ask-admin').exists()).toBe(false);
        expect(findStartButton().exists()).toBe(false);
      });
    });

    describe('on GitLab.com', () => {
      beforeEach(async () => {
        window.gon.dot_com = true;
        await createComponent();
      });

      it('hides the section', () => {
        expect(findBlock().exists()).toBe(false);
      });
    });
  });

  describe('when the trial is active', () => {
    describe('without an end date yet', () => {
      beforeEach(async () => {
        trialHandler = jest.fn().mockResolvedValue(trialResponse({ state: 'ACTIVE' }));
        await createComponent();
      });

      it('asks the user to refresh for the end date', () => {
        expect(wrapper.findByTestId('trial-active').text()).toContain(
          'Refresh the page in a few minutes to see its end date.',
        );
      });
    });

    describe('with an end date and credits', () => {
      beforeEach(() => {
        trialHandler = jest.fn().mockResolvedValue(trialResponse(activeTrial));
      });

      describe('on GitLab.com', () => {
        beforeEach(async () => {
          window.gon.dot_com = true;
          await createComponent();
        });

        it('shows the end date and the credits left', () => {
          expect(wrapper.findByTestId('trial-active').text()).toBe(
            'Your trial is active until Dec 19, 2026.',
          );
          expect(wrapper.findByTestId('trial-credits').text()).toBe(
            '120.5 of 300 trial credits left.',
          );
        });
      });

      describe('off GitLab.com', () => {
        beforeEach(async () => {
          await createComponent();
        });

        it('shows no credits, because the trial is time-only', () => {
          expect(wrapper.findByTestId('trial-credits').exists()).toBe(false);
        });
      });
    });

    describe('when CustomersDot leaves out the balance', () => {
      beforeEach(async () => {
        window.gon.dot_com = true;
        trialHandler = jest.fn().mockResolvedValue(
          trialResponse({
            ...activeTrial,
            credits: { ...credits, remaining: null, total: null },
          }),
        );
        await createComponent();
      });

      it('hides the credits', () => {
        expect(wrapper.findByTestId('trial-active').exists()).toBe(true);
        expect(wrapper.findByTestId('trial-credits').exists()).toBe(false);
      });
    });

    describe('when the user cannot read the credits', () => {
      beforeEach(async () => {
        trialHandler = jest
          .fn()
          .mockResolvedValue(trialResponse({ state: 'ACTIVE', expiresOn: '2026-12-19' }));
        await createComponent();
      });

      it('hides the credits', () => {
        expect(wrapper.findByTestId('trial-credits').exists()).toBe(false);
      });
    });
  });

  describe('when the trial ended', () => {
    beforeEach(async () => {
      trialHandler = jest.fn().mockResolvedValue(trialResponse({ state: 'ENDED' }));
      await createComponent();
    });

    it('says what happens with and without the usage billing terms', () => {
      expect(wrapper.findByTestId('trial-ended').text()).toBe(
        'Your trial has ended. If your subscription accepted the usage billing terms, Artifact Central keeps working. If not, pushes stop until your subscription owner accepts them. Pulls continue to work.',
      );
    });
  });

  describe('when the organization is not eligible', () => {
    describe('on GitLab.com', () => {
      beforeEach(() => {
        window.gon.dot_com = true;
      });

      describe.each`
        reason                         | message
        ${'NO_TOP_LEVEL_GROUP'}        | ${'Create a top-level group in this organization to start a trial.'}
        ${'MULTIPLE_TOP_LEVEL_GROUPS'} | ${'A trial needs an organization with exactly one top-level group.'}
      `('because of $reason', ({ reason, message }) => {
        beforeEach(async () => {
          trialHandler = jest
            .fn()
            .mockResolvedValue(trialResponse({ state: 'NOT_ELIGIBLE', notEligibleReason: reason }));
          await createComponent();
        });

        it('explains the reason', () => {
          expect(wrapper.findByTestId('trial-not-eligible').text()).toContain(message);
        });
      });

      describe('when CustomersDot offers no trial', () => {
        beforeEach(async () => {
          trialHandler = jest
            .fn()
            .mockResolvedValue(
              trialResponse({ state: 'NOT_ELIGIBLE', notEligibleReason: 'NOT_OFFERED' }),
            );
          await createComponent();
        });

        it('hides the section', () => {
          expect(findBlock().exists()).toBe(false);
        });
      });
    });

    describe('off GitLab.com', () => {
      beforeEach(async () => {
        trialHandler = jest.fn().mockResolvedValue(
          trialResponse({
            state: 'NOT_ELIGIBLE',
            notEligibleReason: 'MULTIPLE_TOP_LEVEL_GROUPS',
          }),
        );
        await createComponent();
      });

      it('hides the section, because the instance trial is not per group', () => {
        expect(findBlock().exists()).toBe(false);
      });
    });
  });
});
