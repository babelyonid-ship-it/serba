import { GlCollapse, GlSkeletonLoader } from '@gitlab/ui';
import Vue from 'vue';
import VueApollo from 'vue-apollo';
import createMockApollo from 'helpers/mock_apollo_helper';
import waitForPromises from 'helpers/wait_for_promises';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import SetupForm from 'ee/packages_and_registries/artifact_registry/setup/setup_form.vue';
import TrialTermsModal from 'ee/packages_and_registries/artifact_registry/setup/components/trial_terms_modal.vue';
import activateArtifactRegistryMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/activate_artifact_registry.mutation.graphql';
import startTrialMutation from 'ee/packages_and_registries/artifact_registry/graphql/mutations/start_artifact_registry_trial.mutation.graphql';
import getTrialQuery from 'ee/packages_and_registries/artifact_registry/graphql/queries/get_artifact_registry_trial.query.graphql';
import { createAlert } from '~/alert';
import * as Sentry from '~/sentry/sentry_browser_wrapper';
import { CLIENT_BASE_URL, REGISTRY_ID } from '../mock_data';

Vue.use(VueApollo);

jest.mock('~/alert');

describe('ArtifactRegistrySetupForm', () => {
  let wrapper;
  let activateHandler;
  let trialHandler;
  let startTrialHandler;

  const HANDLE = 'my-registry';
  const ORGANIZATION_PATH = 'gitlab-org';
  const ORGANIZATION_GID = 'gid://gitlab/Organizations::Organization/1';

  // Equal to HANDLE, and separate from it on purpose: the cases that turn on the
  // difference between a typed handle and the stood-in one type something else.
  const HANDLE_PLACEHOLDER = 'my-registry';

  const REGISTRY_URL = `${CLIENT_BASE_URL}/${HANDLE}`;
  const REGISTRY_HOST = REGISTRY_URL.replace('https://', '');

  const PLACEHOLDER_REGISTRY_URL = `${CLIENT_BASE_URL}/${HANDLE_PLACEHOLDER}`;
  const PLACEHOLDER_REGISTRY_HOST = PLACEHOLDER_REGISTRY_URL.replace('https://', '');

  const MOCK_REGISTRY = {
    __typename: 'ArtifactCentral',
    id: REGISTRY_ID,
    slug: HANDLE,
    status: 'active',
    createdAt: '2026-08-06T00:00:00Z',
  };

  const mockActivateResponse = ({ registry = MOCK_REGISTRY, errors = [] } = {}) => ({
    data: {
      activateRegistry: {
        __typename: 'ArtifactCentralActivatePayload',
        registry,
        errors,
      },
    },
  });

  const MOCK_SUCCESS_PAYLOAD = mockActivateResponse();

  const mockRefusalPayload = (errors) => mockActivateResponse({ registry: null, errors });

  const findHandleInput = () => wrapper.findByTestId('registry-handle');
  const findHandleGroup = () => wrapper.findComponentByTestId('registry-handle-group');
  const findHandleRefusal = () => findHandleGroup().find('.invalid-feedback');
  const findHandleDescription = () => wrapper.findByTestId('label-description');
  const findHandleHint = () => wrapper.findByTestId('registry-handle-hint');
  const findUrlPrefix = () => wrapper.findByTestId('handle-url-prefix');
  const findUrlSuffix = () => wrapper.findByTestId('handle-url-suffix');
  const findPermanenceCallout = () => wrapper.findComponentByTestId('permanence-callout');
  const findUsageToggle = () => wrapper.findByTestId('handle-usage-toggle');
  const findUsagePanel = () => wrapper.findComponent(GlCollapse);
  const findUsageExample = (name) => wrapper.findByTestId(`handle-usage-${name}`);
  const findSubmitButton = () => wrapper.findComponentByTestId('submit-activation');
  const findSubmitSkeleton = () => wrapper.findComponent(GlSkeletonLoader);
  const findEnableWithCreditsButton = () => wrapper.findComponentByTestId('enable-with-credits');
  const findTrialError = () => wrapper.findComponentByTestId('trial-error');
  const findTrialStarted = () => wrapper.findComponentByTestId('trial-started');
  const findTrialDocsLink = () => wrapper.findByTestId('trial-docs-link');
  const findTrialTermsModal = () => wrapper.findComponent(TrialTermsModal);

  const mockTrialResponse = (trial, canStart = true) => ({
    data: {
      organization: {
        __typename: 'Organization',
        id: ORGANIZATION_GID,
        userPermissions: {
          __typename: 'OrganizationPermissions',
          startArtifactCentralTrial: canStart,
        },
        artifactCentralTrial: trial && {
          __typename: 'ArtifactCentralTrial',
          notEligibleReason: null,
          expiresOn: null,
          credits: null,
          offer: null,
          ...trial,
        },
      },
    },
  });

  const ELIGIBLE_TRIAL = {
    state: 'ELIGIBLE',
    offer: { __typename: 'ArtifactCentralTrialOffer', durationDays: 30, initialCredits: 300 },
  };

  const STARTED_TRIAL = {
    __typename: 'ArtifactCentralTrial',
    state: 'ACTIVE',
    notEligibleReason: null,
    expiresOn: '2026-12-19',
    credits: null,
    offer: null,
  };

  const mockStartTrialResponse = (errors = [], trial = errors.length ? null : STARTED_TRIAL) => ({
    data: {
      artifactCentralStartTrial: {
        __typename: 'ArtifactCentralStartTrialPayload',
        errors,
        trial,
      },
    },
  });

  const collapseWhitespace = (text) => text.replace(/\s+/g, ' ').trim();

  const createComponent = ({
    clientBaseUrl = CLIENT_BASE_URL,
    trial = null,
    canStartTrial = true,
    trialPending = false,
  } = {}) => {
    activateHandler = jest.fn().mockResolvedValue(MOCK_SUCCESS_PAYLOAD);
    trialHandler = trialPending
      ? jest.fn(() => new Promise(() => {}))
      : jest.fn().mockResolvedValue(mockTrialResponse(trial, canStartTrial));
    startTrialHandler = jest.fn().mockResolvedValue(mockStartTrialResponse());

    wrapper = mountExtended(SetupForm, {
      apolloProvider: createMockApollo([
        [activateArtifactRegistryMutation, activateHandler],
        [getTrialQuery, trialHandler],
        [startTrialMutation, startTrialHandler],
      ]),
      provide: {
        organizationPath: ORGANIZATION_PATH,
        organizationGid: ORGANIZATION_GID,
        clientBaseUrl,
      },
      attachTo: document.body,
    });
  };

  const updateHandle = async (handle) => {
    await findHandleInput().setValue(handle);
    await waitForPromises();
  };

  const submitForm = async () => {
    await wrapper.find('form').trigger('submit');
    await waitForPromises();
  };

  const claim = async (handle = HANDLE) => {
    await updateHandle(handle);
    await submitForm();
  };

  const claimTrial = async (handle = HANDLE) => {
    await claim(handle);
    findTrialTermsModal().vm.$emit('confirm');
    await waitForPromises();
  };

  beforeEach(() => {
    createComponent();
  });

  describe('the handle field', () => {
    it('says what the handle is, rather than restating its syntax', () => {
      expect(findHandleDescription().text()).toBe(
        'A permanent, unique identifier used across every Artifact Central URL and client config file.',
      );
    });

    it('states the syntax as a hint under the field', () => {
      expect(findHandleHint().text()).toBe(
        'Only lowercase letters, digits and hyphens (-) are allowed. Must start and end with an alphanumeric character.',
      );
    });

    it('stands a handle in for the empty field', () => {
      expect(findHandleInput().attributes('placeholder')).toBe(HANDLE_PLACEHOLDER);
    });
  });

  describe('the registry URL frame', () => {
    it('frames the field with the registry origin and the path the handle opens', () => {
      expect(findUrlPrefix().text()).toBe(`${CLIENT_BASE_URL}/`);
      expect(findUrlSuffix().text()).toBe('/...');
    });

    it('supersedes the standalone URL preview', async () => {
      await updateHandle(HANDLE);

      expect(wrapper.findByTestId('registry-url-preview').exists()).toBe(false);
    });

    describe('when the instance configures no Artifact Registry origin', () => {
      beforeEach(() => {
        createComponent({ clientBaseUrl: null });
      });

      it('frames nothing rather than framing the field with half a URL', () => {
        expect(findUrlPrefix().exists()).toBe(false);
        expect(findUrlSuffix().exists()).toBe(false);
      });
    });
  });

  describe('the where-it-appears disclosure', () => {
    it('is a button a keyboard reaches, reporting its collapsed state', () => {
      expect(findUsageToggle().element.tagName).toBe('BUTTON');
      expect(findUsageToggle().attributes('aria-expanded')).toBe('false');
      expect(findUsagePanel().props('visible')).toBe(false);
    });

    describe('when the toggle is operated', () => {
      it('expands the panel', async () => {
        await findUsageToggle().trigger('click');

        expect(findUsageToggle().attributes('aria-expanded')).toBe('true');
        expect(findUsagePanel().props('visible')).toBe(true);
      });
    });

    it('names the areas the handle reaches', () => {
      expect(findUsagePanel().text()).toContain(
        'The registry handle will appear in the following areas:',
      );
    });

    it.each([
      'GitLab UI',
      'URL:',
      'Client configuration files',
      'npm (.npmrc):',
      'Maven (settings.xml):',
      'CI/CD pipelines (.gitlab-ci.yml)',
      'Dockerfiles',
      'Team documentation / READMEs:',
    ])('names the %p area', (label) => {
      expect(findUsagePanel().text()).toContain(label);
    });

    describe('with a handle typed', () => {
      beforeEach(() => updateHandle(HANDLE));

      it.each([
        ['ui-url', `/o/${ORGANIZATION_PATH}/-/artifact_central/${HANDLE}/repositories`],
        ['npm', `@scope:registry=${REGISTRY_URL}/npm/my-repo`],
        ['maven', `<url>${REGISTRY_URL}/maven/my-repo</url>`],
        ['ci', `publish: script: - docker push ${REGISTRY_HOST}/container/my-repo/my-image:latest`],
        ['dockerfile', `FROM ${REGISTRY_HOST}/container/my-repo/my-image:latest`],
        ['docs', `Our internal packages are hosted at ${REGISTRY_HOST}/npm/shared-libs`],
      ])('shows the %s example the handle produces', (name, example) => {
        expect(collapseWhitespace(findUsageExample(name).text())).toBe(example);
      });

      it('follows the handle as it is edited, so each candidate can be judged in place', async () => {
        await updateHandle('other-handle');

        expect(findUsageExample('ui-url').text()).toBe(
          `/o/${ORGANIZATION_PATH}/-/artifact_central/other-handle/repositories`,
        );
        expect(findUsageExample('npm').text()).toBe(
          `@scope:registry=${CLIENT_BASE_URL}/other-handle/npm/my-repo`,
        );
      });
    });

    describe('with the field empty', () => {
      it.each([
        ['ui-url', `/o/${ORGANIZATION_PATH}/-/artifact_central/${HANDLE_PLACEHOLDER}/repositories`],
        ['npm', `@scope:registry=${PLACEHOLDER_REGISTRY_URL}/npm/my-repo`],
        ['maven', `<url>${PLACEHOLDER_REGISTRY_URL}/maven/my-repo</url>`],
        [
          'ci',
          `publish: script: - docker push ${PLACEHOLDER_REGISTRY_HOST}/container/my-repo/my-image:latest`,
        ],
        ['dockerfile', `FROM ${PLACEHOLDER_REGISTRY_HOST}/container/my-repo/my-image:latest`],
        [
          'docs',
          `Our internal packages are hosted at ${PLACEHOLDER_REGISTRY_HOST}/npm/shared-libs`,
        ],
      ])('composes the %s example from the placeholder', (name, example) => {
        expect(collapseWhitespace(findUsageExample(name).text())).toBe(example);
      });
    });

    describe('when a typed handle is cleared', () => {
      it.each([
        [
          'ui-url',
          `/o/${ORGANIZATION_PATH}/-/artifact_central/other-handle/repositories`,
          `/o/${ORGANIZATION_PATH}/-/artifact_central/${HANDLE_PLACEHOLDER}/repositories`,
        ],
        [
          'npm',
          `@scope:registry=${CLIENT_BASE_URL}/other-handle/npm/my-repo`,
          `@scope:registry=${PLACEHOLDER_REGISTRY_URL}/npm/my-repo`,
        ],
      ])('returns the %s example to the placeholder', async (name, typed, placeholder) => {
        await updateHandle('other-handle');

        expect(findUsageExample(name).text()).toBe(typed);

        await updateHandle('');

        expect(findUsageExample(name).text()).toBe(placeholder);
      });
    });

    describe('when the instance configures no Artifact Registry origin', () => {
      beforeEach(async () => {
        createComponent({ clientBaseUrl: null });
        await updateHandle(HANDLE);
      });

      it.each(['npm', 'maven', 'ci', 'dockerfile', 'docs'])(
        'shows no %s example rather than one with a hole in it',
        (name) => {
          expect(findUsageExample(name).exists()).toBe(false);
        },
      );

      it('still shows the GitLab UI URL, which the origin does not compose', () => {
        expect(findUsageExample('ui-url').text()).toBe(
          `/o/${ORGANIZATION_PATH}/-/artifact_central/${HANDLE}/repositories`,
        );
      });
    });
  });

  describe('the permanence acknowledgment', () => {
    it('says the handle is permanent and cannot be reclaimed', () => {
      expect(findPermanenceCallout().props('title')).toBe(
        'Registry handle is permanent and globally reserved',
      );
      expect(findPermanenceCallout().text()).toContain(
        'This cannot be changed once claimed, even if Artifact Central is disabled later. Choose something that represents your organization long-term.',
      );
    });
  });

  describe('the claim control', () => {
    it('names the outcome of the claim', async () => {
      await waitForPromises();

      expect(findSubmitButton().text()).toBe('Enable Artifact Central');
    });
  });

  describe('inline validation', () => {
    describe.each([
      ['it is empty', '', 'Registry handle is required.'],
      [
        'it carries an uppercase letter',
        'My-Registry',
        'Only lowercase letters, digits and hyphens (-) are allowed. Remove any spaces or special characters.',
      ],
      [
        'it carries a disallowed character',
        'my_registry',
        'Only lowercase letters, digits and hyphens (-) are allowed. Remove any spaces or special characters.',
      ],
      [
        'it leads with a hyphen',
        '-my-registry',
        'Must start and end with an alphanumeric character.',
      ],
      [
        'it trails with a hyphen',
        'my-registry-',
        'Must start and end with an alphanumeric character.',
      ],
      ['it is too short', 'ab', 'Must be between 3 and 63 characters.'],
      ['it is too long', 'a'.repeat(64), 'Must be between 3 and 63 characters.'],
      ['it repeats a hyphen', 'my--registry', 'Must not contain consecutive hyphens (--).'],
    ])('when %s', (_, handle, message) => {
      beforeEach(async () => {
        await claim(handle);
      });

      it('refuses the handle, without claiming it', () => {
        expect(findHandleRefusal().text()).toBe(message);
        expect(activateHandler).not.toHaveBeenCalled();
      });
    });

    it('associates the refusal with the field, so it is announced with it', async () => {
      await claim('my_registry');

      expect(findHandleInput().attributes('aria-describedby')).toContain(
        findHandleRefusal().attributes('id'),
      );
    });

    it.each(['abc', 'my-registry', 'a1-b2-c3', '0-9', 'a'.repeat(63)])(
      'accepts %p',
      async (handle) => {
        await claim(handle);

        expect(activateHandler).toHaveBeenCalledTimes(1);
      },
    );
  });

  describe('when a valid handle is claimed', () => {
    beforeEach(() => claim());

    it('sends the handle and nothing else, the organization coming from the request', () => {
      expect(activateHandler).toHaveBeenCalledWith({ input: { slug: HANDLE } });
    });

    it('hands the claimed registry to the page, with no trial', () => {
      expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, false]]);
      expect(startTrialHandler).not.toHaveBeenCalled();
    });

    it('stays busy, so the claim cannot be repeated behind the redirect', () => {
      expect(findSubmitButton().props('loading')).toBe(true);
    });
  });

  // The claimed handle is written out rather than taken from HANDLE, which carries the
  // placeholder's own value. Folding it into HANDLE would leave this case, and the two
  // cleared-field cases beside it, equally satisfied by a form that submitted the
  // stand-in, which is the one thing the three of them exist to rule out.
  describe('when the typed handle differs from the placeholder', () => {
    it('claims what was typed, not the placeholder standing in for it', async () => {
      await claim('other-handle');

      expect(activateHandler).toHaveBeenCalledWith({ input: { slug: 'other-handle' } });
    });
  });

  describe('while the claim is in flight', () => {
    let resolveActivate;

    beforeEach(async () => {
      activateHandler.mockImplementation(
        () =>
          new Promise((resolve) => {
            resolveActivate = resolve;
          }),
      );

      await claim();
    });

    afterEach(async () => {
      resolveActivate(MOCK_SUCCESS_PAYLOAD);
      await waitForPromises();
    });

    it('reports the form as busy', () => {
      expect(findSubmitButton().props('loading')).toBe(true);
    });

    describe('when submitted again', () => {
      it('issues no second claim', async () => {
        await submitForm();

        expect(activateHandler).toHaveBeenCalledTimes(1);
      });
    });
  });

  describe('when Artifact Registry refuses the handle', () => {
    beforeEach(async () => {
      activateHandler.mockResolvedValue(mockRefusalPayload(['Handle has already been taken.']));

      await claim();
    });

    it('renders the refusal against the handle field', () => {
      expect(findHandleRefusal().text()).toBe('Handle has already been taken.');
    });

    it('hands nothing to the page', () => {
      expect(wrapper.emitted('success')).toBeUndefined();
      expect(wrapper.emitted('conflict')).toBeUndefined();
    });

    it('leaves the form editable, so another handle can be claimed', async () => {
      activateHandler.mockResolvedValue(MOCK_SUCCESS_PAYLOAD);

      await claim('another-registry');

      expect(activateHandler).toHaveBeenLastCalledWith({ input: { slug: 'another-registry' } });
    });
  });

  describe('when the organization is already activated under another handle', () => {
    beforeEach(async () => {
      activateHandler.mockResolvedValue(
        mockActivateResponse({
          registry: MOCK_REGISTRY,
          errors: [
            "Artifact Registry is already activated for this organization with the handle 'my-registry'.",
          ],
        }),
      );

      await claim('another-registry');
    });

    it('hands the claimed registry to the page', () => {
      expect(wrapper.emitted('conflict')).toEqual([[MOCK_REGISTRY]]);
    });

    it('does not treat it as a claim', () => {
      expect(wrapper.emitted('success')).toBeUndefined();
    });

    it('renders nothing against the field, since no other handle would do', () => {
      expect(findHandleRefusal().exists()).toBe(false);
    });

    it('stays busy, so the claim cannot be repeated while the page takes over', () => {
      expect(findSubmitButton().props('loading')).toBe(true);
    });
  });

  describe('the trial', () => {
    describe('while the trial state loads', () => {
      beforeEach(async () => {
        createComponent({ trialPending: true });
        await updateHandle(HANDLE);
      });

      it('shows a button-sized skeleton in place of the button, so no label flashes before the trial loads', () => {
        expect(findSubmitSkeleton().exists()).toBe(true);
        expect(wrapper.findByTestId('submit-skeleton').classes()).toContain('gl-w-20');
        expect(findSubmitButton().exists()).toBe(false);
      });

      describe('when the form is submitted', () => {
        beforeEach(async () => {
          await submitForm();
        });

        it('does not claim, so a claim cannot skip a trial it does not know about yet', () => {
          expect(activateHandler).not.toHaveBeenCalled();
        });
      });
    });

    describe('once the trial state loads', () => {
      beforeEach(async () => {
        createComponent({ trial: ELIGIBLE_TRIAL });
        await waitForPromises();
      });

      it('replaces the skeleton with the button', () => {
        expect(findSubmitSkeleton().exists()).toBe(false);
        expect(findSubmitButton().text()).toBe('Start 30-day trial');
      });
    });

    describe('when the trial flag is off or CustomersDot fails', () => {
      beforeEach(async () => {
        await waitForPromises();
      });

      it('keeps the plain enable and shows no offer', () => {
        expect(findSubmitButton().text()).toBe('Enable Artifact Central');
        expect(findTrialDocsLink().exists()).toBe(false);
        expect(findTrialTermsModal().exists()).toBe(false);
      });
    });

    describe('when the organization cannot start a trial on GitLab.com', () => {
      beforeEach(async () => {
        window.gon.dot_com = true;
        createComponent({
          trial: { state: 'NOT_ELIGIBLE', notEligibleReason: 'NO_TOP_LEVEL_GROUP' },
        });
        await waitForPromises();
      });

      it('offers to enable with GitLab Credits, and no trial', () => {
        expect(findSubmitButton().text()).toBe('Enable with GitLab Credits');
        expect(findTrialDocsLink().exists()).toBe(false);
        expect(findTrialTermsModal().exists()).toBe(false);
      });

      describe('when the owner claims the handle', () => {
        beforeEach(async () => {
          await claim();
        });

        it('does not start a trial', () => {
          expect(startTrialHandler).not.toHaveBeenCalled();
          expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, false]]);
        });
      });
    });

    describe.each`
      description                        | trial                                 | canStartTrial
      ${'a trial is active'}             | ${{ state: 'ACTIVE' }}                | ${true}
      ${'CustomersDot sent no terms'}    | ${{ ...ELIGIBLE_TRIAL, offer: null }} | ${true}
      ${'the user cannot start a trial'} | ${ELIGIBLE_TRIAL}                     | ${false}
    `('when $description', ({ trial, canStartTrial }) => {
      beforeEach(async () => {
        createComponent({ trial, canStartTrial });
        await waitForPromises();
      });

      it('keeps the plain enable, with no Credits button', () => {
        expect(findSubmitButton().text()).toBe('Enable Artifact Central');
        expect(findEnableWithCreditsButton().exists()).toBe(false);
      });
    });

    describe.each`
      where             | dotCom   | message
      ${'GitLab.com'}   | ${true}  | ${'Only an organization administrator can start the trial.'}
      ${'Self-Managed'} | ${false} | ${'Only an instance administrator can start the trial.'}
    `('when the user cannot start an offered trial on $where', ({ dotCom, message }) => {
      beforeEach(async () => {
        window.gon.dot_com = dotCom;
        createComponent({ trial: ELIGIBLE_TRIAL, canStartTrial: false });
        await waitForPromises();
      });

      it('says who can start it', () => {
        expect(wrapper.findByTestId('trial-ask-admin').text()).toBe(message);
      });
    });

    describe('when the user cannot start the trial and no terms are offered', () => {
      beforeEach(async () => {
        createComponent({ trial: { ...ELIGIBLE_TRIAL, offer: null }, canStartTrial: false });
        await waitForPromises();
      });

      it('does not say who can start it', () => {
        expect(wrapper.findByTestId('trial-ask-admin').exists()).toBe(false);
      });
    });

    describe.each`
      where             | dotCom   | trial
      ${'GitLab.com'}   | ${true}  | ${{ state: 'NOT_ELIGIBLE', notEligibleReason: 'NOT_OFFERED' }}
      ${'Self-Managed'} | ${false} | ${{ state: 'NOT_ELIGIBLE', notEligibleReason: 'NOT_OFFERED' }}
      ${'Self-Managed'} | ${false} | ${{ state: 'NOT_ELIGIBLE', notEligibleReason: 'MULTIPLE_TOP_LEVEL_GROUPS' }}
    `('with $trial.notEligibleReason on $where', ({ dotCom, trial }) => {
      beforeEach(async () => {
        window.gon.dot_com = dotCom;
        createComponent({ trial });
        await waitForPromises();
      });

      it('treats it like no trial, with the plain enable', () => {
        expect(findSubmitButton().text()).toBe('Enable Artifact Central');
      });
    });

    describe('when the trial ended', () => {
      beforeEach(async () => {
        createComponent({ trial: { state: 'ENDED' } });
        await waitForPromises();
      });

      it('offers to enable with GitLab Credits', () => {
        expect(findSubmitButton().text()).toBe('Enable with GitLab Credits');
      });
    });

    describe('when the owner can start a trial', () => {
      beforeEach(async () => {
        createComponent({ trial: ELIGIBLE_TRIAL });
        await waitForPromises();
      });

      it('reads the trial of the current organization', () => {
        expect(trialHandler).toHaveBeenCalledWith({ organizationId: ORGANIZATION_GID });
      });

      it('makes starting the trial the way to turn Artifact Central on', () => {
        expect(findSubmitButton().text()).toBe('Start 30-day trial');
      });

      it('links to how the trial works', () => {
        expect(findTrialDocsLink().text()).toBe('How does the trial work?');
        expect(findTrialDocsLink().attributes('href')).toBe(
          'https://docs.gitlab.com/artifact-central/#start-a-free-trial',
        );
      });

      it('does not ask for someone else to start the trial', () => {
        expect(wrapper.findByTestId('trial-ask-admin').exists()).toBe(false);
      });

      it('passes a time-only offer to the terms', () => {
        expect(findTrialTermsModal().props()).toMatchObject({
          visible: false,
          durationDays: 30,
          initialCredits: null,
        });
      });

      it('offers to enable with GitLab Credits instead of the trial', () => {
        expect(findEnableWithCreditsButton().text()).toBe('Enable with GitLab Credits');
        expect(findEnableWithCreditsButton().props('variant')).toBe('default');
      });

      describe('on GitLab.com', () => {
        beforeEach(async () => {
          window.gon.dot_com = true;
          createComponent({ trial: ELIGIBLE_TRIAL });
          await waitForPromises();
        });

        it('passes the credits to the terms too', () => {
          expect(findTrialTermsModal().props('initialCredits')).toBe(300);
        });
      });

      describe('when the terms are open', () => {
        beforeEach(async () => {
          await claim();
        });

        it('shows them before the trial starts or anything is claimed', () => {
          expect(findTrialTermsModal().props('visible')).toBe(true);
          expect(startTrialHandler).not.toHaveBeenCalled();
          expect(activateHandler).not.toHaveBeenCalled();
        });

        describe('when the owner closes them', () => {
          beforeEach(async () => {
            findTrialTermsModal().vm.$emit('change', false);
            await waitForPromises();
          });

          it('starts and claims nothing', () => {
            expect(findTrialTermsModal().props('visible')).toBe(false);
            expect(startTrialHandler).not.toHaveBeenCalled();
            expect(activateHandler).not.toHaveBeenCalled();
          });
        });
      });

      describe('when the handle fails validation', () => {
        beforeEach(async () => {
          await claim('My-Registry');
        });

        it('shows the error and no terms', () => {
          expect(findTrialTermsModal().props('visible')).toBe(false);
          expect(findHandleRefusal().text()).toBe(
            'Only lowercase letters, digits and hyphens (-) are allowed. Remove any spaces or special characters.',
          );
        });
      });

      describe('when the owner starts the trial', () => {
        beforeEach(async () => {
          await claimTrial();
        });

        it('closes the terms', () => {
          expect(findTrialTermsModal().props('visible')).toBe(false);
        });

        it('starts the trial, then claims the handle', () => {
          expect(startTrialHandler).toHaveBeenCalledTimes(1);
          expect(activateHandler).toHaveBeenCalledWith({ input: { slug: HANDLE } });
          expect(startTrialHandler.mock.invocationCallOrder[0]).toBeLessThan(
            activateHandler.mock.invocationCallOrder[0],
          );
          expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, true]]);
        });
      });

      describe('when the owner enables with GitLab Credits', () => {
        beforeEach(async () => {
          await updateHandle(HANDLE);
          await findEnableWithCreditsButton().trigger('click');
          await waitForPromises();
        });

        it('claims without the trial or its terms', () => {
          expect(findTrialTermsModal().props('visible')).toBe(false);
          expect(startTrialHandler).not.toHaveBeenCalled();
          expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, false]]);
          expect(findEnableWithCreditsButton().props('loading')).toBe(true);
          expect(findSubmitButton().props('loading')).toBe(false);
          expect(findSubmitButton().props('disabled')).toBe(true);
        });
      });

      describe('when the owner enables with GitLab Credits and an invalid handle', () => {
        beforeEach(async () => {
          await updateHandle('Bad Handle');
          await findEnableWithCreditsButton().trigger('click');
          await waitForPromises();
        });

        it('checks the handle before claiming', () => {
          expect(activateHandler).not.toHaveBeenCalled();
          expect(findHandleRefusal().exists()).toBe(true);
        });
      });

      describe('while the trial starts', () => {
        beforeEach(async () => {
          startTrialHandler.mockReturnValue(new Promise(() => {}));
          await claimTrial();
        });

        it('shows the trial button as busy and disables the GitLab Credits button', () => {
          expect(findSubmitButton().props('loading')).toBe(true);
          expect(findEnableWithCreditsButton().props('loading')).toBe(false);
          expect(findEnableWithCreditsButton().props('disabled')).toBe(true);
        });
      });

      describe('while the claim after the start runs', () => {
        beforeEach(async () => {
          activateHandler.mockReturnValue(new Promise(() => {}));
          await claimTrial();
        });

        it('keeps the trial label and buttons, so the form does not shift under the spinner', () => {
          expect(findTrialDocsLink().exists()).toBe(true);
          expect(findSubmitButton().text()).toBe('Start 30-day trial');
          expect(findEnableWithCreditsButton().exists()).toBe(true);
          expect(findTrialStarted().exists()).toBe(false);
        });
      });

      describe.each`
        failure                          | arrange                                                                                     | message                                                                                  | reports
        ${'CustomersDot refuses'}        | ${() => startTrialHandler.mockResolvedValue(mockStartTrialResponse(['Not eligible.']))}     | ${'Not eligible.'}                                                                       | ${0}
        ${'the request fails'}           | ${() => startTrialHandler.mockRejectedValue(new Error('network'))}                          | ${'The trial did not start. Try again, or enable Artifact Central with GitLab Credits.'} | ${1}
        ${'an older backend sends null'} | ${() => startTrialHandler.mockResolvedValue({ data: { artifactCentralStartTrial: null } })} | ${'The trial did not start. Try again, or enable Artifact Central with GitLab Credits.'} | ${1}
      `('when $failure the start', ({ arrange, message, reports }) => {
        beforeEach(async () => {
          jest.spyOn(Sentry, 'captureException');
          arrange();
          await claimTrial();
        });

        it('claims nothing, so the handle stays free', () => {
          expect(activateHandler).not.toHaveBeenCalled();
          expect(wrapper.emitted('success')).toBeUndefined();
        });

        it('says why in an alert by the buttons, not against the field, and leaves the form usable', () => {
          expect(findTrialError().text()).toBe(message);
          expect(findHandleRefusal().exists()).toBe(false);
          expect(findSubmitButton().props('loading')).toBe(false);
          expect(findEnableWithCreditsButton().exists()).toBe(true);
        });

        it('reports a failed request to Sentry, but not a refusal', () => {
          expect(Sentry.captureException).toHaveBeenCalledTimes(reports);
        });
      });

      describe('when CustomersDot has not reported the started trial yet', () => {
        beforeEach(async () => {
          startTrialHandler.mockResolvedValue(mockStartTrialResponse([], null));
          await claimTrial();
        });

        it('claims nothing yet and asks the owner to come back', () => {
          expect(activateHandler).not.toHaveBeenCalled();
          expect(wrapper.findComponentByTestId('trial-pending').text()).toBe(
            'Your trial has started. Refresh the page in a few minutes, then enable Artifact Central to finish setup.',
          );
          expect(findSubmitButton().props('loading')).toBe(false);
        });

        describe('and the owner enables again', () => {
          beforeEach(async () => {
            await submitForm();
          });

          it('only claims, without starting the trial again, and keeps the refresh hint', () => {
            expect(startTrialHandler).toHaveBeenCalledTimes(1);
            expect(activateHandler).toHaveBeenCalledTimes(1);
            expect(wrapper.findComponentByTestId('trial-pending').exists()).toBe(true);
            expect(findTrialStarted().exists()).toBe(false);
          });
        });

        describe('and the claim is refused on the retry', () => {
          beforeEach(async () => {
            activateHandler.mockResolvedValue(
              mockRefusalPayload(['Accept the usage billing terms.']),
            );
            await submitForm();
          });

          it('keeps the refresh hint, not the fix-the-problem alert', () => {
            expect(wrapper.findComponentByTestId('trial-pending').exists()).toBe(true);
            expect(findTrialStarted().exists()).toBe(false);
            expect(findSubmitButton().props('loading')).toBe(false);
          });
        });
      });

      describe('when the start fails', () => {
        beforeEach(async () => {
          startTrialHandler.mockResolvedValue(mockStartTrialResponse(['Not eligible.']));
          await claimTrial();
        });

        describe('and the owner then enables with GitLab Credits', () => {
          beforeEach(async () => {
            await findEnableWithCreditsButton().trigger('click');
            await waitForPromises();
          });

          it('clears the error and claims', () => {
            expect(findTrialError().exists()).toBe(false);
            expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, false]]);
          });
        });

        describe('and the owner dismisses the error', () => {
          beforeEach(async () => {
            findTrialError().vm.$emit('dismiss');
            await waitForPromises();
          });

          it('clears the error', () => {
            expect(findTrialError().exists()).toBe(false);
          });
        });
      });

      describe('when the claim fails after the trial started', () => {
        beforeEach(async () => {
          activateHandler.mockRejectedValueOnce(new Error('network'));
          await claimTrial();
        });

        it('shows the error and says the trial has started', () => {
          expect(createAlert).toHaveBeenCalledWith(
            expect.objectContaining({ message: 'Something went wrong. Please try again.' }),
          );
          expect(findTrialStarted().text()).toBe(
            'Your trial has started. Fix the problem, then enable Artifact Central to finish setup.',
          );
          expect(findSubmitButton().text()).toBe('Enable Artifact Central');
          expect(findEnableWithCreditsButton().exists()).toBe(false);
        });

        describe('and the owner retries', () => {
          beforeEach(async () => {
            await submitForm();
          });

          it('only claims, without starting the trial again', () => {
            expect(startTrialHandler).toHaveBeenCalledTimes(1);
            expect(activateHandler).toHaveBeenCalledTimes(2);
            expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, true]]);
          });
        });
      });

      describe('when the claim is refused after the trial started', () => {
        beforeEach(async () => {
          activateHandler.mockResolvedValue(
            mockRefusalPayload(['Accept the overage terms of your subscription.']),
          );
          await claimTrial();
        });

        it('shows the refusal and says the trial has started', () => {
          expect(findHandleRefusal().text()).toBe('Accept the overage terms of your subscription.');
          expect(findTrialStarted().text()).toBe(
            'Your trial has started. Fix the problem, then enable Artifact Central to finish setup.',
          );
          expect(findSubmitButton().text()).toBe('Enable Artifact Central');
          expect(findEnableWithCreditsButton().exists()).toBe(false);
        });

        describe('and the owner retries', () => {
          beforeEach(async () => {
            activateHandler.mockResolvedValue(MOCK_SUCCESS_PAYLOAD);
            await submitForm();
          });

          it('only claims, without starting the trial again', () => {
            expect(startTrialHandler).toHaveBeenCalledTimes(1);
            expect(activateHandler).toHaveBeenCalledTimes(2);
            expect(wrapper.emitted('success')).toEqual([[MOCK_REGISTRY, true]]);
          });
        });

        describe('while the retry claim runs', () => {
          beforeEach(async () => {
            activateHandler.mockReturnValue(new Promise(() => {}));
            await submitForm();
          });

          it('keeps the retry form: no offer, no Credits button, trial still started', () => {
            expect(findSubmitButton().text()).toBe('Enable Artifact Central');
            expect(findSubmitButton().props('loading')).toBe(true);
            expect(findTrialTermsModal().exists()).toBe(false);
            expect(findEnableWithCreditsButton().exists()).toBe(false);
            expect(findTrialStarted().exists()).toBe(true);
          });
        });
      });
    });
  });
});
