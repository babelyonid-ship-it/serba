import Vue, { nextTick } from 'vue';
import { parseDocument } from 'yaml';
import VueApollo from 'vue-apollo';
import waitForPromises from 'helpers/wait_for_promises';
import createMockApollo from 'helpers/mock_apollo_helper';
import { shallowMountExtended } from 'helpers/vue_test_utils_helper';
import PagesPipelineWizard, {
  i18n,
  templateTranslations,
  translateTemplate,
} from '~/gitlab_pages/components/pages_pipeline_wizard.vue';
import PipelineWizard from '~/pipeline_wizard/pipeline_wizard.vue';
import pagesTemplate from '~/pipeline_wizard/templates/pages.yml';
import pagesMarkOnboardingComplete from '~/gitlab_pages/queries/mark_onboarding_complete.graphql';
import { visitUrl } from '~/lib/utils/url_utility';

Vue.use(VueApollo);

jest.mock('~/lib/utils/url_utility');

describe('PagesPipelineWizard', () => {
  const markOnboardingCompleteMutationHandler = jest.fn();
  let wrapper;
  const props = {
    projectPath: '/user/repo',
    defaultBranch: 'main',
    redirectToWhenDone: './',
  };

  const findPipelineWizardWrapper = () => wrapper.findComponent(PipelineWizard);
  const createMockApolloProvider = () => {
    return createMockApollo([
      [
        pagesMarkOnboardingComplete,
        markOnboardingCompleteMutationHandler.mockResolvedValue({
          data: {
            pagesMarkOnboardingComplete: {
              onboardingComplete: true,
              errors: [],
            },
          },
        }),
      ],
    ]);
  };

  const createComponent = () => {
    wrapper = shallowMountExtended(PagesPipelineWizard, {
      apolloProvider: createMockApolloProvider(),
      propsData: props,
    });
  };

  beforeEach(() => {
    createComponent();
  });

  it('shows the pipeline wizard', () => {
    expect(findPipelineWizardWrapper().exists()).toBe(true);
  });

  it('passes the appropriate props', () => {
    const pipelineWizardWrapperProps = findPipelineWizardWrapper().props();

    expect(parseDocument(pipelineWizardWrapperProps.template).toJS()).toEqual(
      parseDocument(pagesTemplate).toJS(),
    );
    expect(pipelineWizardWrapperProps.projectPath).toBe(props.projectPath);
    expect(pipelineWizardWrapperProps.defaultBranch).toBe(props.defaultBranch);
  });

  describe('after the steps are complete', () => {
    const mockDone = () => findPipelineWizardWrapper().vm.$emit('done');

    it('shows a loading screen during the update', async () => {
      mockDone();

      await nextTick();

      const loadingScreenWrapper = wrapper.findByTestId('onboarding-mutation-loading');
      expect(loadingScreenWrapper.exists()).toBe(true);
      expect(loadingScreenWrapper.text()).toBe(i18n.loadingMessage);
    });

    describe('when done', () => {
      beforeEach(async () => {
        mockDone();

        await waitForPromises();
      });

      it('calls pagesMarkOnboardingComplete mutation', () => {
        expect(markOnboardingCompleteMutationHandler).toHaveBeenCalledWith({
          input: {
            projectPath: props.projectPath,
          },
        });
      });

      it('navigates to the path defined in redirectToWhenDone', () => {
        expect(visitUrl).toHaveBeenCalledWith(props.redirectToWhenDone);
      });
    });
  });

  describe('template translations', () => {
    const userFacingPaths = () => {
      const { steps } = parseDocument(pagesTemplate).toJS();
      const inputPaths = steps.flatMap(({ inputs }, step) =>
        inputs.flatMap((input, index) =>
          ['label', 'description', 'invalid-feedback']
            .filter((key) => key in input)
            .map((key) => ['steps', step, 'inputs', index, key]),
        ),
      );
      return [['title'], ['description'], ...inputPaths];
    };

    it('has a translation for each user-facing text in the template', () => {
      expect(templateTranslations.map(([path]) => path)).toEqual(userFacingPaths());
    });

    it('has the same text as the template in English', () => {
      const template = parseDocument(pagesTemplate);

      templateTranslations.forEach(([path, text]) => {
        expect(text).toBe(template.getIn(path));
      });
    });

    it('replaces the text at each path and keeps the rest of the template', () => {
      const template =
        'title: Get started\nsteps:\n  - inputs:\n      - label: Build\n        target: $BUILD\n';

      const translated = translateTemplate(template, [
        [['title'], 'Commencer'],
        [['steps', 0, 'inputs', 0, 'label'], 'Construire'],
      ]);

      expect(parseDocument(translated).toJS()).toEqual({
        title: 'Commencer',
        steps: [{ inputs: [{ label: 'Construire', target: '$BUILD' }] }],
      });
    });
  });
});
