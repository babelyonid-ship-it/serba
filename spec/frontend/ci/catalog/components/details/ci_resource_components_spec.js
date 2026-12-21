import { GlEmptyState, GlIcon, GlLoadingIcon, GlTableLite, GlTruncate } from '@gitlab/ui';
import { nextTick } from 'vue';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import setWindowLocation from 'helpers/set_window_location_helper';
import { scrollToElement } from '~/lib/utils/scroll_utils';
import CiResourceComponents from '~/ci/catalog/components/details/ci_resource_components.vue';
import Markdown from '~/vue_shared/components/markdown/non_gfm_markdown.vue';
import { mockComponents } from '../../mock';

jest.mock('~/lib/utils/scroll_utils');

describe('CiResourceComponents', () => {
  let wrapper;

  const components = mockComponents.data.ciCatalogResource.versions.nodes[0].components.nodes;

  const createComponent = (props = {}, { attachTo } = {}) => {
    wrapper = mountExtended(CiResourceComponents, {
      attachTo,
      propsData: {
        components,
        ...props,
      },
      stubs: {
        HelpIcon: true,
        GlIcon: true,
        GlTruncate: true,
      },
    });
  };

  const findEmptyState = () => wrapper.findComponent(GlEmptyState);
  const findLoadingIcon = () => wrapper.findComponent(GlLoadingIcon);
  const findInputHelpLink = () => wrapper.findByTestId('input-help-link');
  const findInputHelpIcon = () => wrapper.findComponent(GlIcon);
  const findCodeSnippetContainer = (i) => wrapper.findAllByTestId('copy-to-clipboard').at(i);
  const findComponents = () => wrapper.findAllByTestId('component-section');
  const findComponentNameLinks = () =>
    wrapper.findAllByTestId('component-name').wrappers.map((w) => w.find('a'));
  const findUsageCounts = () => wrapper.findAllByTestId('usage-count');
  const findInputCodeBlock = () => wrapper.findAllByTestId('input-code-block');
  const findInputDefault = () => wrapper.findAllByTestId('input-default');
  const findInputTypes = () => wrapper.findAllByTestId('input-type');
  const findInputRequirements = () => wrapper.findAllByTestId('input-required');
  const findInputOptions = () => wrapper.findAllByTestId('input-option');
  const findInputRulesNotes = () => wrapper.findAllByTestId('input-rules-note');
  const findInputRulesHelpLink = () => wrapper.findByTestId('input-rules-help-link');
  const findInputRegexes = () => wrapper.findAllByTestId('input-regex');
  const findComponentDescriptions = () => wrapper.findAllByTestId('component-description');
  const findInputDescriptions = () => wrapper.findAllByTestId('input-description');

  describe('when components are loading', () => {
    beforeEach(() => {
      createComponent({ components: [], isLoading: true });
    });

    it('render a loading icon', () => {
      expect(findLoadingIcon().exists()).toBe(true);
    });

    it('does not render components', () => {
      expect(findComponents()).toHaveLength(0);
    });
  });

  describe('when the URL has a component hash', () => {
    beforeEach(() => {
      setWindowLocation(`#${encodeURIComponent(components[0].name)}`);
    });

    it('scrolls to the component once the components arrive', async () => {
      createComponent({ components: [], isLoading: true }, { attachTo: document.body });
      await nextTick();

      expect(scrollToElement).not.toHaveBeenCalled();

      await wrapper.setProps({ components, isLoading: false });
      await nextTick();

      expect(scrollToElement).toHaveBeenCalledWith(
        wrapper.findAllByTestId('component-section').at(0).element,
        { behavior: 'smooth' },
      );
    });
  });

  describe('when components have loaded', () => {
    describe('and there is no metadata', () => {
      beforeEach(() => {
        createComponent({ components: [] });
      });

      it('renders the empty state', () => {
        expect(findEmptyState().exists()).toBe(true);
        expect(findEmptyState().props().title).toBe('Component details not available');
      });

      it('does not render components', () => {
        expect(findComponents()).toHaveLength(0);
      });
    });

    describe('and there is metadata', () => {
      beforeEach(() => {
        createComponent();
      });

      it('does not render the empty state', () => {
        expect(findEmptyState().exists()).toBe(false);
      });

      it('renders every component', () => {
        expect(findComponents()).toHaveLength(components.length);
      });

      it('renders the component name', () => {
        components.forEach((component) => {
          expect(wrapper.text()).toContain(component.name);
        });
      });

      describe('component name link', () => {
        it('renders a link for each component name', () => {
          expect(findComponentNameLinks()).toHaveLength(components.length);
        });

        it('renders the correct href for each component', () => {
          components.forEach((component, index) => {
            const link = findComponentNameLinks()[index];
            expect(link.attributes('href')).toBe(`#${encodeURIComponent(component.name)}`);
          });
        });
      });

      it('renders the component code snippet', () => {
        components.forEach((component, i) => {
          const codeSnippetContainer = findCodeSnippetContainer(i);
          const expectedCodeSnippet = `include:
  - component: ${component.includePath}`;

          expect(codeSnippetContainer.exists()).toBe(true);
          expect(codeSnippetContainer.text()).toContain(expectedCodeSnippet);
        });
      });

      it('displays array/object defaults as formatted JSON in pre blocks', () => {
        const arrayBlock = findInputCodeBlock().at(0).text();
        expect(arrayBlock).toBe(
          '[\n' +
            '  {\n' +
            '    "if": "$CI_PIPELINE_SOURCE == \\"merge_request_event\\""\n' +
            '  }\n' +
            ']',
        );
      });

      it('displays primitive defaults in code blocks with correct values', () => {
        const stringInput = findInputDefault().at(0).findComponent(GlTruncate);
        const booleanInput = findInputDefault().at(1).findComponent(GlTruncate);
        const numberInput = findInputDefault().at(2).findComponent(GlTruncate);

        expect(stringInput.props('text')).toBe('1.0.0');
        expect(booleanInput.props('text')).toBe('false');
        expect(numberInput.props('text')).toBe('10');
      });

      describe('component description', () => {
        it('renders the description for each component', () => {
          const descriptions = findComponentDescriptions();
          expect(descriptions).toHaveLength(components.length);
        });

        it('displays the correct description for each component', () => {
          components.forEach((component, index) => {
            expect(findComponentDescriptions().at(index).text()).toBe(component.description);
          });
        });
      });

      describe('usage count', () => {
        describe('with showUsageCount set to false', () => {
          beforeEach(() => {
            createComponent({ showUsageCount: false });
          });

          it('does not render the usage counts', () => {
            expect(findUsageCounts()).toHaveLength(0);
          });
        });

        it('renders the usage count for each component', () => {
          expect(findUsageCounts()).toHaveLength(components.length);
        });

        it('displays the correct usage count for each component', () => {
          components.forEach((component, index) => {
            expect(findUsageCounts().at(index).text()).toBe(
              components[index].last30DayUsageCount.toString(),
            );
          });
        });

        it('shows the correct tooltip text', () => {
          findUsageCounts().wrappers.forEach((usageCount) => {
            const tooltip = usageCount.attributes('title');
            expect(tooltip).toBe(
              'Number of unique projects that used this version of the component in the last 30 days.',
            );
          });
        });
      });

      describe('inputs', () => {
        const allInputs = components.flatMap((component) => component.inputs);
        const inputWithOptions = allInputs.find((input) => input.options);

        it('renders the help link', () => {
          expect(findInputHelpLink().exists()).toBe(true);
          expect(findInputHelpLink().attributes('href')).toBe(
            '/help/ci/inputs/_index.md#define-input-parameters-with-specinputs',
          );
          expect(findInputHelpLink().attributes('title')).toBe('Learn more');
        });

        it('renders the help icon', () => {
          expect(findInputHelpIcon().exists()).toBe(true);
        });

        it('renders the component parameter attributes', () => {
          expect(wrapper.findComponent(GlTableLite).exists()).toBe(true);
        });

        describe('when input has a description', () => {
          it('renders it as markdown', () => {
            const markdown = findInputDescriptions().at(0).findComponent(Markdown);

            expect(markdown.props('markdown')).toBe(components[0].inputs[0].description);
          });
        });

        describe('when input has no description', () => {
          it('renders an empty cell', () => {
            expect(findInputDescriptions().at(1).exists()).toBe(true);
            expect(findInputDescriptions().at(1).findComponent(Markdown).exists()).toBe(false);
          });
        });

        it('renders the type of an input in lower case', () => {
          expect(findInputTypes().at(0).text()).toBe(allInputs[0].type.toLowerCase());
        });

        it('marks an input flagged as required with the required label', () => {
          expect(findInputRequirements().at(0).text()).toBe('required');
        });

        it('marks an input with a default as optional', () => {
          expect(findInputRequirements().at(1).text()).toBe('optional');
        });

        it('renders the options of the only input that declares them', () => {
          expect(findInputOptions().wrappers.map((option) => option.text())).toEqual(
            inputWithOptions.options,
          );
        });

        describe('when an input takes its options from rules', () => {
          it('renders a note', () => {
            expect(findInputRulesNotes()).toHaveLength(1);
            expect(findInputRulesNotes().at(0).text()).toBe('Options depend on other input values');
          });

          it('does not render options', () => {
            expect(findInputOptions()).toHaveLength(inputWithOptions.options.length);
          });

          it('renders a link to the rules documentation', () => {
            expect(findInputRulesHelpLink().attributes('href')).toBe(
              '/help/ci/inputs/_index.md#define-conditional-input-options-with-specinputsrules',
            );
          });
        });

        describe('when an input declares a regex', () => {
          it('renders the regex with a label', () => {
            expect(findInputRegexes()).toHaveLength(2);
            expect(findInputRegexes().at(0).text()).toContain('Must match regex:');
            expect(findInputRegexes().at(0).find('code').text()).toBe('^\\d+\\.\\d+\\.\\d+$');
            expect(findInputRegexes().at(1).find('code').text()).toBe('^v\\d+$');
          });
        });
      });
    });

    describe('when component has no description', () => {
      beforeEach(() => {
        createComponent({
          components: [
            {
              id: 'gid://gitlab/Ci::Component/1',
              name: 'Component without description',
              description: null,
              includePath: 'gitlab.com/org/project@~latest',
              last30DayUsageCount: 5,
              inputs: [],
            },
          ],
        });
      });

      it('does not render the description element', () => {
        expect(findComponentDescriptions()).toHaveLength(0);
      });
    });
  });
});
