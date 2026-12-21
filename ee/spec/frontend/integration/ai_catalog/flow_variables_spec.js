import { waitForAssertion, getText } from 'ee_jest/integration/helpers/test_helpers';
import { setFeatureFlags, setQueryVariant } from 'ee_jest/integration/helpers/setup_utils';
import AiCatalogItem from 'ee/ai/catalog/pages/ai_catalog_item.vue';
import { AI_CATALOG_TYPE_FLOW } from 'ee/ai/catalog/constants';
import { aiCatalogFlowVariants } from 'ee_jest/integration/ai_catalog/handlers';
import { mountAiCatalogComponent, createApolloProvider, PROJECT_PROVIDE } from './test_setup';

describe('Flow variables section, driven by the recorded permissions', () => {
  let apolloProvider;

  const findSection = () => document.querySelector('[data-testid="flow-variables-field"]');

  const mount = () => {
    apolloProvider = createApolloProvider();
    mountAiCatalogComponent({
      component: AiCatalogItem,
      routePath: '/flows/1',
      apolloProvider,
      provide: PROJECT_PROVIDE,
      propsData: { itemType: AI_CATALOG_TYPE_FLOW },
    });
  };

  beforeEach(() => {
    setFeatureFlags({ aiCatalogFlowVariables: true });
  });

  afterEach(() => {
    apolloProvider?.defaultClient?.stop();
  });

  describe('as a Maintainer', () => {
    setupBeforeEach(async () => {
      setQueryVariant(aiCatalogFlowVariants).withVariablesMaintainer();
      mount();
      await waitForAssertion(() => {
        expect(findSection()).not.toBeNull();
      });
    });

    it('shows the section with its variables', () => {
      expect(getText(findSection())).toContain('SENTRY_ORG');
    });
  });

  describe('as a Developer', () => {
    setupBeforeEach(async () => {
      setQueryVariant(aiCatalogFlowVariants).withVariablesDeveloper();
      mount();
      await waitForAssertion(() => {
        expect(getText(document.body)).toContain('Flow configuration');
      });
    });

    it('hides the section', () => {
      expect(findSection()).toBeNull();
    });
  });
});
