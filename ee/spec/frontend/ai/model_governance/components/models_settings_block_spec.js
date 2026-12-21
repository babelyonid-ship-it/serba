import { GlCollapse } from '@gitlab/ui';
import { mountExtended } from 'helpers/vue_test_utils_helper';
import ModelsSettingsBlock from 'ee/ai/model_governance/components/models_settings_block.vue';
import { sortedModels } from 'ee/ai/model_governance/utils';
import { mockModels } from '../mock_data';

const results = Object.fromEntries(
  mockModels.map(({ baseModel, status, rule, setBy }) => [baseModel, { status, rule, setBy }]),
);

const draftWith = (lists = {}) => ({
  excludedDeveloperCountries: [],
  blockedFamilies: [],
  blockedProviders: [],
  blockedModels: {},
  ...lists,
});

const savedDraft = draftWith({
  excludedDeveloperCountries: ['CN'],
  blockedModels: { claude_opus_5: 'COST' },
});

describe('ModelsSettingsBlock', () => {
  let wrapper;

  const createComponent = (propsData = {}) => {
    wrapper = mountExtended(ModelsSettingsBlock, {
      propsData: {
        models: sortedModels(mockModels),
        results,
        draft: savedDraft,
        fullPath: 'acme',
        ...propsData,
      },
    });
  };

  const findToggle = () => wrapper.findByTestId('settings-block-toggle');
  const rows = () => wrapper.findAll('tbody tr').wrappers;
  const row = (name) => rows().find((r) => r.text().includes(name));
  const box = (name) => row(name).find('input[type="checkbox"]');
  const statusOf = (name) => row(name).findAll('td').at(4).text().replace(/\s+/g, ' ');

  beforeEach(() => {
    createComponent();
  });

  it('is collapsed on load and shows the counts', () => {
    expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(false);
    expect(findToggle().attributes('aria-expanded')).toBe('false');
    expect(wrapper.text()).toContain('6 models · 2 allowed · 4 not allowed');
  });

  it('counts a single model in the singular', () => {
    const [only] = mockModels;
    createComponent({
      models: [only],
      results: { [only.baseModel]: { status: 'ALLOWED', rule: null, setBy: null } },
      draft: draftWith(),
    });

    expect(wrapper.text()).toContain('1 model · 1 allowed · 0 not allowed');
  });

  it('shows a family name with an apostrophe as written, not escaped', async () => {
    const zeta = { ...mockModels[0], baseModel: 'zeta', name: 'Zeta', family: "Zeta's" };
    createComponent({
      models: [zeta],
      results: { zeta: { status: 'BLOCKED', rule: 'boundary.family', setBy: 'acme' } },
      draft: draftWith({ blockedFamilies: ["Zeta's"] }),
    });
    await findToggle().trigger('click');

    expect(row('Zeta').text()).toContain("Zeta's models are blocked");
    expect(row('Zeta').text()).not.toContain('&#39;');
  });

  describe('when expanded', () => {
    beforeEach(async () => {
      await findToggle().trigger('click');
    });

    it('shows the columns', () => {
      expect(wrapper.findComponent(GlCollapse).props('visible')).toBe(true);
      expect(wrapper.findAll('th').wrappers.map((th) => th.text())).toEqual([
        'Allow',
        'Model',
        'Providers',
        'Cost',
        'Status',
      ]);
    });

    it('stacks the table on small screens', () => {
      expect(wrapper.find('table').classes()).toContain('b-table-stacked-md');
    });

    it('shows the developer, country, providers and cost of a model', () => {
      const cells = row('Codestral 25.01').findAll('td');

      expect(cells.at(1).text()).toMatch(/Codestral 25.01\s+Mistral AI · developed in France/);
      expect(cells.at(2).text()).toBe('Fireworks, Gemini Enterprise Agent Platform');
      expect(cells.at(2).find('s').exists()).toBe(false);
      expect(cells.at(3).text()).toBe('$');
    });

    it('shows only the developer of a model with no recorded country', () => {
      expect(row('Gemini X').findAll('td').at(1).text()).toMatch(/Gemini X\s+Google$/);
    });

    it.each`
      name               | status
      ${'GPT-6 Astra'}   | ${'Allowed'}
      ${'Claude Opus 5'} | ${'Blocked Reason: Cost'}
      ${'Kimi K3'}       | ${'Blocked Developed in China'}
      ${'Gemini X'}      | ${'Blocked Developer country not recorded'}
    `('shows the status of $name, with no setter for a rule this level set', ({ name, status }) => {
      expect(statusOf(name)).toBe(status);
    });

    it('labels each Allow box, checked unless the level blocks the model', () => {
      expect(box('Kimi K3').attributes('aria-label')).toBe('Allow Kimi K3');
      expect(box('GPT-6 Astra').element.checked).toBe(true);
      expect(box('Claude Opus 5').element.checked).toBe(false);
      expect(box('Kimi K3').element.checked).toBe(false);
    });

    it('shows the reason only for a model the level blocks one by one', () => {
      expect(row('Claude Opus 5').find('select').element.value).toBe('COST');
      expect(row('Kimi K3').find('select').exists()).toBe(false);
    });

    it('emits toggle and reason', async () => {
      await box('GPT-6 Astra').setChecked(false);
      await row('Claude Opus 5').find('select').setValue('OTHER');
      await new Promise(process.nextTick);

      expect(wrapper.emitted('toggle')).toEqual([['gpt_6_astra', false]]);
      expect(wrapper.emitted('reason')).toEqual([['claude_opus_5', 'OTHER']]);
    });
  });

  describe('when a rule on the page blocks a model', () => {
    it.each`
      description                | lists                                     | rule                     | why
      ${'its family'}            | ${{ blockedFamilies: ['GPT'] }}           | ${'boundary.family'}     | ${'GPT models are blocked'}
      ${'every provider'}        | ${{ blockedProviders: ['OpenAI'] }}       | ${'boundary.provider'}   | ${'No allowed provider'}
      ${'its developer country'} | ${{ excludedDeveloperCountries: ['US'] }} | ${'boundary.provenance'} | ${'Developed in United States'}
    `(
      'unchecks and disables Allow, and Status names the rule: $description',
      async ({ lists, rule, why }) => {
        createComponent({
          draft: draftWith(lists),
          results: { ...results, gpt_6_astra: { status: 'BLOCKED', rule, setBy: 'acme' } },
        });
        await findToggle().trigger('click');

        expect(box('GPT-6 Astra').element.checked).toBe(false);
        expect(box('GPT-6 Astra').attributes('disabled')).toBeDefined();
        expect(row('GPT-6 Astra').find('select').exists()).toBe(false);
        expect(statusOf('GPT-6 Astra')).toBe(`Blocked ${why}`);
      },
    );

    it('keeps a model blocked one by one, with its reason, under a rule that also covers it', async () => {
      createComponent({
        draft: draftWith({
          blockedFamilies: ['Claude'],
          blockedModels: { claude_opus_5: 'NO_ZDR' },
        }),
      });
      await findToggle().trigger('click');

      expect(box('Claude Opus 5').element.checked).toBe(false);
      expect(box('Claude Opus 5').attributes('disabled')).toBeDefined();
      expect(row('Claude Opus 5').find('select').element.value).toBe('NO_ZDR');
    });

    it('emits no toggle for an Allow box a rule unchecks', async () => {
      createComponent({ draft: draftWith() });
      await findToggle().trigger('click');
      await wrapper.setProps({ draft: draftWith({ blockedFamilies: ['GPT'] }) });

      expect(box('GPT-6 Astra').element.checked).toBe(false);
      expect(wrapper.emitted('toggle')).toBeUndefined();
    });
  });

  it('strikes through each provider the page blocks, with a label for screen readers', async () => {
    createComponent({ draft: draftWith({ blockedProviders: ['Bedrock'] }) });
    await findToggle().trigger('click');
    const providers = row('Claude Opus 5').findAll('td').at(2);

    expect(providers.text().replace(/\s+/g, ' ')).toBe('Anthropic, Bedrock (blocked)');
    expect(providers.findAll('s').wrappers.map((s) => s.text().replace(/\s+/g, ' '))).toEqual([
      'Bedrock (blocked)',
    ]);
    expect(providers.find('.gl-sr-only').text()).toBe('(blocked)');
  });

  it('names the setter of a rule another level set', async () => {
    createComponent({
      results: {
        ...results,
        gpt_6_astra: { status: 'BLOCKED', rule: 'boundary.family', setBy: 'instance' },
      },
    });
    await findToggle().trigger('click');

    expect(statusOf('GPT-6 Astra')).toBe('Blocked GPT models are blocked Set by: instance');
  });
});
