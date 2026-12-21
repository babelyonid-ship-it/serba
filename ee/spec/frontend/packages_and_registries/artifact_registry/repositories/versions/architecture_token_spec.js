import { GlDropdownText, GlFilteredSearchSuggestion, GlFilteredSearchToken } from '@gitlab/ui';
import { mountExtended, shallowMountExtended } from 'helpers/vue_test_utils_helper';
import { stubComponent } from 'helpers/stub_component';
import { OPERATORS_IS } from '~/vue_shared/components/filtered_search_bar/constants';
import ArchitectureToken from 'ee/packages_and_registries/artifact_registry/repositories/versions/architecture_token.vue';

const CONFIG = {
  type: 'architecture',
  title: 'Architecture',
  unique: true,
  operators: OPERATORS_IS,
  architectures: ['aarch64', 'i686', 'noarch', 'x86_64'],
};

describe('ArtifactRegistryArchitectureToken', () => {
  let wrapper;

  const onComplete = jest.fn();

  const findToken = () => wrapper.findComponent(GlFilteredSearchToken);
  const findHint = () => wrapper.findComponent(GlDropdownText);
  const findSuggestions = () => wrapper.findAllComponents(GlFilteredSearchSuggestion);
  const renderedText = () => wrapper.text().replace(/\s+/g, ' ');

  const createComponent = ({ data = 'x86_64', active = false } = {}) => {
    wrapper = mountExtended(ArchitectureToken, {
      propsData: { config: CONFIG, value: { operator: '=', data }, active },
      attrs: { showFriendlyText: true },
      listeners: { complete: onComplete },
      provide: {
        portalName: 'fake target',
        alignSuggestions: () => {},
        termsAsTokens: () => true,
      },
    });
  };

  describe('the rendered value', () => {
    it.each`
      data          | text
      ${'x86_64'}   | ${'x86_64'}
      ${'X86_64'}   | ${'x86_64'}
      ${' noarch '} | ${'noarch'}
    `('reads $data as "$text"', ({ data, text }) => {
      createComponent({ data });

      expect(renderedText()).toContain(`Architecture is ${text}`);
    });

    it.each(['X86-64', 'a'.repeat(33)])(
      'renders %s as typed, since it is no architecture',
      (data) => {
        createComponent({ data });

        expect(renderedText()).toContain(`Architecture is ${data}`);
      },
    );
  });

  it('passes its config, value and state to the token', () => {
    createComponent({ active: true });

    expect(findToken().props()).toMatchObject({
      config: CONFIG,
      value: { operator: '=', data: 'x86_64' },
      active: true,
    });
  });

  it('forwards what the token emits to the bar', () => {
    createComponent();

    findToken().vm.$emit('complete', 'x86_64');

    expect(onComplete).toHaveBeenCalledWith('x86_64');
  });

  describe('the suggestions', () => {
    const createSuggestions = ({ data = '', architectures = CONFIG.architectures } = {}) => {
      wrapper = shallowMountExtended(ArchitectureToken, {
        propsData: {
          config: { ...CONFIG, architectures },
          value: { operator: '=', data },
          active: true,
        },
        stubs: {
          GlFilteredSearchToken: stubComponent(GlFilteredSearchToken, {
            template: '<div><slot name="suggestions" /></div>',
          }),
        },
      });
    };

    const suggestedValues = () => findSuggestions().wrappers.map((s) => s.props('value'));

    it('lists every architecture in the order given', () => {
      createSuggestions();

      expect(suggestedValues()).toEqual(['aarch64', 'i686', 'noarch', 'x86_64']);
      expect(findHint().exists()).toBe(false);
    });

    it.each`
      data      | values
      ${'86'}   | ${['i686', 'x86_64']}
      ${'X86'}  | ${['x86_64']}
      ${' ar '} | ${['aarch64', 'noarch']}
    `('lists the architectures that contain $data', ({ data, values }) => {
      createSuggestions({ data });

      expect(suggestedValues()).toEqual(values);
    });

    it('lists none, and no hint, for text no architecture contains', () => {
      createSuggestions({ data: 'ppc' });

      expect(findSuggestions()).toHaveLength(0);
      expect(findHint().exists()).toBe(false);
    });

    it.each([null, []])('asks for an architecture, given a list of %j', (architectures) => {
      createSuggestions({ architectures });

      expect(findSuggestions()).toHaveLength(0);
      expect(wrapper.text()).toBe('Enter an architecture, such as x86_64');
    });
  });
});
