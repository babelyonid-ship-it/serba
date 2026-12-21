import { setLanguage } from 'helpers/locale_helper';
import {
  blockedProvidersOf,
  blockingRule,
  blockedWhy,
  countryName,
  draftFromBoundary,
  evaluateModels,
  ruleCovering,
  sameDraft,
  sortedModels,
} from 'ee/ai/model_governance/utils';
import { mockBoundary, mockModels } from './mock_data';

const level = (rules = {}, setBy = 'acme') => ({
  setBy,
  excludedDeveloperCountries: [],
  blockedFamilies: [],
  blockedProviders: [],
  blockedModels: {},
  ...rules,
});

const opus = {
  baseModel: 'claude_opus_5',
  name: 'Claude Opus 5',
  family: 'Claude',
  developerCountry: 'US',
  providers: ['Anthropic', 'Bedrock'],
};

const blocked = (rule, setBy = 'acme') => ({ status: 'BLOCKED', rule, setBy });
const ALLOWED = { status: 'ALLOWED', rule: null, setBy: null };

describe('model governance utils', () => {
  describe('blockingRule', () => {
    it('allows a model no rule removes', () => {
      expect(blockingRule(opus, [level()])).toEqual(ALLOWED);
    });

    it.each`
      description                               | rules                                             | expected
      ${'its family is blocked'}                | ${{ blockedFamilies: ['Claude'] }}                | ${blocked('boundary.family')}
      ${'the model is blocked'}                 | ${{ blockedModels: { claude_opus_5: 'COST' } }}   | ${blocked('boundary.model')}
      ${'its developer country is excluded'}    | ${{ excludedDeveloperCountries: ['US'] }}         | ${blocked('boundary.provenance')}
      ${'every provider is blocked'}            | ${{ blockedProviders: ['Anthropic', 'Bedrock'] }} | ${blocked('boundary.provider')}
      ${'another family is blocked'}            | ${{ blockedFamilies: ['GPT'] }}                   | ${ALLOWED}
      ${'another country is excluded'}          | ${{ excludedDeveloperCountries: ['CN'] }}         | ${ALLOWED}
      ${'only one of its providers is blocked'} | ${{ blockedProviders: ['Bedrock'] }}              | ${ALLOWED}
    `('returns $expected.status: $description', ({ rules, expected }) => {
      expect(blockingRule(opus, [level(rules)])).toEqual(expected);
    });

    it('checks family, then model, then provenance, then provider', () => {
      const all = {
        blockedFamilies: ['Claude'],
        blockedModels: { claude_opus_5: 'COST' },
        excludedDeveloperCountries: ['US'],
        blockedProviders: ['Anthropic', 'Bedrock'],
      };
      const { blockedFamilies, ...withoutFamily } = all;
      const { blockedModels, ...withoutModel } = withoutFamily;
      const { excludedDeveloperCountries, ...providerOnly } = withoutModel;

      expect(blockingRule(opus, [level(all)]).rule).toBe('boundary.family');
      expect(blockingRule(opus, [level(withoutFamily)]).rule).toBe('boundary.model');
      expect(blockingRule(opus, [level(withoutModel)]).rule).toBe('boundary.provenance');
      expect(blockingRule(opus, [level(providerOnly)]).rule).toBe('boundary.provider');
    });

    describe('when the catalog does not record a field', () => {
      it.each`
        field                 | model                                  | rules                                     | rule
        ${'family'}           | ${{ ...opus, family: null }}           | ${{ blockedFamilies: ['GPT'] }}           | ${'boundary.family'}
        ${'developerCountry'} | ${{ ...opus, developerCountry: null }} | ${{ excludedDeveloperCountries: ['CN'] }} | ${'boundary.provenance'}
      `(
        'blocks a model with no $field once any rule of that kind is set',
        ({ model, rules, rule }) => {
          expect(blockingRule(model, [level(rules)])).toEqual(blocked(rule));
        },
      );

      it.each`
        field                 | model
        ${'family'}           | ${{ ...opus, family: null }}
        ${'developerCountry'} | ${{ ...opus, developerCountry: null }}
        ${'providers'}        | ${{ ...opus, providers: [] }}
      `('allows a model with no $field while no rule is set', ({ model }) => {
        expect(blockingRule(model, [level()])).toEqual(ALLOWED);
      });

      it('allows a model with no recorded provider under a provider block, as the server does', () => {
        expect(
          blockingRule({ ...opus, providers: [] }, [level({ blockedProviders: ['OpenAI'] })]),
        ).toEqual(ALLOWED);
      });
    });

    it('matches the statuses in the mock boundary', () => {
      const boundary = mockBoundary();
      const results = evaluateModels(boundary.models.nodes, [
        { setBy: 'acme', ...draftFromBoundary(boundary) },
      ]);

      boundary.models.nodes.forEach(({ baseModel, status, rule, setBy }) => {
        expect(results[baseModel]).toEqual({ status, rule, setBy });
      });
    });
  });

  describe('ruleCovering', () => {
    it.each`
      rules                                             | rule
      ${{ blockedFamilies: ['Claude'] }}                | ${'boundary.family'}
      ${{ excludedDeveloperCountries: ['US'] }}         | ${'boundary.provenance'}
      ${{ blockedProviders: ['Anthropic', 'Bedrock'] }} | ${'boundary.provider'}
      ${{ blockedProviders: ['Bedrock'] }}              | ${null}
    `('returns $rule for $rules', ({ rules, rule }) => {
      expect(ruleCovering(opus, [level(rules)])).toBe(rule);
    });

    it('leaves out a block of the model itself', () => {
      expect(ruleCovering(opus, [level({ blockedModels: { claude_opus_5: 'COST' } })])).toBeNull();
      expect(
        ruleCovering(opus, [
          level({ blockedModels: { claude_opus_5: 'COST' }, blockedFamilies: ['Claude'] }),
        ]),
      ).toBe('boundary.family');
    });

    it('checks every level of the chain', () => {
      expect(
        ruleCovering(opus, [level({ blockedFamilies: ['Claude'] }, 'instance'), level()]),
      ).toBe('boundary.family');
    });
  });

  describe('blockedProvidersOf', () => {
    it('collects the providers every level blocks', () => {
      expect([
        ...blockedProvidersOf([
          level({ blockedProviders: ['Bedrock'] }, 'instance'),
          level({ blockedProviders: ['OpenAI', 'Bedrock'] }),
        ]),
      ]).toEqual(['Bedrock', 'OpenAI']);
    });
  });

  describe('blockedWhy', () => {
    const draft = { blockedModels: { claude_opus_5: 'NO_ZDR' } };

    it.each`
      rule                     | model                                    | text
      ${'boundary.family'}     | ${opus}                                  | ${'Claude models are blocked'}
      ${'boundary.family'}     | ${{ ...opus, family: null }}             | ${'Family not recorded'}
      ${'boundary.model'}      | ${opus}                                  | ${'Reason: No zero data retention'}
      ${'boundary.model'}      | ${{ ...opus, baseModel: 'gpt_6_astra' }} | ${'This model is blocked'}
      ${'boundary.provenance'} | ${opus}                                  | ${'Developed in United States'}
      ${'boundary.provenance'} | ${{ ...opus, developerCountry: null }}   | ${'Developer country not recorded'}
      ${'boundary.provider'}   | ${opus}                                  | ${'No allowed provider'}
    `('says "$text" for $rule', ({ rule, model, text }) => {
      expect(blockedWhy(model, { rule }, draft)).toBe(text);
    });
  });

  describe('draft helpers', () => {
    const boundary = mockBoundary({ excludedDeveloperCountries: ['CN', 'RU'] });

    describe('sameDraft', () => {
      const draft = {
        excludedDeveloperCountries: ['CN', 'RU'],
        blockedFamilies: ['GPT', 'Kimi'],
        blockedProviders: ['OpenAI', 'Bedrock'],
        blockedModels: { claude_opus_5: 'COST', glm_5_3: 'OTHER' },
      };

      it.each`
        key                             | value
        ${'excludedDeveloperCountries'} | ${['RU', 'CN']}
        ${'blockedFamilies'}            | ${['Kimi', 'GPT']}
        ${'blockedProviders'}           | ${['Bedrock', 'OpenAI']}
        ${'blockedModels'}              | ${{ glm_5_3: 'OTHER', claude_opus_5: 'COST' }}
      `('ignores the order of $key', ({ key, value }) => {
        expect(sameDraft(draft, { ...draft, [key]: value })).toBe(true);
      });

      it.each`
        change                           | other
        ${'a reason'}                    | ${{ blockedModels: { claude_opus_5: 'OTHER', glm_5_3: 'OTHER' } }}
        ${'a blocked model'}             | ${{ blockedModels: { claude_opus_5: 'COST' } }}
        ${'a value in place of another'} | ${{ blockedFamilies: ['GPT', 'Claude'] }}
        ${'an extra value'}              | ${{ blockedProviders: ['OpenAI', 'Bedrock', 'Anthropic'] }}
      `('tells drafts apart by $change', ({ other }) => {
        expect(sameDraft(draft, { ...draft, ...other })).toBe(false);
      });

      it('reads a saved boundary as the same draft', () => {
        expect(sameDraft(draftFromBoundary(boundary), draftFromBoundary(boundary))).toBe(true);
      });
    });

    it('sorts models by name', () => {
      expect(sortedModels(mockModels).map(({ name }) => name)).toEqual([
        'Claude Opus 5',
        'Codestral 25.01',
        'Gemini X',
        'GLM 5.3',
        'GPT-6 Astra',
        'Kimi K3',
      ]);
    });
  });

  describe('countryName', () => {
    afterEach(() => {
      setLanguage(null);
    });

    it.each`
      language   | name
      ${'pt_BR'} | ${'Estados Unidos'}
      ${'zh_CN'} | ${'美国'}
      ${'en'}    | ${'United States'}
    `(
      'names a country in $language, whose code GitLab writes with an underscore',
      ({ language, name }) => {
        setLanguage(language);

        expect(countryName('US')).toBe(name);
      },
    );
  });
});
